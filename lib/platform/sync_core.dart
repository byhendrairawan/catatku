import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../data/seed.dart';
import '../data/vault.dart';

/// Inti sinkronisasi: membuka brankas, menarik, dan mengirim data lewat
/// PostgREST. Tidak bergantung pada Supabase Auth atau UI, sehingga bisa diuji
/// langsung dengan server PostgREST lokal (lihat test/integration/).
class SyncCore {
  SyncCore(this.repo, this.db);
  final Repository repo;
  final PostgrestClient db;

  static const page = 500;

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

  /// Menyiapkan data lokal setelah brankas terbuka. Perangkat baru yang belum
  /// berisi catatan sendiri dikosongkan dulu supaya data bawaan tidak ganda.
  Future<void> afterOpen({required bool firstDevice}) async {
    repo.settings.extra.remove('sync_cursor');
    await repo.saveSettings();
    if (!firstDevice && repo.isPristine) {
      await repo.clearAll();
    } else {
      markAllDirty();
    }
  }

  /// Setelah tarikan pertama: perangkat baru di akun kosong tetap butuh buku,
  /// kategori, dan akun bawaan.
  Future<bool> seedIfEmpty() async {
    if (repo.books.isNotEmpty) return false;
    await seedDefaults(repo);
    return true;
  }

  void markAllDirty() {
    for (final t in dataTables) {
      for (final e in repo.allOf(t)) {
        e.dirty = true;
      }
    }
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
    if (!await stillValid(v)) throw const VaultChanged();
    await pull(v);
    await push(v);
  }

  Future<void> pull(Vault v) async {
    final saved = savedCursor(repo.settings.extra);
    var changed = false;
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
      final got = <(String, Json)>[];
      for (final r in rows) {
        final t = r['tbl'] as String;
        if (!dataTables.contains(t)) continue;
        try {
          final j = Map<String, dynamic>.from(
            jsonDecode(await v.decrypt(r['blob'] as String)),
          );
          entityFromJson(
            t,
            j,
          ); // baris rusak dilewati, bukan menggagalkan semua
          got.add((t, j));
        } catch (e) {
          debugPrint('Baris $t/${r['id']} tidak bisa dibuka: $e');
        }
      }
      changed |= await repo.applyRemoteAll(got);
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
    // Tidak ada yang baru: jangan menulis dan menggambar ulang semua layar.
    if (maxTs != null && maxTs != saved) {
      repo.settings.extra['sync_cursor'] = maxTs;
      repo.settings.extra['sync_tables'] = dataTables.length;
      await repo.saveSettings();
    }
    if (changed) {
      await mergeDuplicateCategories(repo);
      repo.notifyRemote();
    }
  }

  Future<void> push(Vault v) async {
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
        await db.from('vault_items').upsert(rows, onConflict: 'user_id,tbl,id');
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
    final salt = Vault.newSalt();
    final v = await Vault.derive(newSecret, salt, rounds: rounds);
    // Brankas diganti lebih dulu: perangkat lain yang sinkron setelah ini
    // langsung berhenti (salt berbeda) dan tidak menulis data berkunci lama.
    await db
        .from('vault_meta')
        .update({'salt': salt, 'check_blob': await v.checkBlob()})
        .not('salt', 'is', null);
    await db.from('vault_items').delete().not('id', 'is', null);
    repo.settings.extra['vault_salt'] = salt;
    repo.settings.extra.remove('sync_cursor');
    await repo.saveSettings();
    markAllDirty();
    await push(v);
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
    await db.from('vault_items').delete().not('id', 'is', null);
    await db.from('vault_meta').delete().not('salt', 'is', null);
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
/// sekali supaya data dari perangkat lain tidak tertinggal.
String? savedCursor(Json extra) => extra['sync_tables'] == dataTables.length
    ? extra['sync_cursor'] as String?
    : null;

/// Titik awal tarikan: kursor tersimpan dikurangi 2 menit (null = dari awal).
String? pullStart(String? cursor) {
  if (cursor == null) return null;
  final t = DateTime.tryParse(cursor);
  if (t == null) return null;
  return t.toUtc().subtract(const Duration(minutes: 2)).toIso8601String();
}
