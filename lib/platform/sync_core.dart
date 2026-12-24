import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/version.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../data/seed.dart' show mergeDuplicateCategories;
import '../data/vault.dart';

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

  /// Banyaknya data yang tidak dikirim di putaran terakhir karena melebihi
  /// [maxBlob]. Data lain tetap terkirim.
  int tooLarge = 0;

  void _guard() {
    if (alive?.call() == false) throw const SyncStopped();
  }

  /// Baris brankas milik akun ini, atau null bila belum ada.
  Future<Map<String, dynamic>?> meta() =>
      db.from('vault_meta').select().maybeSingle();

  /// Membuat brankas (perangkat pertama) atau membukanya dengan kata sandi
  /// sinkron atau kode pemulihan. Melempar [SyncFailure] bila salah.
  /// Mengembalikan brankas dan apakah ini perangkat pertama.
  Future<(Vault, bool)> open(String secret) async {
    final m = await meta();
    if (m == null) {
      final salt = Vault.newSalt();
      final v = await Vault.derive(secret, salt, rounds: rounds);
      await db.from('vault_meta').insert({
        'salt': salt,
        'check_blob': await v.checkBlob(),
      });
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
    x.remove('sync_clean');
    if (!firstDevice && repo.isPristine) {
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
    _guard();
    if (!valid) throw const VaultChanged();
    if (x['sync_fresh'] == true) {
      // Sempat dipakai mencatat sebelum tarikan pertama berhasil: gabungkan,
      // jangan diganti.
      final replace = repo.isPristine;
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
    _guard();
    await db.from('vault_items').delete().lte('server_ts', until);
    repo.settings.extra.remove('sync_clean');
    await repo.saveSettings();
  }

  /// [replace]: isi lokal hanya data bawaan, jadi diganti seluruhnya bila akun
  /// sudah punya buku. Bila akun masih kosong, data bawaan dipakai dan dikirim.
  Future<void> pull(Vault v, {bool replace = false}) async {
    final saved = replace ? null : savedCursor(repo.settings.extra);
    var changed = false, skipped = false, bad = 0;
    final all = <(String, Json)>[];
    String? maxTs = saved;
    // Mulai sedikit sebelum kursor: baris yang ditulis bersamaan bisa saja
    // tercatat dengan waktu server sedikit lebih awal dari yang terakhir dibaca.
    // Membaca ulang aman, karena baris yang tidak lebih baru diabaikan.
    final from = pullStart(saved);
    PullKey? after;
    while (true) {
      var q = db.from('vault_items').select('tbl,id,blob,server_ts');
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
          .limit(page);
      _guard();
      final got = <(String, Json)>[];
      for (final r in rows) {
        final t = r['tbl'] as String;
        if (!dataTables.contains(t)) {
          skipped = true;
          continue;
        }
        try {
          final j = Map<String, dynamic>.from(
            jsonDecode(await v.decrypt(r['blob'] as String)),
          );
          // Isi harus milik baris itu sendiri; server tidak boleh menukarnya.
          if (j['id'] != r['id']) throw const FormatException('Id tidak cocok');
          entityFromJson(
            t,
            j,
          ); // baris rusak dilewati, bukan menggagalkan semua
          got.add((t, j));
        } catch (e) {
          skipped = true;
          if (bad++ == 0) {
            debugPrint('Baris $t/${r['id']} tidak bisa dibuka: $e');
          }
        }
      }
      _guard();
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
      if (repo.isPristine &&
          all.any((e) => e.$1 == tBooks && e.$2['deleted'] != true)) {
        await repo.replaceAll(all);
      } else {
        // Akun belum punya buku, atau sudah ada catatan baru: gabungkan.
        await repo.markAllDirty();
        await repo.applyRemoteAll(all);
      }
      changed = true;
    }
    _guard();
    // Tidak ada yang baru: jangan menulis dan menggambar ulang semua layar.
    if (maxTs != null && maxTs != saved) {
      final x = repo.settings.extra;
      x['sync_cursor'] = maxTs;
      x['sync_tables'] = dataTables.length;
      if (skipped) {
        x['sync_skipped'] = appVersion;
      } else if (saved == null) {
        x.remove('sync_skipped');
      }
      await repo.saveSettings();
    }
    if (changed) {
      await repo.ensureBook();
      await mergeDuplicateCategories(repo);
      repo.notifyRemote();
    }
  }

  Future<void> push(Vault v) async {
    tooLarge = 0;
    for (final t in dataTables) {
      final dirty = repo.dirtyOf(t);
      for (var i = 0; i < dirty.length; i += 200) {
        final chunk = dirty.sublist(i, (i + 200).clamp(0, dirty.length));
        final sent = <String, DateTime>{};
        final rows = <Map<String, Object>>[];
        for (final e in chunk) {
          // Waktu dan isinya dibaca bersamaan: enkripsi menunggu, dan catatan
          // bisa diubah selagi itu.
          final at = e.updatedAt;
          final json = {...e.toJson(), 'dirty': false};
          // Foto struk tidak ikut tersinkron (di web isinya fotonya sendiri).
          if (t == tTxns) json.remove('attachment');
          final blob = await v.encrypt(jsonEncode(json));
          if (blob.length > maxBlob) {
            tooLarge++;
            debugPrint('$t/${e.id} terlalu besar untuk disinkronkan');
            continue;
          }
          sent[e.id] = at;
          rows.add({
            'tbl': t,
            'id': e.id,
            'blob': blob,
            'client_updated_at': at.toIso8601String(),
          });
        }
        if (rows.isEmpty) continue;
        _guard();
        await db.from('vault_items').upsert(rows, onConflict: 'user_id,tbl,id');
        _guard();
        await repo.markClean(t, sent);
      }
    }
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
    await db
        .from('vault_meta')
        .update({'salt': salt, 'check_blob': await v.checkBlob()})
        .not('salt', 'is', null);
    // Kunci baru langsung disimpan bersama salt-nya. Kalau pengiriman di bawah
    // gagal, sinkron berikutnya memakai kunci baru, bukan menulis data dengan
    // kunci lama yang tidak bisa dibuka perangkat lain.
    final x = repo.settings.extra;
    x['vault_salt'] = salt;
    x['vault_key'] = await v.exportKey();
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
      await db.rpc('delete_my_account');
      return true;
    } on PostgrestException catch (e) {
      // PGRST202 = fungsi tidak ditemukan (sync.sql versi lama).
      if (e.code != 'PGRST202' && e.code != '42883') rethrow;
    }
    // Brankas dulu: perangkat lain langsung berhenti mengirim.
    await db.from('vault_meta').delete().not('salt', 'is', null);
    await db.from('vault_items').delete().not('id', 'is', null);
    // Data bot Telegram ikut dihapus (tabelnya mungkin tidak dipasang).
    for (final t in const [
      'telegram_links',
      'telegram_inbox',
      'telegram_summary',
    ]) {
      try {
        await db.from(t).delete().not('user_id', 'is', null);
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
