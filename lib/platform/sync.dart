import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../data/vault.dart';
import 'device.dart';
import 'photo_sync.dart';
import 'shared_book.dart';
import 'sync_core.dart';
import '../domain/errors.dart';

export 'sync_core.dart'
    show PullKey, pullStart, parseRecoveryCode, formatRecoveryCode;

// Server sinkron bawaan. Kunci publishable memang boleh ada di aplikasi:
// aksesnya dibatasi RLS, dan isinya terenkripsi di perangkat.
const builtInSupabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://tsbxbqbahgalenvhmhkk.supabase.co',
);
const builtInSupabaseKey = String.fromEnvironment(
  'SUPABASE_KEY',
  defaultValue: 'sb_publishable_gqHiz2YS5xiHVTjU1ce87w_rYC8C8rW',
);

/// Kata sandi akun dikirim ke server ini, jadi wajib https. Pengecualian
/// hanya server uji di komputer sendiri.
bool isSafeServerUrl(String url) {
  final u = Uri.tryParse(url.trim());
  if (u == null || u.host.isEmpty) return false;
  return u.scheme == 'https' ||
      (u.scheme == 'http' && const {'localhost', '127.0.0.1'}.contains(u.host));
}

enum SyncState { off, signedOut, needsPassphrase, idle, syncing, error }

/// Sinkronisasi terenkripsi antar perangkat lewat Supabase.
class SyncService extends ChangeNotifier {
  SyncService(this.repo);
  final Repository repo;

  static SyncService? instance;

  SyncState state = SyncState.off;
  String? lastError;

  /// Pemberitahuan yang bukan kegagalan, mis. ada data yang terlalu besar.
  String? notice;
  DateTime? lastSynced;

  /// Kemajuan kiriman besar, mis. "Mengirim 400 dari 2.000". Null bila tidak ada.
  String? progress;
  Vault? _vault;
  Timer? _debounce, _timer;
  bool _running = false, _again = false, _ready = false;

  /// Sinkron yang sedang berjalan (selesai tanpa galat bila tidak ada).
  Future<void> _inflight = Future.value();

  /// Naik setiap kali sinkron yang sedang berjalan harus dihentikan.
  int _epoch = 0;
  AppLifecycleListener? _life;
  // Hidup selama aplikasi berjalan (layanan tunggal), jadi tidak perlu dibatalkan.
  // ignore: cancel_subscriptions
  StreamSubscription<AuthState>? _authSub;

  String get url =>
      (repo.settings.extra['sb_url'] as String?) ?? builtInSupabaseUrl;
  String get key =>
      (repo.settings.extra['sb_key'] as String?) ?? builtInSupabaseKey;
  bool get configured => url.isNotEmpty && key.isNotEmpty;
  SupabaseClient? get _client => _ready ? Supabase.instance.client : null;
  User? get user => _client?.auth.currentUser;

  /// Klien database untuk fitur lain yang memakai akun sinkron (bot Telegram).
  PostgrestClient? get rest => user == null ? null : _client?.rest;

  /// Kunci brankas (base64) bila sudah terbuka.
  String? get vaultKey =>
      _vault == null ? null : repo.settings.extra['vault_key'] as String?;

  /// Dipanggil setelah setiap sinkron berhasil (mis. kotak masuk Telegram).
  final afterSync = <Future<void> Function()>[];

  /// Dipanggil saat keluar, untuk membuang status milik akun lama.
  final onSignOut = <void Function()>[];

  void _set(SyncState s, [String? err]) {
    state = s;
    progress = null;
    lastError = err;
    notifyListeners();
  }

  Future<void> start() async {
    instance = this;
    if (!configured) return _set(SyncState.off);
    if (!_ready) {
      try {
        await Supabase.initialize(url: url, publishableKey: key);
        _ready = true;
      } catch (e) {
        return _set(SyncState.error, friendlyError(e));
      }
    }
    final k = repo.settings.extra['vault_key'] as String?;
    if (k != null) _vault = Vault.fromKey(k);
    repo.onLocalChange = _schedule;
    _authSub ??= _client!.auth.onAuthStateChange.listen(
      (_) => _refresh(),
      // Tanpa internet, pembaruan sesi gagal lewat sini; dicoba lagi nanti.
      onError: (Object e) => debugPrint('Sesi sinkron: $e'),
    );
    _timer ??= Timer.periodic(const Duration(minutes: 2), (_) => syncNow());
    _life ??= AppLifecycleListener(
      onResume: syncNow,
      // Jangan menunggu jeda 3 detik kalau aplikasi langsung ditutup.
      onHide: () {
        if (_debounce?.isActive ?? false) {
          _debounce!.cancel();
          syncNow();
        }
      },
    );
    _refresh();
    if (state == SyncState.idle) unawaited(syncNow());
  }

