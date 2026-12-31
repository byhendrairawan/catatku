import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/version.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../data/seed.dart' show mergeDuplicateCategories;
import '../data/vault.dart';

/// Nama tabel untuk potongan foto struk di `vault_items` (lihat PhotoSync).
const photoTable = 'foto';

/// Inti sinkronisasi: membuka brankas, menarik, dan mengirim data lewat
/// PostgREST. Tidak bergantung pada Supabase Auth atau UI, sehingga bisa diuji
/// langsung dengan server PostgREST lokal (lihat test/integration/).
class SyncCore {
  SyncCore(this.repo, this.db, {this.alive});
  final Repository repo;
  final PostgrestClient db;

  /// Mengembalikan false bila sinkron ini harus berhenti (pengguna keluar,
  /// menghapus data, atau menghapus akun). Diperiksa sebelum setiap penulisan,
  /// supaya data yang baru dihapus tidak muncul lagi dari tarikan yang masih
  /// berjalan.
  final bool Function()? alive;

  static const page = 500;

  /// Batas ukuran satu baris di server (lihat vault_items_batas di sync.sql).
  static const maxBlob = 65536;

  /// Batas menunggu satu jawaban server. Sambungan yang putus diam-diam (ganti
  /// jaringan, HP tertidur) tidak pernah menjawab; tanpa batas ini sinkron
  /// berhenti di "Menyinkronkan…" sampai aplikasi ditutup.
  Duration timeout = const Duration(seconds: 45);

  /// Setelah kursor diam selama ini, tidak ada lagi baris yang bisa menyusul
  /// dengan waktu server lebih awal (lihat [pullStart]).
  Duration settle = const Duration(minutes: 1);

  /// Banyaknya data terkirim dari seluruh kiriman putaran ini.
  void Function(int done, int total)? onPush;

  /// Paling banyak baris dan ukuran satu kiriman.
  static const maxRows = 200, maxBatch = 1024 * 1024;

  Future<T> net<T>(Future<T> f) => f.timeout(timeout);

  /// Banyaknya data yang tidak dikirim di putaran terakhir karena melebihi
  /// [maxBlob]. Data lain tetap terkirim.
  int tooLarge = 0;

  void guard() {
    if (alive?.call() == false) throw const SyncStopped();
  }

  /// Baris brankas milik akun ini, atau null bila belum ada.
  Future<Map<String, dynamic>?> meta() =>
      net(db.from('vault_meta').select().maybeSingle());

  /// Membuat brankas (perangkat pertama) atau membukanya dengan kata sandi
  /// sinkron atau kode pemulihan. Melempar [SyncFailure] bila salah.
  /// Mengembalikan brankas dan apakah ini perangkat pertama.
  Future<(Vault, bool)> open(String secret) async {
    final m = await meta();
    if (m == null) {
      final salt = Vault.newSalt();
      final v = await Vault.derive(secret, salt, rounds: rounds);
      await net(
        db.from('vault_meta').insert({
          'salt': salt,
          'check_blob': await v.checkBlob(),
        }),
      );
      repo.settings.extra['vault_salt'] = salt;
      return (v, true);
    }
    repo.settings.extra['vault_salt'] = m['salt'];
    final check = m['check_blob'] as String;
    final code = parseRecoveryCode(secret);
    if (code != null) {
      final v = Vault.fromKey(code);
      if (await v.verify(check)) return (v, false);
    }
    final v = await Vault.derive(secret, m['salt'] as String, rounds: rounds);
    if (!await v.verify(check)) {
      throw const SyncFailure('Kata sandi sinkron atau kode pemulihan salah');
    }
    return (v, false);
  }

  /// Jumlah putaran PBKDF2 (diperkecil hanya di pengujian).
  int rounds = Vault.iterations;

  /// Menyiapkan data lokal setelah brankas terbuka. Di perangkat baru yang
  /// belum berisi catatan sendiri, data bawaan diganti data akun supaya tidak
  /// ganda. Penggantiannya baru dilakukan setelah tarikan pertama lengkap
  /// (lihat [sync]); kalau jaringan putus, data bawaan masih ada.
  Future<void> afterOpen({required bool firstDevice}) async {
    final x = repo.settings.extra;
    x.remove('sync_cursor');
    x.remove('sync_cursor_at');
    x.remove('sync_clean');
    if (!firstDevice && !repo.worthBackup) {
      x['sync_fresh'] = true;
    } else {
      x.remove('sync_fresh');
      await repo.markAllDirty();
    }
    await repo.saveSettings();
  }

