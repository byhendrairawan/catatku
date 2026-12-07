// Integration test sinkronisasi multi-perangkat dan pemulihan cadangan.
//
// Butuh server PostgREST dengan skema supabase/sync.sql:
//   tool/sync_test_server.sh start
//   SYNC_TEST_URL=http://localhost:3000 flutter test test/integration
// Tanpa SYNC_TEST_URL, test di berkas ini dilewati.
import 'dart:convert';
import 'dart:io';

import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/data/vault.dart';
import 'package:catatku/platform/sync_core.dart';
import 'package:catatku/ui/screens/settings_screen.dart'
    show exportJson, parseBackup;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _url = Platform.environment['SYNC_TEST_URL'];
final _secret =
    Platform.environment['SYNC_TEST_JWT_SECRET'] ??
    'catatku-uji-rahasia-minimal-32-karakter!!';
const userA = '00000000-0000-4000-8000-00000000000a';
const userB = '00000000-0000-4000-8000-00000000000b';

String _b64(List<int> b) => base64Url.encode(b).replaceAll('=', '');

/// JWT HS256 seperti yang diterbitkan Supabase Auth untuk pengguna masuk.
Future<String> jwtFor(String sub) async {
  final header = _b64(utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})));
  final exp = DateTime.now().add(const Duration(hours: 1));
  final payload = _b64(
    utf8.encode(
      jsonEncode({
        'sub': sub,
        'role': 'authenticated',
        'exp': exp.millisecondsSinceEpoch ~/ 1000,
      }),
    ),
  );
  final mac = await Hmac.sha256().calculateMac(
    utf8.encode('$header.$payload'),
    secretKey: SecretKey(utf8.encode(_secret)),
  );
  return '$header.$payload.${_b64(mac.bytes)}';
}

/// Satu "perangkat": basis data lokal sendiri + koneksi ke server sebagai
/// pengguna tertentu.
class Device {
  Device._(this.repo, this.core);
  final Repository repo;
  final SyncCore core;
  Vault? vault;

  static Future<Device> create(
    String user, {
    bool fresh = true,
    bool samples = false,
  }) async {
    final repo = Repository(null);
    if (fresh) await seedDefaults(repo, withSamples: samples);
    final db = PostgrestClient(
      _url!,
      headers: {'Authorization': 'Bearer ${await jwtFor(user)}'},
    );
    return Device._(repo, SyncCore(repo, db)..rounds = 1000);
  }

  /// Alur yang sama dengan SyncService.unlock.
  Future<bool> unlock(String secret) async {
    final (v, first) = await core.open(secret);
    vault = v;
    await core.afterOpen(firstDevice: first);
    await core.sync(v);
    if (await core.seedIfEmpty()) await core.sync(v);
    return first;
  }

  Future<void> sync() => core.sync(vault!);

  Txn addTxn(int amount, String memo) {
    final t = Txn(
      id: newId(),
      bookId: repo.books.first.id,
      kind: TxKind.expense,
      amount: amount,
      categoryId: repo.categories
          .firstWhere((c) => c.kind == TxKind.expense)
          .id,
      accountId: repo.accounts.first.id,
      occurredAt: DateTime.now(),
      memo: memo,
    );
    repo.upsert(t);
    return t;
  }

  Txn? txn(String id) =>
      repo.allTxns.where((t) => t.id == id).cast<Txn?>().firstOrNull;
}

Future<void> resetServer() async {
  for (final u in [userA, userB]) {
    final db = PostgrestClient(
      _url!,
      headers: {'Authorization': 'Bearer ${await jwtFor(u)}'},
    );
    await db.rpc('test_ensure_user', params: {'uid': u});
    await db.from('vault_items').delete().not('id', 'is', null);
    await db.from('vault_meta').delete().not('salt', 'is', null);
  }
}