  /// Selesai saat sinkron yang sedang berjalan (bila ada) selesai.
  Future<void> get settled => _inflight;

  /// Menghentikan sinkron yang sedang berjalan. Setelah ini, tidak ada lagi
  /// data dari server yang ditulis ke perangkat.
  void _stop() {
    _epoch++;
    _again = false;
    _debounce?.cancel();
    _unlisten();
  }

  // ------------------------------------------------------ buku bersama seketika
  RealtimeChannel? _live;

  /// Mendengarkan perubahan buku bersama dari anggota lain lewat Realtime,
  /// supaya catatannya muncul dalam hitungan detik. Yang dikirim server hanya
  /// tanda ada perubahan (buku dan penulisnya); isinya tetap diambil terenkripsi
  /// lewat sinkron biasa. Hanya saat ada buku bersama, dan tidak lewat data
  /// seluler bila memilih hemat kuota.
  Future<void> _listenShared() async {
    final c = _client;
    final me = user?.id;
    final want =
        c != null &&
        me != null &&
        repo.books.any((b) => !b.deleted && b.share != null) &&
        !(repo.settings.syncWifiOnly && await metered());
    if (!want) return _unlisten();
    if (_live != null) return;
    _live = c
        .channel('celengin-bersama-$me')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'shared_items',
          select: const ['book_id', 'author'],
          callback: (p) {
            final author = p.newRecord['author'] ?? p.oldRecord['author'];
            if (author != me) _schedule();
          },
        )
        .subscribe();
  }

  void _unlisten() {
    final ch = _live;
    _live = null;
    if (ch != null) {
      unawaited(
        _client
                ?.removeChannel(ch)
                .then(
                  (_) {},
                  onError: (Object e) => debugPrint('Realtime: $e'),
                ) ??
            Future.value(),
      );
    }
  }

  void _refresh() {
    if (!configured) return _set(SyncState.off);
    if (user == null) return _set(SyncState.signedOut);
    if (_vault == null) return _set(SyncState.needsPassphrase);
    if (!_running) _set(SyncState.idle, lastError);
  }

  /// Menyimpan alamat server sendiri (bila tidak memakai bawaan).
  Future<void> configure(String url, String key) async {
    if (!isSafeServerUrl(url)) {
      throw const SyncFailure('Alamat server harus diawali https://');
    }
    repo.settings.extra['sb_url'] = url.trim();
    repo.settings.extra['sb_key'] = key.trim();
    await repo.saveSettings();
    if (_ready) {
      // Supabase hanya bisa diinisialisasi sekali per sesi aplikasi.
      return _set(
        SyncState.error,
        'Tutup lalu buka lagi aplikasi untuk memakai server baru.',
      );
    }
    await start();
  }

  // ---------------------------------------------------------------- akun
  /// Mendaftar akun baru. Mengembalikan true bila langsung masuk; false bila
  /// perlu konfirmasi lewat tautan di email terlebih dahulu.
  Future<bool> signUp(String email, String password) async {
    final res = await _client!.auth.signUp(
      email: email.trim(),
      password: password,
    );
    _refresh();
    return res.session != null;
  }

  Future<void> signIn(String email, String password) async {
    await _client!.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    _refresh();
  }

  Future<void> resetPassword(String email) =>
      _client!.auth.resetPasswordForEmail(email.trim());

  /// Menyelesaikan atur ulang kata sandi akun dari alamat halaman yang terbuka
  /// setelah tautan di email diketuk (berisi `code=` atau `access_token=`).
  Future<void> recoverWithLink(String link, String newPassword) async {
    final uri = Uri.tryParse(link.trim());
    if (uri == null || !link.contains(RegExp(r'code=|access_token='))) {
      throw const SyncFailure(
        'Alamat tidak dikenali. Salin alamat lengkap halaman yang terbuka '
        'setelah tautan di email diketuk.',
      );
    }
    final auth = _client!.auth;
    await auth.getSessionFromUrl(uri);
    await auth.updateUser(UserAttributes(password: newPassword));
    _refresh();
  }

  SyncCore? get _core {
    final c = _client;
    final epoch = _epoch;
    return c == null
        ? null
        : (SyncCore(repo, c.rest, alive: () => epoch == _epoch)
            ..onPush = (done, total) {
              progress = 'Mengirim $done dari $total';
              notifyListeners();
            });
  }

  /// Apakah akun ini sudah punya brankas (berarti ini perangkat kedua dst.).
  Future<bool> hasVault() async => await _core!.meta() != null;

  /// Membuat brankas baru (perangkat pertama) atau membuka brankas yang ada
  /// dengan kata sandi sinkron atau kode pemulihan.
  /// Mengembalikan pesan galat, atau null bila berhasil.
  Future<String?> unlock(String secret) async {
    final core = _core!;
    final Vault v;
    final bool firstDevice;
    try {
      (v, firstDevice) = await core.open(secret);
    } on SyncFailure catch (e) {
      return e.message;
    }
    _vault = v;
    repo.settings.extra['vault_key'] = await v.exportKey();
    repo.settings.extra['sync_used'] = true;
    await core.afterOpen(firstDevice: firstDevice);
    _set(SyncState.idle);
    await syncNow();
    return null;
  }

  /// Kode pemulihan untuk membuka data di perangkat lain bila kata sandi
  /// sinkron terlupa. Null bila brankas belum terbuka.
  Future<String?> recoveryCode() async {
    final v = _vault;
    return v == null ? null : formatRecoveryCode(await v.exportKey());
  }

  /// Mengganti kata sandi sinkron (perangkat lain diminta kata sandi baru).
  Future<void> changePassphrase(String secret) async {
    // Sinkron yang sedang berjalan masih memakai kunci lama: tunggu selesai.
    while (_running) {
      await _inflight;
    }
    final core = _core!;
    final old = _vault;
    if (old == null) throw const VaultChanged();
    _running = true;
    _again = false;
    final done = Completer<void>();
    _inflight = done.future;
    _set(SyncState.syncing);
    try {
      _vault = await core.rekey(old, secret);
      repo.settings.extra['sync_used'] = true;
      await repo.saveSettings();
      lastSynced = DateTime.now();
      _set(SyncState.idle);
      unawaited(_listenShared());
    } on VaultChanged catch (e) {
      _lock();
      await repo.saveSettings();
      _set(SyncState.needsPassphrase, e.message);
      rethrow;
    } on SyncStopped {
      rethrow;
    } catch (e) {
      _set(SyncState.error, friendlyError(e));
      rethrow;
    } finally {
      _running = false;
      done.complete();
    }
    // Ada perubahan selama proses, atau sisa kiriman yang belum selesai.
    if (_again || repo.settings.extra['sync_clean'] != null) {
      unawaited(syncNow());
    }
  }

  /// Menghapus akun dan semua data di server, lalu keluar. Data di perangkat
  /// ini tetap ada. Mengembalikan false bila akun login belum bisa dihapus
  /// (fungsi server belum dipasang), meski datanya sudah terhapus.
  Future<bool> deleteAccount() async {
    _stop(); // jangan sampai ada kiriman yang masuk lagi setelah dihapus
    await _inflight;
    final bool full;
    try {
      full = await _core!.deleteAccount();
    } catch (_) {
      _refresh();
      rethrow;
    }
    // Buku bersamanya ikut hilang dari server.
    await repo.upsertAll([
      for (final b in repo.books)
        if (b.share != null) b..share = null,
    ]);
    await signOut();
    return full;
  }

  Future<void> signOut() async {
    _stop();
    try {
      await _client?.auth.signOut();
    } catch (e) {
      // Sesi bisa sudah tidak berlaku (mis. akun baru saja dihapus).
      debugPrint('Keluar: $e');
    }
    _lock();
    for (final f in onSignOut) {
      f();
    }
    await repo.saveSettings();
    _refresh();
  }

  /// Batas penyimpanan foto di server tercapai.
  bool photosFull = false;

  /// Buku bersama lewat akun yang sedang masuk. Null bila belum masuk atau
  /// brankasnya masih terkunci.
  SharedBooks? get shared {
    final core = _core;
    final id = user?.id;
    return core == null || id == null || _vault == null
        ? null
        : SharedBooks(core, id);
  }

  /// Kegagalan buku bersama tidak menahan sinkron catatan sendiri.
  Future<void> _shared(SyncCore core) async {
    final id = user?.id;
    if (id == null) return;
    try {
      await SharedBooks(core, id).run();
      sharedError = null;
    } on SyncStopped {
      rethrow;
    } catch (e) {
      debugPrint('Buku bersama belum tersinkron: ${e.runtimeType}');
      sharedError = friendlyError(e);
    }
  }

  /// Alasan buku bersama terakhir gagal disinkronkan.
  String? sharedError;

  /// Foto menyusul catatannya. Kegagalannya tidak menggagalkan sinkron.
  Future<bool> _photos(SyncCore core, Vault v) async {
    final p = PhotoSync(core);
    try {
      await p.run(v);
    } on SyncStopped {
      rethrow;
    } catch (e) {
      debugPrint('Foto struk belum tersinkron: ${e.runtimeType}');
    }
    return p.full;
  }

  /// Menyalakan atau mematikan sinkron foto struk di perangkat ini.
  Future<void> setPhotos(bool on) async {
    repo.settings.syncPhotos = on;
    repo.settings.extra.remove('photo_day');
    PhotoSync.retry();
    await repo.saveSettings();
    if (on) unawaited(syncNow());
  }

  /// Mengambil foto [t] yang dibuat di perangkat lain. False bila belum ada.
  Future<bool> fetchPhoto(Txn t) async {
    final core = _core;
    final v = _vault;
    if (core == null || v == null || user == null) return false;
    return PhotoSync(core).fetch(v, t);
  }

  void _lock() {
    _vault = null;
    photosFull = false;
    lastSynced = null;
    notice = null;
    repo.settings.extra
      ..remove('vault_key')
      ..remove('vault_salt')
      ..remove('sync_cursor')
      ..remove('sync_cursor_at')
      ..remove('sync_clean')
      ..remove('photo_day')
      ..remove('photo_reset')
      ..remove('sync_fresh');
  }

  // ---------------------------------------------------------------- sinkron
  void _schedule() {
    if (state == SyncState.syncing) {
      // Tabel yang berubah mungkin sudah lewat: sinkron sekali lagi sesudahnya.
      _again = true;
      return;
    }
    if (state != SyncState.idle && state != SyncState.error) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 3), syncNow);
  }

  /// Sinkron otomatis ditunda saat memakai data seluler bila pengguna memilih
  /// hemat kuota. Sinkron yang diminta langsung ([manual]) tetap jalan.
  bool heldForData = false;

  /// Untuk tes: menggantikan pemeriksaan jaringan berkuota.
  @visibleForTesting
  static Future<bool> Function() metered = Device.metered;

  Future<void> syncNow({bool manual = false}) async {
    final core = _core;
    final v = _vault;
    if (core == null || v == null || user == null) return;
    if (!manual && repo.settings.syncWifiOnly && await metered()) {
      if (!heldForData) {
        heldForData = true;
        notifyListeners();
      }
      return;
    }
    if (heldForData) {
      heldForData = false;
      notifyListeners();
    }
    if (_running) {
      _again = true;
      return _inflight;
    }
    _running = true;
    return _inflight = _sync(core, v);
  }

  Future<void> _sync(SyncCore core, Vault v) async {
    final epoch = _epoch;
    _set(SyncState.syncing);
    try {
      do {
        _again = false;
        await core.sync(v);
        await _shared(core);
        photosFull = await _photos(core, v);
      } while (_again && epoch == _epoch);
      if (epoch != _epoch) return;
      notice = core.tooLarge == 0
          ? null
          : '${core.tooLarge} data terlalu besar untuk disinkronkan dan hanya '
                'ada di perangkat ini.';
      lastSynced = DateTime.now();
      _set(SyncState.idle);
      for (final f in afterSync) {
        unawaited(
          f().catchError((Object e) => debugPrint('Setelah sinkron: $e')),
        );
      }
    } on SyncStopped {
      // Pengguna keluar atau menghapus data; status sudah diatur di sana.
    } on VaultChanged catch (e) {
      if (epoch != _epoch) return;
      _lock();
      await repo.saveSettings();
      _set(SyncState.needsPassphrase, e.message);
    } catch (e) {
      debugPrint('Sinkron gagal: $e');
      if (epoch == _epoch) _set(SyncState.error, friendlyError(e));
    } finally {
      _running = false;
      // Sudah masuk lagi (akun lain) selagi putaran lama belum berhenti.
      if (epoch != _epoch) {
        _refresh();
        if (_vault != null) scheduleMicrotask(syncNow);
      }
    }
  }
}