  /// Memastikan brankas di server masih yang sama dengan kunci lokal.
  /// Salah bila kata sandi sinkron sudah diganti di perangkat lain atau akun
  /// dihapus; perangkat ini harus berhenti mengirim data dengan kunci lama.
  Future<bool> stillValid(Vault v) async {
    final m = await meta();
    if (m == null) return false;
    final salt = m['salt'] as String;
    final known = repo.settings.extra['vault_salt'] as String?;
    if (known == salt) return true;
    if (!await v.verify(m['check_blob'] as String)) return false;
    repo.settings.extra['vault_salt'] = salt;
    await repo.saveSettings();
    return true;
  }

  /// Satu putaran sinkron: tarik dulu, lalu kirim perubahan lokal.
  Future<void> sync(Vault v) async {
    final x = repo.settings.extra;
    final valid = await stillValid(v);
    guard();
    if (!valid) throw const VaultChanged();
    if (x['sync_fresh'] == true) {
      // Sempat dipakai mencatat sebelum tarikan pertama berhasil: gabungkan,
      // jangan diganti.
      final replace = !repo.worthBackup;
      if (!replace) await repo.markAllDirty();
      await pull(v, replace: replace);
      x.remove('sync_fresh');
      await repo.saveSettings();
    } else {
      await pull(v);
    }
    await push(v);
    await _cleanOldRows();
  }

  /// Setelah kata sandi diganti dan semua data terkirim dengan kunci baru:
  /// buang sisa baris berkunci lama. Dilanjutkan di sinkron berikutnya bila
  /// terputus.
  Future<void> _cleanOldRows() async {
    final until = repo.settings.extra['sync_clean'] as String?;
    if (until == null) return;
    guard();
    await net(db.from('vault_items').delete().lte('server_ts', until));
    repo.settings.extra.remove('sync_clean');
    await repo.saveSettings();
  }

  /// [replace]: isi lokal hanya data bawaan, jadi diganti seluruhnya bila akun
  /// sudah punya buku. Bila akun masih kosong, data bawaan dipakai dan dikirim.
  Future<void> pull(Vault v, {bool replace = false}) async {
    final rev = repo.remoteRev;
    try {
      await _pull(v, replace: replace);
    } catch (_) {
      // Halaman yang sudah masuk tetap ditampilkan. Baris itu tidak dianggap
      // baru lagi di sinkron berikutnya, jadi perapiannya dicatat di sini.
      if (repo.remoteRev != rev) {
        repo.settings.extra['sync_tidy'] = true;
        await repo.saveSettings();
      }
      rethrow;
    }
  }