void main() {
  final skip = _url == null
      ? 'SYNC_TEST_URL belum diatur (lihat tool/sync_test_server.sh)'
      : null;

  setUp(() async {
    if (_url != null) await resetServer();
  });

  group('Sinkron multi-perangkat', () {
    test('perangkat kedua menerima data, perubahan, dan hapus', () async {
      final a = await Device.create(userA, samples: true);
      final t1 = a.addTxn(25000, 'makan siang');
      expect(await a.unlock('frasa-rahasia-uji'), isTrue);

      // HP baru: masih berisi data bawaan saja, jadi diganti data akun.
      final b = await Device.create(userA);
      expect(await b.unlock('frasa-rahasia-uji'), isFalse);
      expect(b.txn(t1.id)?.memo, 'makan siang');
      expect(b.repo.books.length, a.repo.books.length);
      expect(b.repo.accounts.length, a.repo.accounts.length);

      // Ubah di B, terima di A (yang terbaru menang).
      final onB = b.txn(t1.id)!..amount = 30000;
      await b.repo.upsert(onB);
      final t2 = b.addTxn(12000, 'parkir');
      await b.sync();
      await a.sync();
      expect(a.txn(t1.id)!.amount, 30000);
      expect(a.txn(t2.id)?.memo, 'parkir');

      // Hapus di A ikut terhapus di B.
      await a.repo.remove(a.txn(t2.id)!);
      await a.sync();
      await b.sync();
      expect(b.repo.allTxns.any((t) => t.id == t2.id), isFalse);
    });

    test(
      'ubahan bersamaan: yang terakhir diubah menang di semua perangkat',
      () async {
        final a = await Device.create(userA);
        final t = a.addTxn(10000, 'awal');
        await a.unlock('frasa-rahasia-uji');
        final b = await Device.create(userA);
        await b.unlock('frasa-rahasia-uji');

        await a.repo.upsert(a.txn(t.id)!..memo = 'dari A');
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await b.repo.upsert(b.txn(t.id)!..memo = 'dari B');
        await a.sync();
        await b.sync();
        await a.sync();
        expect(a.txn(t.id)!.memo, 'dari B');
        expect(b.txn(t.id)!.memo, 'dari B');
      },
    );

    test(
      'lebih dari satu halaman tarikan (500+ baris) tetap lengkap',
      () async {
        final a = await Device.create(userA);
        for (var i = 0; i < 650; i++) {
          a.addTxn(1000 + i, 'baris $i');
        }
        await a.unlock('frasa-rahasia-uji');
        final b = await Device.create(userA);
        await b.unlock('frasa-rahasia-uji');
        expect(
          b.repo.allTxns.where((t) => t.memo.startsWith('baris ')).length,
          650,
        );
      },
    );

    test('server hanya menyimpan teks terenkripsi', () async {
      final a = await Device.create(userA);
      a.addTxn(987654, 'rahasia-sekali');
      await a.unlock('frasa-rahasia-uji');
      final rows = await a.core.db.from('vault_items').select('blob');
      expect(rows, isNotEmpty);
      for (final r in rows) {
        expect(r['blob'], isNot(contains('rahasia-sekali')));
        expect(r['blob'], isNot(contains('987654')));
      }
    });

    test('akun lain tidak bisa membaca data (RLS)', () async {
      final a = await Device.create(userA);
      a.addTxn(5000, 'punya A');
      await a.unlock('frasa-rahasia-uji');
      final b = await Device.create(userB);
      expect(await b.core.db.from('vault_items').select(), isEmpty);
      expect(await b.core.meta(), isNull);
    });

    test('kata sandi sinkron salah ditolak', () async {
      final a = await Device.create(userA);
      await a.unlock('frasa-rahasia-uji');
      final b = await Device.create(userA);
      expect(() => b.unlock('salah-sandi-nya'), throwsA(isA<SyncFailure>()));
    });
  }, skip: skip);

  group('Mitigasi lupa kata sandi sinkron', () {
    test('kode pemulihan membuka data di perangkat baru', () async {
      final a = await Device.create(userA);
      final t = a.addTxn(42000, 'dengan kode');
      await a.unlock('frasa-rahasia-uji');
      final code = formatRecoveryCode(await a.vault!.exportKey());

      final b = await Device.create(userA);
      await b.unlock(code);
      expect(b.txn(t.id)?.memo, 'dengan kode');
    });

    test(
      'ganti kata sandi: data dienkripsi ulang, perangkat lama dikunci',
      () async {
        final a = await Device.create(userA);
        final t = a.addTxn(15000, 'sebelum ganti');
        await a.unlock('sandi-lama-123');
        final b = await Device.create(userA);
        await b.unlock('sandi-lama-123');
        final fromB = b.addTxn(7000, 'dari B sebelum ganti');
        await b.sync();

        // A lupa sandi lama tapi masih terbuka: ganti ke sandi baru.
        a.vault = await a.core.rekey(a.vault!, 'sandi-baru-456');
        expect(a.txn(fromB.id)?.memo, 'dari B sebelum ganti');

        // B masih memegang kunci lama: berhenti, tidak menulis data berkunci lama.
        b.addTxn(1, 'tidak boleh terkirim');
        expect(() => b.sync(), throwsA(isA<VaultChanged>()));

        // Sandi lama tidak berlaku, sandi baru membuka semua data.
        final c = await Device.create(userA);
        expect(() => c.unlock('sandi-lama-123'), throwsA(isA<SyncFailure>()));
        await c.unlock('sandi-baru-456');
        expect(c.txn(t.id)?.memo, 'sebelum ganti');
        expect(c.txn(fromB.id)?.memo, 'dari B sebelum ganti');
        expect(
          c.repo.allTxns.any((x) => x.memo == 'tidak boleh terkirim'),
          isFalse,
        );
      },
    );
  }, skip: skip);

  group('Pemulihan cadangan', () {
    test(
      'cadangan JSON dipulihkan di perangkat baru lalu tersinkron',
      () async {
        final a = await Device.create(userA, samples: true);
        final t = a.addTxn(55000, 'belanja bulanan');
        final backup = exportJson(a.repo);

        // Perangkat baru tanpa sinkron: pulihkan dari berkas.
        final c = await Device.create(userA, samples: true);
        await c.repo.restoreBackup(parseBackup(backup));
        expect(c.txn(t.id)?.memo, 'belanja bulanan');
        expect(c.repo.books.length, a.repo.books.length);
        expect(c.repo.accounts.length, a.repo.accounts.length);
        // Data contoh bawaan perangkat baru tidak tercampur.
        expect(
          c.repo.allTxns.where((x) => x.extra['sample'] == true).length,
          a.repo.allTxns.where((x) => x.extra['sample'] == true).length,
        );

        // Lalu aktifkan sinkron dari perangkat hasil pulihan.
        await c.unlock('frasa-rahasia-uji');
        final d = await Device.create(userA);
        await d.unlock('frasa-rahasia-uji');
        expect(d.txn(t.id)?.memo, 'belanja bulanan');
        expect(
          d.repo.balanceOf(d.repo.accounts.first),
          a.repo.balanceOf(a.repo.accounts.first),
        );
      },
    );

    test(
      'memulihkan cadangan lama menimpa ubahan yang lebih lama saja',
      () async {
        final a = await Device.create(userA);
        final t = a.addTxn(10000, 'versi 1');
        final backup = exportJson(a.repo);
        await a.unlock('frasa-rahasia-uji');

        await Future<void>.delayed(const Duration(milliseconds: 20));
        await a.repo.upsert(a.txn(t.id)!..memo = 'versi 2');
        await a.sync();

        // Pemulihan menulis ulang dengan waktu sekarang: versi cadangan menang
        // dan ikut tersebar ke perangkat lain.
        await a.repo.restoreBackup(parseBackup(backup));
        await a.sync();
        final b = await Device.create(userA);
        await b.unlock('frasa-rahasia-uji');
        expect(b.txn(t.id)?.memo, 'versi 1');
      },
    );
  }, skip: skip);

  group('Hapus akun', () {
    test('menghapus semua data server dan akun login', () async {
      final a = await Device.create(userA);
      a.addTxn(1000, 'akan dihapus');
      await a.unlock('frasa-rahasia-uji');
      final b = await Device.create(userA);
      await b.unlock('frasa-rahasia-uji');

      expect(await a.core.deleteAccount(), isTrue);
      expect(await a.core.db.from('vault_items').select(), isEmpty);
      expect(await a.core.meta(), isNull);
      // Perangkat lain berhenti tersinkron.
      expect(() => b.sync(), throwsA(isA<VaultChanged>()));
      // Data lokal tetap ada.
      expect(a.repo.allTxns.any((t) => t.memo == 'akan dihapus'), isTrue);
    });
  }, skip: skip);
}
