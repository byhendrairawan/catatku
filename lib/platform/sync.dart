import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/repository.dart';
import '../data/seed.dart';
import '../data/vault.dart';

/// Alamat server Supabase bawaan aplikasi. Kunci publishable memang dirancang
/// untuk ditanam di aplikasi; keamanan data dijaga oleh RLS + enkripsi di perangkat.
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

enum SyncState { off, signedOut, needsPassphrase, idle, syncing, error }

/// Sinkronisasi terenkripsi antar perangkat lewat Supabase.
class SyncService extends ChangeNotifier {
  SyncService(this.repo);
  final Repository repo;

  static SyncService? instance;

  SyncState state = SyncState.off;
  String? lastError;
  DateTime? lastSynced;
  Vault? _vault;
  Timer? _debounce, _timer;
  bool _running = false, _again = false, _ready = false;
  StreamSubscription<AuthState>? _authSub;

  String get url =>
      (repo.settings.extra['sb_url'] as String?) ?? builtInSupabaseUrl;
  String get key =>
      (repo.settings.extra['sb_key'] as String?) ?? builtInSupabaseKey;
  bool get configured => url.isNotEmpty && key.isNotEmpty;
  SupabaseClient? get _client => _ready ? Supabase.instance.client : null;
  User? get user => _client?.auth.currentUser;