  Future<void> _pull(Vault v, {required bool replace}) async {
    final saved = replace ? null : savedCursor(repo.settings.extra);
    var changed = false, skipped = false, bad = 0;
    final all = <(String, Json)>[];
    String? maxTs = saved;
    // Mulai sedikit sebelum kursor: baris yang ditulis bersamaan bisa saja
    // tercatat dengan waktu server sedikit lebih awal dari yang terakhir dibaca.
    // Membaca ulang aman, karena baris yang tidak lebih baru diabaikan.
    // Setelah kursor lama diam, itu tidak perlu lagi: tanpa ini, kiriman besar
    // (perangkat baru, pulihkan cadangan) terunduh ulang di setiap sinkron.
    final x = repo.settings.extra;
    final started = DateTime.now();
    final settled = saved != null && x['sync_cursor_at'] == 'diam';
    final from = settled ? saved : pullStart(saved);
    PullKey? after;
    while (true) {
      var q = db
          .from('vault_items')
          .select('tbl,id,blob,server_ts')
          .neq('tbl', photoTable);
      if (after != null) {
        q = q.or(after.filter);
      } else if (from != null) {
        q = settled ? q.gt('server_ts', from) : q.gte('server_ts', from);
      }
      // Satu kiriman (hingga 200 baris) memakai waktu server yang sama, jadi
      // halaman harus diurutkan dan dilanjutkan dengan (server_ts, tbl, id),
      // bukan server_ts saja — kalau tidak, sisa baris di batas halaman terlewat.
      // Catatan: order() di postgrest-dart bawaannya MENURUN, jadi wajib
      // ascending: true (versi lama keliru dan bisa berputar terus).
      final rows = await net(
        q
            .order('server_ts', ascending: true)
            .order('tbl', ascending: true)
            .order('id', ascending: true)
            .limit(page),
      );
      guard();
      final plain = <(String, String, String)>[];
      var n = 0;
      for (final r in rows) {
        // Membuka sandi berjalan di utas tampilan: beri jeda tiap 100 baris
        // supaya layar tetap bisa digambar saat sinkron pertama atau pulihkan.
        if (++n % 100 == 0) await Future<void>.delayed(Duration.zero);
        final t = r['tbl'] as String;
        if (!dataTables.contains(t)) {
          skipped = true;
          continue;
        }
        try {
          plain.add((
            t,
            r['id'] as String,
            await v.decrypt(r['blob'] as String),
          ));
        } catch (e) {
          skipped = true;
          if (bad++ == 0) {
            debugPrint('Baris $t/${r['id']} tidak bisa dibuka: $e');
          }
        }
      }
      // Mengurai dan memeriksa isinya di latar belakang bila banyak, seperti
      // saat sinkron pertama atau pulihkan.
      final dec = plain.length >= 50
          ? await compute(decodeRows, plain)
          : decodeRows(plain);
      final got = dec.ok;
      if (dec.bad > 0) {
        skipped = true;
        if (bad == 0) debugPrint('Baris tidak bisa dibuka: ${dec.why}');
        bad += dec.bad;
      }
      guard();
      if (replace) {
        all.addAll(got);
      } else {
        changed |= await repo.applyRemoteAll(got);
      }
      if (rows.isEmpty) break;
      final last = rows.last;
      after = PullKey(
        last['server_ts'] as String,
        last['tbl'] as String,
        last['id'] as String,
      );
      if (maxTs == null || after.ts.compareTo(maxTs) > 0) maxTs = after.ts;
      if (rows.length < page) break;
    }
    if (replace) {
      // Diperiksa lagi: pengguna bisa mulai mencatat selagi menunggu tarikan.
      if (!repo.worthBackup &&
          all.any((e) => e.$1 == tBooks && e.$2['deleted'] != true)) {
        await repo.replaceAll(all);
      } else {
        // Akun belum punya buku, atau sudah ada catatan baru: gabungkan.
        await repo.markAllDirty();
        await repo.applyRemoteAll(all);
      }
      changed = true;
    }
    guard();
    // Tidak ada yang baru: jangan menulis dan menggambar ulang semua layar.
    if (maxTs != null && maxTs != saved) {
      x['sync_cursor'] = maxTs;
      x['sync_cursor_at'] = started.toIso8601String();
      x['sync_tables'] = dataTables.length;
      if (skipped) {
        x['sync_skipped'] = appVersion;
      } else if (saved == null) {
        x.remove('sync_skipped');
      }
      await repo.saveSettings();
    } else if (saved != null && !settled) {
      final at = DateTime.tryParse('${x['sync_cursor_at']}');
      // Belum tercatat (versi lama), atau jam perangkat dimundurkan.
      if (at == null || at.isAfter(started)) {
        x['sync_cursor_at'] = started.toIso8601String();
        await repo.saveSettings();
      } else if (started.difference(at) >= settle) {
        x['sync_cursor_at'] = 'diam';
        await repo.saveSettings();
      }
    }
    if (changed || x['sync_tidy'] == true) {
      await repo.ensureBook();
      await mergeDuplicateCategories(repo);
      if (x.remove('sync_tidy') != null) await repo.saveSettings();
      repo.notifyRemote();
    }
  }

