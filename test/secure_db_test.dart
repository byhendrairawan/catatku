import 'dart:io';

import 'package:catatku/data/db_factory_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_io.dart';

class MemVault implements KeyVault {
  String? v;
  bool broken = false;
  @override
  Future<String?> read() async {
    if (broken) throw Exception('keyring terkunci');
    return v;
  }

  @override
  Future<void> write(String value) async {
    if (broken) throw Exception('keyring terkunci');
    v = value;
  }
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('catatku'));
  tearDown(() => dir.deleteSync(recursive: true));

  final store = stringMapStoreFactory.store('transactions');

  Future<void> seedPlain(int n) async {
    final db = await databaseFactoryIo.openDatabase('${dir.path}/catatku.db');
    for (var i = 0; i < n; i++) {
      await store.record('t$i').put(db, {
        'memo': 'nasi padang $i',
        'amount': i,
      });
    }
    await StoreRef<String, Object?>('meta')
        .record('settings')
        .put(db, {'pin': '1234'});
    await db.close();
  }

  test('memindahkan data lama ke database terenkripsi', () async {
    await seedPlain(300);
    final vault = MemVault();
    final db = await openSecureDatabase(dir.path, 'catatku.db', vault);
    expect(DbStatus.encrypted, isTrue);
    expect(DbStatus.migrated, isTrue);
    expect(await store.count(db), 300);
    expect((await store.record('t7').get(db))!['memo'], 'nasi padang 7');
    await db.close();
    expect(File('${dir.path}/catatku.db').existsSync(), isFalse);
    final raw = File('${dir.path}/$secureDbName').readAsStringSync();
    expect(raw.contains('nasi padang'), isFalse);
    expect(raw.contains('1234'), isFalse);

    // Dibuka ulang dengan kunci yang sama.
    final again = await openSecureDatabase(dir.path, 'catatku.db', vault);
    expect(await store.count(again), 300);
    expect(DbStatus.migrated, isFalse);
    await again.close();
  });

  test('kunci tidak terbaca: data tidak disentuh dan galat jelas', () async {
    await seedPlain(3);
    final vault = MemVault();
    await (await openSecureDatabase(dir.path, 'catatku.db', vault)).close();
    vault.broken = true;
    expect(
      () => openSecureDatabase(dir.path, 'catatku.db', vault),
      throwsA(isA<DbKeyMissing>()),
    );
    expect(File('${dir.path}/$secureDbName').existsSync(), isTrue);
  });

  test('kunci salah: layar pemulihan, bukan aplikasi macet', () async {
    final vault = MemVault();
    final db = await openSecureDatabase(dir.path, 'catatku.db', vault);
    await store.record('a').put(db, {'x': 1});
    await db.close();
    final right = vault.v;
    vault.v = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=';
    // DbKeyMissing ditangkap main.dart dan menampilkan layar pemulihan.
    await expectLater(
      openSecureDatabase(dir.path, 'catatku.db', vault),
      throwsA(isA<DbKeyMissing>()),
    );
    // Berkasnya tidak disentuh: dengan kunci yang benar data kembali.
    vault.v = right;
    final again = await openSecureDatabase(dir.path, 'catatku.db', vault);
    expect((await store.record('a').get(again))!['x'], 1);
    await again.close();
  });

  test('tanpa penyimpanan kunci: tetap memakai berkas lama', () async {
    await seedPlain(5);
    final vault = MemVault()..broken = true;
    final db = await openSecureDatabase(dir.path, 'catatku.db', vault);
    expect(DbStatus.encrypted, isFalse);
    expect(DbStatus.problem, isNotNull);
    expect(await store.count(db), 5);
    await db.close();
  });

  test(
    'sisa berkas sementara dari pemindahan yang terputus dibersihkan',
    () async {
      await seedPlain(4);
      File('${dir.path}/$secureDbName.tmp').writeAsStringSync('rusak');
      final db = await openSecureDatabase(dir.path, 'catatku.db', MemVault());
      expect(await store.count(db), 4);
      await db.close();
      expect(File('${dir.path}/$secureDbName.tmp').existsSync(), isFalse);
    },
  );
}