  void _set(SyncState s, [String? err]) {
    state = s;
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
        return _set(SyncState.error, 'Server tidak bisa dihubungi: $e');
      }
    }
    final k = repo.settings.extra['vault_key'] as String?;
    if (k != null) _vault = Vault.fromKey(k);
    repo.onLocalChange = _schedule;
    _authSub ??= _client!.auth.onAuthStateChange.listen((_) => _refresh());
    _timer ??= Timer.periodic(const Duration(minutes: 2), (_) => syncNow());
    _refresh();
    if (state == SyncState.idle) unawaited(syncNow());
  }

  void _refresh() {
    if (!configured) return _set(SyncState.off);
    if (user == null) return _set(SyncState.signedOut);
    if (_vault == null) return _set(SyncState.needsPassphrase);
    if (state != SyncState.syncing) _set(SyncState.idle, lastError);
  }

  /// Menyimpan alamat server sendiri (bila tidak memakai bawaan).
  Future<void> configure(String url, String key) async {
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

  /// Apakah akun ini sudah punya brankas (berarti ini perangkat kedua dst.).
  Future<bool> hasVault() async {
    final row = await _client!.from('vault_meta').select().maybeSingle();
    return row != null;
  }

  /// Membuat brankas baru (perangkat pertama) atau membuka brankas yang ada.
  /// Mengembalikan pesan galat, atau null bila berhasil.
  Future<String?> unlock(String passphrase) async {
    final c = _client!;
    final meta = await c.from('vault_meta').select().maybeSingle();
    Vault v;
    var firstDevice = false;
    if (meta == null) {
      final salt = Vault.newSalt();
      v = await Vault.derive(passphrase, salt);
      await c.from('vault_meta').insert({
        'salt': salt,
        'check_blob': await v.checkBlob(),
      });
      firstDevice = true;
    } else {
      v = await Vault.derive(passphrase, meta['salt'] as String);
      if (!await v.verify(meta['check_blob'] as String)) {
        return 'Kata sandi sinkron salah';
      }
    }
    _vault = v;
    repo.settings.extra['vault_key'] = await v.exportKey();
    repo.settings.extra.remove('sync_cursor');
    await repo.saveSettings();
    if (!firstDevice && repo.isPristine) {
      // Perangkat baru: pakai data akun, jangan gandakan data bawaan.
      await repo.clearAll();
    } else {
      _markAllDirty();
    }
    _set(SyncState.idle);
    await syncNow();
    if (repo.books.isEmpty) {
      await seedDefaults(repo);
      await syncNow();
    }
    return null;
  }

  /// Mengganti kata sandi sinkron: semua data dienkripsi ulang dengan kunci
  /// baru dan dikirim lagi, lalu penanda brankas diganti paling akhir. Perangkat
  /// lain akan diminta memasukkan kata sandi baru.
  Future<String?> changePassphrase(String oldPass, String newPass) async {
    final c = _client;
    if (c == null || user == null) return 'Belum masuk';
    final meta = await c.from('vault_meta').select().maybeSingle();
    if (meta == null) return 'Brankas belum dibuat';
    final old = await Vault.derive(oldPass, meta['salt'] as String);
    if (!await old.verify(meta['check_blob'] as String)) {
      return 'Kata sandi sinkron lama salah';
    }
    // Tarik dulu semua perubahan dari perangkat lain dengan kunci lama.
    await syncNow();
    if (state == SyncState.error) return lastError ?? 'Sinkron gagal';
    _changing = true;
    try {
      final salt = Vault.newSalt();
      final v = await Vault.derive(newPass, salt);
      _markAllDirty();
      await _push(c, v);
      await c
          .from('vault_meta')
          .update({'salt': salt, 'check_blob': await v.checkBlob()})
          .eq('user_id', user!.id);
      _vault = v;
      repo.settings.extra['vault_key'] = await v.exportKey();
      await repo.saveSettings();
    } catch (e) {
      // Data di server mungkin sebagian berkunci baru: kirim ulang dengan
      // kunci lama supaya tetap bisa dibuka semua perangkat.
      try {
        _markAllDirty();
        await _push(c, old);
      } catch (_) {}
      return 'Gagal mengganti kata sandi: $e';
    } finally {
      _changing = false;
    }
    _set(SyncState.idle);
    return null;
  }

  bool _changing = false;

  /// Memastikan kunci di perangkat ini masih cocok dengan brankas di server.
  /// Bila kata sandi diganti dari perangkat lain, minta kata sandi baru dan
  /// jangan mengirim data dengan kunci lama.
  Future<bool> _keyStillValid(SupabaseClient c, Vault v) async {
    final meta = await c.from('vault_meta').select().maybeSingle();
    if (meta == null) return true;
    if (await v.verify(meta['check_blob'] as String)) return true;
    _vault = null;
    repo.settings.extra
      ..remove('vault_key')
      ..remove('sync_cursor');
    await repo.saveSettings();
    return false;
  }

  void _markAllDirty() {
    for (final t in dataTables) {
      for (final e in repo.allOf(t)) {
        e.dirty = true;
      }
    }
  }

  Future<void> signOut() async {
    await _client?.auth.signOut();
    _vault = null;
    repo.settings.extra
      ..remove('vault_key')
      ..remove('sync_cursor');
    await repo.saveSettings();
    _refresh();
  }

  // ---------------------------------------------------------------- sinkron
  void _schedule() {
    if (state != SyncState.idle && state != SyncState.error) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 3), syncNow);
  }

  Future<void> syncNow() async {
    final c = _client;
    final v = _vault;
    if (c == null || v == null || user == null) return;
    if (_running) {
      _again = true;
      return;
    }
    if (_changing) return;
    _running = true;
    _set(SyncState.syncing);
    try {
      if (!await _keyStillValid(c, v)) {
        _set(
          SyncState.needsPassphrase,
          'Kata sandi sinkron sudah diganti di perangkat lain. Masukkan kata sandi yang baru.',
        );
        return;
      }
      do {
        _again = false;
        await _pull(c, v);
        await _push(c, v);
      } while (_again);
      lastSynced = DateTime.now();
      _set(SyncState.idle);
    } catch (e) {
      debugPrint('Sinkron gagal: $e');
      _set(SyncState.error, '$e');
    } finally {
      _running = false;
    }
  }

  Future<void> _pull(SupabaseClient c, Vault v) async {
    final saved = repo.settings.extra['sync_cursor'] as String?;
    var changed = false;
    String? maxTs = saved;
    // Mulai sedikit sebelum kursor: baris yang ditulis bersamaan bisa saja
    // tercatat dengan waktu server sedikit lebih awal dari yang terakhir dibaca.
    // Membaca ulang aman, karena baris yang tidak lebih baru diabaikan.
    final from = pullStart(saved);
    PullKey? after;
    while (true) {
      var q = c.from('vault_items').select('tbl,id,blob,server_ts');
      if (after != null) {
        q = q.or(after.filter);
      } else if (from != null) {
        q = q.gte('server_ts', from);
      }
      // Satu kiriman (hingga 200 baris) memakai waktu server yang sama, jadi
      // halaman harus diurutkan dan dilanjutkan dengan (server_ts, tbl, id),
      // bukan server_ts saja — kalau tidak, sisa baris di batas halaman terlewat.
      // Catatan: order() di postgrest-dart bawaannya MENURUN, jadi wajib
      // ascending: true (versi lama keliru dan bisa berputar terus).
      final rows = await q
          .order('server_ts', ascending: true)
          .order('tbl', ascending: true)
          .order('id', ascending: true)
          .limit(_page);
      for (final r in rows) {
        final t = r['tbl'] as String;
        if (!dataTables.contains(t)) continue;
        try {
          final j = jsonDecode(await v.decrypt(r['blob'] as String));
          changed |= await repo.applyRemote(t, Map<String, dynamic>.from(j));
        } catch (e) {
          debugPrint('Baris $t/${r['id']} tidak bisa dibuka: $e');
        }
      }
      if (rows.isEmpty) break;
      final last = rows.last;
      after = PullKey(
        last['server_ts'] as String,
        last['tbl'] as String,
        last['id'] as String,
      );
      if (maxTs == null || after.ts.compareTo(maxTs) > 0) maxTs = after.ts;
      if (rows.length < _page) break;
    }
    if (maxTs != null) repo.settings.extra['sync_cursor'] = maxTs;
    await repo.saveSettings();
    if (changed) {
      await mergeDuplicateCategories(repo);
      repo.notifyRemote();
    }
  }

  static const _page = 500;

  Future<void> _push(SupabaseClient c, Vault v) async {
    for (final t in dataTables) {
      final dirty = repo.dirtyOf(t);
      for (var i = 0; i < dirty.length; i += 200) {
        final chunk = dirty.sublist(i, (i + 200).clamp(0, dirty.length));
        final sent = {for (final e in chunk) e.id: e.updatedAt};
        final rows = [
          for (final e in chunk)
            {
              'tbl': t,
              'id': e.id,
              'blob': await v.encrypt(
                jsonEncode({...e.toJson(), 'dirty': false}),
              ),
              'client_updated_at': e.updatedAt.toIso8601String(),
            },
        ];
        await c.from('vault_items').upsert(rows, onConflict: 'user_id,tbl,id');
        for (final e in chunk) {
          await repo.markClean(t, e.id, sent[e.id]!);
        }
      }
    }
  }
}

/// Posisi baris terakhir yang sudah dibaca saat menarik data per halaman.
class PullKey {
  const PullKey(this.ts, this.tbl, this.id);
  final String ts, tbl, id;

  /// Filter PostgREST untuk baris sesudah posisi ini, urut (server_ts, tbl, id).
  String get filter {
    final t = '"$ts"';
    return 'server_ts.gt.$t,'
        'and(server_ts.eq.$t,tbl.gt.$tbl),'
        'and(server_ts.eq.$t,tbl.eq.$tbl,id.gt.$id)';
  }
}

/// Titik awal tarikan: kursor tersimpan dikurangi 2 menit (null = dari awal).
String? pullStart(String? cursor) {
  if (cursor == null) return null;
  final t = DateTime.tryParse(cursor);
  if (t == null) return null;
  return t.toUtc().subtract(const Duration(minutes: 2)).toIso8601String();
}