  /// Mengirim semua perubahan lokal. Beberapa tabel digabung dalam satu
  /// kiriman, dibatasi [maxRows] dan [maxBatch] supaya tetap lancar di jaringan
  /// lambat.
  Future<void> push(Vault v) async {
    tooLarge = 0;
    final dirty = [
      for (final t in dataTables)
        for (final e in repo.dirtyOf(t)) (t, e),
    ];
    var done = 0, bytes = 0;
    final rows = <Map<String, Object>>[];
    final sent = <String, Map<String, DateTime>>{};

    Future<void> flush() async {
      if (rows.isEmpty) return;
      guard();
      await net(
        db.from('vault_items').upsert(rows, onConflict: 'user_id,tbl,id'),
      );
      guard();
      await repo.markCleanAll(sent);
      done += rows.length;
      if (dirty.length > maxRows) onPush?.call(done, dirty.length);
      rows.clear();
      sent.clear();
      bytes = 0;
    }

    for (final (t, e) in dirty) {
      // Waktu dan isinya dibaca bersamaan: enkripsi menunggu, dan catatan
      // bisa diubah selagi itu.
      final at = e.updatedAt;
      final json = {...e.toJson(), 'dirty': false};
      // Hanya berlaku di perangkat ini (di web isinya fotonya sendiri).
      // Fotonya dikirim terpisah lewat PhotoSync.
      if (t == tTxns) json.remove('attachment');
      final blob = await v.encrypt(jsonEncode(json));
      // Batas yang sama dengan di server: satu baris yang ditolak akan
      // menggagalkan seluruh kiriman, terus-menerus.
      if (blob.length > maxBlob || e.id.isEmpty || e.id.length > 100) {
        tooLarge++;
        debugPrint('$t/${e.id} tidak bisa disinkronkan');
        continue;
      }
      if (rows.length >= maxRows || bytes + blob.length > maxBatch) {
        await flush();
      }
      bytes += blob.length;
      (sent[t] ??= {})[e.id] = at;
      rows.add({
        'tbl': t,
        'id': e.id,
        'blob': blob,
        'client_updated_at': at.toIso8601String(),
      });
    }
    await flush();
  }

  /// Mengganti kata sandi sinkron. Semua data dienkripsi ulang dengan kunci
  /// baru dari perangkat ini; perangkat lain akan diminta kata sandi baru.
  /// Dipakai juga saat kata sandi lama terlupa tetapi perangkat ini masih
  /// terbuka.
  Future<Vault> rekey(Vault old, String newSecret) async {
    // Ambil dulu perubahan terakhir dari perangkat lain supaya tidak hilang.
    await sync(old);
    // Semua harus dikirim ulang. Dicatat sebelum kuncinya diganti, supaya
    // tetap dilanjutkan bila aplikasi tertutup di tengah jalan.
    await repo.markAllDirty();
    final salt = Vault.newSalt();
    final v = await Vault.derive(newSecret, salt, rounds: rounds);
    // Brankas diganti lebih dulu: perangkat lain yang sinkron setelah ini
    // langsung berhenti (salt berbeda) dan tidak menulis data berkunci lama.
    await net(
      db
          .from('vault_meta')
          .update({'salt': salt, 'check_blob': await v.checkBlob()})
          .not('salt', 'is', null),
    );
    // Kunci baru langsung disimpan bersama salt-nya. Kalau pengiriman di bawah
    // gagal, sinkron berikutnya memakai kunci baru, bukan menulis data dengan
    // kunci lama yang tidak bisa dibuka perangkat lain.
    final x = repo.settings.extra;
    x['vault_salt'] = salt;
    x['vault_key'] = await v.exportKey();
    x['photo_reset'] = true;
    // Baris lama baru dihapus setelah penggantinya terkirim semua.
    if (x['sync_cursor'] != null) x['sync_clean'] = x['sync_cursor'];
    await repo.saveSettings();
    try {
      await push(v);
      await _cleanOldRows();
    } on SyncStopped {
      rethrow;
    } catch (e) {
      debugPrint('Kirim ulang setelah ganti kata sandi belum selesai: $e');
    }
    return v;
  }

