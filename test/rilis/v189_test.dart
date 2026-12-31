// v1.89: perbaikan dari pemeriksaan bug 31 Des 2026.
import 'dart:io';

import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/budget_alert.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/quick_entry.dart';
import 'package:catatku/platform/files_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<Repository> withOwnSetup() async {
    final r = Repository(null);
    await seedDefaults(r);
    await r.upsert(
      Account(
        id: 'bca-ku',
        name: 'BCA',
        initialBalance: 5000000,
        extra: {'own_balance': true},
      ),
    );
    await r.upsert(Budget(id: 'bud-ku', name: 'Makan', limit: 2000000));
    return r;
  }

  test(
    'dompet dan anggaran sendiri, tanpa transaksi, tidak boleh ditimpa',
    () async {
      final r = await withOwnSetup();
      expect(r.isPristine, isTrue);
      expect(r.worthBackup, isTrue);
      expect(r.hasOwnSetup, isTrue);
      // Dompet bawaan saja bukan isian sendiri.
      final fresh = Repository(null);
      await seedDefaults(fresh);
      expect(fresh.worthBackup, isFalse);
    },
  );

  test('dompet baru bersaldo nol juga dihitung isian sendiri', () async {
    final r = Repository(null);
    await seedDefaults(r);
    await r.upsert(Account(id: 'gopay', name: 'GoPay'));
    expect(r.worthBackup, isTrue);
  });

  test(
    'pulihkan cadangan tidak menghapus dompet dan anggaran sendiri',
    () async {
      final r = await withOwnSetup();
      await r.restoreBackup([
        Book(id: 'b-cad', name: 'Dari cadangan'),
        Account(id: 'acc-cad', name: 'Tunai'),
      ]);
      expect(r.accounts.map((a) => a.name), containsAll(['BCA', 'Tunai']));
      expect(r.budgets.map((b) => b.name), contains('Makan'));
    },
  );

  test('anggaran semua buku tidak menghitung buku usaha', () async {
    final r = Repository(null);
    final now = DateTime.now();
    final at = DateTime(now.year, now.month, now.day, 1);
    await r.upsertAll([
      Book(id: 'p', name: 'Pribadi'),
      Book(id: 'u', name: 'Toko', extra: {'business': true}),
      Account(id: 'a', name: 'Dompet', initialBalance: 50000000),
      Category(id: 'makan', name: 'Makanan', kind: TxKind.expense),
      Category(id: 'stok', name: 'Pembelian stok', kind: TxKind.expense),
      Budget(id: 'bb', name: 'Bulanan', limit: 5000000),
      Txn(
        id: 't1',
        bookId: 'p',
        kind: TxKind.expense,
        amount: 1000000,
        categoryId: 'makan',
        accountId: 'a',
        occurredAt: at,
      ),
      Txn(
        id: 't2',
        bookId: 'u',
        kind: TxKind.expense,
        amount: 8000000,
        categoryId: 'stok',
        accountId: 'a',
        occurredAt: at,
      ),
    ]);
    final b = r.budgets.single;
    expect(r.usageOf(b, now).spent, 1000000);
    expect(budgetAlerts(r, now, (v) => '$v'), isEmpty);
    expect(budgetWarning(r, r.txn('t2')!, now), isNull);
  });

  group('catat cepat', () {
    final cats = <Category>[];
    List<(int, String)> parse(String t) => [
      for (final p in parseQuickMany(t, cats)) (p.amount, p.memo),
    ];

    test('"m" di samping nominal lain berarti meter', () {
      expect(parse('kain 2m 15rb'), [(15000, 'kain 2m')]);
      expect(parse('beli kabel 10m 50rb'), [(50000, 'beli kabel 10m')]);
      expect(parse('modal 5m'), [(5000000000, 'modal')]);
      expect(parse('1m 500jt rumah'), [(1500000000, 'rumah')]);
      expect(parse('jual rumah 1,2M'), [(1200000000, 'jual rumah')]);
    });

    test('hitungan sebelum koma bukan nominal sendiri', () {
      expect(parse('makan 2 orang, 50rb'), [(50000, 'makan 2 orang')]);
      expect(parse('beli 2 kopi, 36rb'), [(36000, 'beli 2 kopi')]);
      expect(parse('kopi 18rb, 2 gelas'), [(18000, 'kopi, 2 gelas')]);
      expect(parse('makan 500, parkir 200'), [(500, 'makan'), (200, 'parkir')]);
      expect(parse('makan 25rb, parkir 2rb'), [
        (25000, 'makan'),
        (2000, 'parkir'),
      ]);
    });
  });

  test('tagihan tahunan Rp100.000 tetap Rp100.000 setahun', () {
    RecurringRule rule(Frequency f, int amount) => RecurringRule(
      id: 'r',
      bookId: 'b',
      amount: amount,
      frequency: f,
      nextDate: DateTime(2026),
    );
    expect(yearlyCost(rule(Frequency.year, 100000)), 100000);
    expect(yearlyCost(rule(Frequency.month, 50000)), 600000);
  });

  test('folder cadangan lama dipindah lagi walau folder baru sudah ada', () {
    final tmp = Directory.systemTemp.createTempSync('celengin');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final old = Directory('${tmp.path}/Catatku/cadangan')
      ..createSync(recursive: true);
    File('${old.path}/catatku-20261228.json').writeAsStringSync('lama');
    final now = Directory('${tmp.path}/Celengin/cadangan')
      ..createSync(recursive: true);
    File('${now.path}/celengin-20261231.json').writeAsStringSync('baru');
    adoptOldFolder(old, now);
    adoptOldNames(now.path);
    expect(Directory('${tmp.path}/Catatku').existsSync(), isFalse);
    expect(
      [for (final f in autoBackupsIn(now.path)) f.readAsStringSync()],
      ['baru', 'lama'],
    );
  });
}
