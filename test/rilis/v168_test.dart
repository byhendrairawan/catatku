// Paket perbaikan v1.68: angka yang kurang tepat (paket 1).
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/txn_links.dart';
import 'package:catatku/domain/arisan.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/net_worth.dart';
import 'package:catatku/domain/csv_text.dart';
import 'package:catatku/domain/month.dart';
import 'package:catatku/domain/schedule.dart';
import 'package:catatku/domain/txn_filter.dart';
import 'package:catatku/domain/vehicle.dart';
import 'package:catatku/ui/sheets/csv_export.dart' show exportCsv;
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  r.settings.onboarded = true;
  await r.removeSamples();
  return r;
}

final _now = DateTime(2026, 12, 10, 12);

Txn _t(
  Repository r,
  String id,
  int amount, {
  TxKind kind = TxKind.expense,
  DateTime? at,
  String? book,
  String memo = '',
}) => Txn(
  id: id,
  bookId: book ?? r.defaultBookId,
  kind: kind,
  amount: amount,
  accountId: r.accounts.first.id,
  occurredAt: at ?? _now,
  memo: memo,
);

Debt _loan() =>
    Debt(
        id: 'd',
        person: 'Bank',
        amount: 10000000,
        startDate: DateTime(2026, 11, 15),
      )
      ..tenor = 10
      ..installment = 1000000;