  /// Menghapus akun beserta seluruh data di server. Bila fungsi
  /// `delete_my_account` belum dipasang di server, data tetap dihapus lewat
  /// RLS dan hasilnya false (akun login masih ada).
  Future<bool> deleteAccount() async {
    try {
      await net(db.rpc('delete_my_account'));
      return true;
    } on PostgrestException catch (e) {
      // PGRST202 = fungsi tidak ditemukan (sync.sql versi lama).
      if (e.code != 'PGRST202' && e.code != '42883') rethrow;
    }
    // Brankas dulu: perangkat lain langsung berhenti mengirim.
    await net(db.from('vault_meta').delete().not('salt', 'is', null));
    await net(db.from('vault_items').delete().not('id', 'is', null));
    // Data bot Telegram ikut dihapus (tabelnya mungkin tidak dipasang).
    for (final t in const [
      'telegram_links',
      'telegram_inbox',
      'telegram_summary',
    ]) {
      try {
        await net(db.from(t).delete().not('user_id', 'is', null));
      } on PostgrestException catch (e) {
        debugPrint('Hapus $t: $e');
      }
    }
    return false;
  }
}

/// Kesalahan yang pesannya boleh langsung ditampilkan ke pengguna.
class SyncFailure implements Exception {
  const SyncFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Sinkron dihentikan karena pengguna keluar atau menghapus data.
class SyncStopped extends SyncFailure {
  const SyncStopped() : super('Sinkron dihentikan');
}

/// Brankas di server sudah berganti (kata sandi diganti di perangkat lain)
/// atau dihapus.
class VaultChanged extends SyncFailure {
  const VaultChanged()
    : super(
        'Kata sandi sinkron sudah diganti atau akun dihapus dari perangkat '
        'lain. Masukkan kata sandi sinkron yang baru.',
      );
}

/// Kode pemulihan = kunci brankas (32 byte, base64) yang ditampilkan dalam
/// kelompok 4 karakter. Mengembalikan kunci base64, atau null bila bukan kode.
String? parseRecoveryCode(String input) {
  final s = input.replaceAll(RegExp(r'[\s-]'), '');
  if (!RegExp(r'^[A-Za-z0-9+/]{43}=$').hasMatch(s)) return null;
  try {
    return base64Decode(s).length == 32 ? s : null;
  } catch (_) {
    return null;
  }
}

/// Menampilkan kunci sebagai kode pemulihan yang mudah disalin.
String formatRecoveryCode(String key) {
  final b = StringBuffer();
  for (var i = 0; i < key.length; i += 4) {
    if (i > 0) b.write(' ');
    b.write(key.substring(i, (i + 4).clamp(0, key.length)));
  }
  return b.toString();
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

/// Kursor yang masih berlaku. Versi lama melewati baris dari tabel yang belum
/// dikenalnya, jadi setelah pembaruan membawa tabel baru semuanya dibaca ulang
/// sekali supaya data dari perangkat lain tidak tertinggal. Begitu juga bila
/// versi sebelumnya melewati baris yang belum dimengertinya.
String? savedCursor(Json extra) {
  if (extra['sync_tables'] != dataTables.length) return null;
  final by = extra['sync_skipped'];
  if (by != null && by != appVersion) return null;
  return extra['sync_cursor'] as String?;
}

/// Titik awal tarikan: kursor tersimpan dikurangi 2 menit (null = dari awal).
String? pullStart(String? cursor) {
  if (cursor == null) return null;
  final t = DateTime.tryParse(cursor);
  if (t == null) return null;
  return t.toUtc().subtract(const Duration(minutes: 2)).toIso8601String();
}

/// Isi baris yang sudah dibuka sandinya: (tabel, id, JSON). Baris rusak atau
/// yang isinya milik baris lain dilewati, bukan menggagalkan semua.
({List<(String, Json)> ok, int bad, String? why}) decodeRows(
  List<(String, String, String)> rows,
) {
  final ok = <(String, Json)>[];
  var bad = 0;
  String? why;
  for (final (t, id, text) in rows) {
    try {
      final j = Map<String, dynamic>.from(jsonDecode(text) as Map);
      // Isi harus milik baris itu sendiri; server tidak boleh menukarnya.
      if (j['id'] != id) throw const FormatException('Id tidak cocok');
      entityFromJson(t, j);
      ok.add((t, j));
    } catch (e) {
      bad++;
      why ??= '$t/$id: $e';
    }
  }
  return (ok: ok, bad: bad, why: why);
}