void main() {
  group('jatah belanja', () {
    test('omzet buku usaha tidak menaikkan jatah pribadi', () async {
      final r = await _repo();
      await r.upsert(_t(r, 'gaji', 5000000, kind: TxKind.income));
      final before = currentMonthInsight(r, _now).todayQuota;
      await r.upsert(Book(id: 'usaha', name: 'Warung')..business = true);
      await r.upsert(
        _t(r, 'omzet', 30000000, kind: TxKind.income, book: 'usaha'),
      );
      await r.upsert(
        RecurringRule(
          id: 'sewa',
          bookId: 'usaha',
          kind: TxKind.expense,
          amount: 2000000,
          frequency: Frequency.month,
          nextDate: DateTime(2026, 12, 20),
        ),
      );
      expect(r.settings.selectedBookId, isNull);
      expect(before, greaterThan(0));
      expect(currentMonthInsight(r, _now).todayQuota, before);
      r.settings.selectedBookId = 'usaha';
      expect(currentMonthInsight(r, _now).income, 30000000);
    });

    test(
      'setoran target mengurangi jatah, penarikan mengembalikannya',
      () async {
        final r = await _repo();
        await r.upsert(_t(r, 'gaji', 5000000, kind: TxKind.income));
        final before = currentMonthInsight(r, _now);
        final acc = r.accounts.first.id;
        final g = Goal(id: 'g', name: 'Liburan', target: 9000000)
          // Uang lama saat target dibuat tidak mengurangi jatah.
          ..deposits.add(GoalDeposit(_now, 4000000))
          ..deposits.add(GoalDeposit(_now, 2200000, accountId: acc));
        await r.upsert(g);
        final after = currentMonthInsight(r, _now);
        expect(after.setAside, 2200000);
        expect(before.todayQuota - after.todayQuota, 2200000 ~/ after.daysLeft);
        expect(r.balanceOf(r.accounts.first), 5000000);
        expect(goalMoneyByAccount(r.goals), {acc: 2200000});
        final again = Goal.fromJson(g.toJson());
        expect(again.deposits.last.accountId, acc);
        await r.upsert(
          again..deposits.add(GoalDeposit(_now, -2200000, accountId: acc)),
        );
        expect(currentMonthInsight(r, _now).todayQuota, before.todayQuota);
        expect(goalMoneyByAccount(r.goals), isEmpty);
      },
    );

    test('iuran arisan hari ini tidak memakan jatah harian', () async {
      final r = await _repo();
      await r.upsert(_t(r, 'gaji', 5000000, kind: TxKind.income));
      final a = Arisan(
        id: 'a',
        name: 'RT',
        amount: 500000,
        members: ['A', 'B'],
        startDate: DateTime(2026, 12, 10),
      );
      await r.upsert(a);
      final before = currentMonthInsight(r, _now);
      await payArisan(r, a, 0, r.accounts.first.id, at: _now);
      final after = currentMonthInsight(r, _now);
      expect(after.spentToday, 0);
      expect(after.todayQuota, before.todayQuota);
    });
  });

  test('cicilan yang sudah dibayar sebagian tinggal kurangnya', () async {
    final d = _loan()..paid = 1600000;
    expect(installmentsLeft(d).take(2).map((x) => (x.n, x.pay)), [
      (2, 400000),
      (3, 1000000),
    ]);
    expect(installmentsLeft(d).fold(0, (a, x) => a + x.pay), d.remaining);
    final r = await _repo();
    final range = DateRange(DateTime(2027, 1, 1), DateTime(2027, 1, 31));
    await r.upsert(d);
    expect(reservedUntil(r, range, DateTime(2027, 1, 5)), 400000);
    expect(
      moneySchedule(r, DateTime(2027, 1, 5), days: 14).single.amount,
      400000,
    );
  });

  test('reimburse yang dimatikan tidak menyala lagi', () async {
    final r = await _repo();
    await r.upsert(_t(r, 'makan', 100000));
    await r.upsert(
      _t(r, 'ganti', 100000, kind: TxKind.income)
        ..reimburseOf = 'makan'
        ..deleted = true,
    );
    await restoreFromTrash(r, r.txn('ganti')!);
    expect(r.txn('makan')!.reimburse, 0);
    expect(r.txn('ganti')!.deleted, isFalse);
    expect(r.txn('ganti')!.personal, isTrue);
  });

  test('CSV menulis catatan yang dibagi per kategori', () async {
    final r = await _repo();
    final cats = r.allCategories
        .where((c) => c.kind == TxKind.expense && c.parentId == null)
        .take(2)
        .toList();
    await r.upsert(
      _t(r, 's', 100000, memo: 'Belanja')
        ..splits = [TxSplit(cats[0].id, 60000), TxSplit(cats[1].id, 40000)],
    );
    final rows = parseCsv(exportCsv(r)).skip(1).toList();
    expect(rows.map((x) => (x[3], x[6])), [
      (cats[0].name, '60000'),
      (cats[1].name, '40000'),
    ]);
    // Diimpor lagi ke aplikasi yang sama: sudah tercatat, tidak dobel.
    final parts = [
      _t(r, 'x', 60000, memo: 'Belanja'),
      _t(r, 'y', 40000, memo: 'Belanja'),
    ];
    expect(notRecorded(parts, r.allTxns), isEmpty);
  });

  test('kekayaan bersih berhenti di hari ini', () async {
    final r = await _repo();
    final now = DateTime.now();
    final a = r.accounts.first;
    await r.upsert(_t(r, 'kini', 300000, kind: TxKind.income, at: now));
    await r.upsert(
      _t(
        r,
        'nanti',
        1000000,
        kind: TxKind.income,
        at: DateTime(now.year, now.month, now.day + 2),
      ),
    );
    expect(r.balanceOf(a), 1300000);
    expect(r.balanceToday(a), 300000);
    expect(netWorthHistory(r.accounts, r.allTxns, now).last.$2, 300000);
  });

  test('pencarian mencocokkan tiap kata', () async {
    final r = await _repo();
    final t = _t(r, 'k', 25000, memo: 'Kopi sama Budi');
    expect(txnMatches(r, t, 'kopi budi'), isTrue);
    expect(txnMatches(r, t, 'budi  kopi'), isTrue);
    expect(txnMatches(r, t, 'kopi ani'), isFalse);
    expect(txnMatches(r, t, 'Rp 25.000'), isTrue);
    expect(txnMatches(r, t, 'Rp 99.000'), isFalse);
    expect(txnMatches(r, t, ''), isTrue);
  });
}
