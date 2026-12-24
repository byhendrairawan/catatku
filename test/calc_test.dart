import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/calc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('evalExpression', () {
    test('angka biasa', () => expect(evalExpression('25000'), 25000));
    test(
      'penjumlahan & pengurangan',
      () => expect(evalExpression('10000+2500-500'), 12000),
    );
    test(
      'perkalian didahulukan',
      () => expect(evalExpression('1000+2×3000'), 7000),
    );
    test('pembagian', () => expect(evalExpression('9000÷3'), 3000));
    test(
      'operator di akhir diabaikan',
      () => expect(evalExpression('5000+'), 5000),
    );
    test('kosong = 0', () => expect(evalExpression(''), 0));
    test('bagi nol aman', () => expect(evalExpression('5000÷0'), 5000));
  });

  group('periodRange', () {
    final now = DateTime(2026, 12, 5); // Sabtu
    test(
      'bulan standar',
      () => expect(
        periodRange(PeriodType.month, 0, now),
        DateRange(DateTime(2026, 12, 1), DateTime(2026, 12, 31)),
      ),
    );
    test(
      'bulan lalu',
      () => expect(
        periodRange(PeriodType.month, -1, now),
        DateRange(DateTime(2026, 11, 1), DateTime(2026, 11, 30)),
      ),
    );
    test(
      'bulan mulai tanggal 25',
      () => expect(
        periodRange(PeriodType.month, 0, now, monthStart: 25),
        DateRange(DateTime(2026, 11, 25), DateTime(2026, 12, 24)),
      ),
    );
    test(
      'minggu mulai Senin',
      () => expect(
        periodRange(PeriodType.week, 0, now),
        DateRange(DateTime(2026, 11, 30), DateTime(2026, 12, 6)),
      ),
    );
    test(
      'minggu mulai Minggu',
      () => expect(
        periodRange(PeriodType.week, 0, now, weekStart: DateTime.sunday),
        DateRange(DateTime(2026, 11, 29), DateTime(2026, 12, 5)),
      ),
    );
    test(
      'tahun depan',
      () => expect(
        periodRange(PeriodType.year, 1, now),
        DateRange(DateTime(2027, 1, 1), DateTime(2027, 12, 31)),
      ),
    );
    test(
      'lintas tahun',
      () => expect(
        periodRange(PeriodType.month, 1, now),
        DateRange(DateTime(2027, 1, 1), DateTime(2027, 1, 31)),
      ),
    );
  });

  Txn tx(
    TxKind k,
    int amt, {
    String acc = 'a',
    String? to,
    String? cat,
    DateTime? at,
  }) => Txn(
    id: newId(),
    bookId: 'b',
    kind: k,
    amount: amt,
    accountId: acc,
    toAccountId: to,
    categoryId: cat,
    occurredAt: at ?? DateTime(2026, 12, 3),
  );

  test('saldo akun memperhitungkan transfer', () {
    final a = Account(id: 'a', name: 'Bank', initialBalance: 100000);
    final b = Account(id: 'b2', name: 'Tabungan');
    final list = [
      tx(TxKind.income, 50000),
      tx(TxKind.expense, 20000),
      tx(TxKind.transfer, 30000, to: 'b2'),
    ];
    expect(accountBalance(a, list), 100000);
    expect(accountBalance(b, list), 30000);
  });

  test('anggaran hanya menghitung kategori terpilih dalam siklus', () {
    final b = Budget(
      id: 'x',
      name: 'Makan',
      cycle: Cycle.month,
      limit: 100000,
      items: [BudgetItem('food', 80000)],
    );
    final list = [
      tx(TxKind.expense, 30000, cat: 'food'),
      tx(TxKind.expense, 10000, cat: 'food', at: DateTime(2026, 11, 30)),
      tx(TxKind.expense, 50000, cat: 'fun'),
    ];
    final u = budgetUsage(b, list, DateTime(2026, 12, 5));
    expect(u.spent, 30000);
    expect(u.items['food'], 30000);
    expect(u.ratio(b.limit), .3);
  });

  test('transaksi berulang dibuat sampai hari ini lalu tanggal maju', () {
    final r = RecurringRule(
      id: 'r',
      bookId: 'b',
      amount: 1000,
      frequency: Frequency.month,
      nextDate: DateTime(2026, 10, 31),
    );
    final made = dueRecurring(r, DateTime(2026, 12, 5));
    expect(made.map((t) => ymd(t.occurredAt)), ['2026-10-31', '2026-11-30']);
    expect(ymd(r.nextDate), '2026-12-31');
  });

  test('csvEscape', () {
    expect(csvEscape('biasa'), 'biasa');
    expect(csvEscape('a,b'), '"a,b"');
    // Rumus dari catatan tidak boleh dijalankan Excel; angka tetap angka.
    expect(csvEscape('=1+1'), "'=1+1");
    expect(csvEscape('@SUM(A1)'), "'@SUM(A1)");
    expect(csvEscape('-5000'), '-5000');
    expect(csvEscape('kata "kutip"'), '"kata ""kutip"""');
  });

  test('model bolak-balik JSON tanpa kehilangan kolom tambahan', () {
    final t = Txn.fromJson({
      'id': 'x',
      'book_id': 'b',
      'kind': 'expense',
      'amount': 1500,
      'occurred_at': '2026-12-05T03:00:00.000Z',
      'sample': true,
      'updated_at': '2026-12-05T03:00:01.000Z',
      'deleted': false,
      'reimburse': 1,
    });
    final j = t.toJson();
    expect(j['sample'], isTrue);
    expect(Txn.fromJson(j).reimburse, 1);
    final g = Goal.fromJson(
      Goal(
        id: 'g',
        name: 'Dana darurat',
        target: 1000,
        saved: 250,
        deadline: DateTime(2027, 6, 1),
        deposits: [GoalDeposit(DateTime(2026, 12, 1), 250)],
      ).toJson(),
    );
    expect(g.deposits.single.amount, 250);
    expect(g.deadline, DateTime(2027, 6, 1));
    final d = Debt.fromJson(
      Debt(
        id: 'd',
        person: 'Budi',
        kind: DebtKind.lend,
        amount: 500,
        paid: 200,
      ).toJson(),
    );
    expect(d.kind, DebtKind.lend);
    expect(d.remaining, 300);
  });

  group('insight', () {
    final cur = DateRange(DateTime(2026, 12, 1), DateTime(2026, 12, 31));
    final prev = DateRange(DateTime(2026, 11, 1), DateTime(2026, 11, 30));
    Txn e(int d, int m, int a, {String cat = 'c1'}) => Txn(
      id: '$m-$d-$a',
      bookId: 'b',
      kind: TxKind.expense,
      amount: a,
      categoryId: cat,
      occurredAt: DateTime(2026, m, d, 10),
    );
    final list = [
      e(1, 12, 100000),
      e(5, 12, 50000, cat: 'c2'),
      e(10, 12, 60000), // Desember
      e(2, 11, 80000), e(9, 11, 70000), e(20, 11, 500000), // November
      Txn(
        id: 'i',
        bookId: 'b',
        kind: TxKind.income,
        amount: 3100000,
        occurredAt: DateTime(2026, 12, 1),
      ),
    ];
    final x = monthInsight(list, cur, prev, DateTime(2026, 12, 10, 15));
    test('pengeluaran & perbandingan di hari yang sama', () {
      expect(x.spent, 210000);
      expect(x.prevSpentToDate, 150000); // 20 Nov belum dihitung
      expect(x.changePct, closeTo(.4, 1e-9));
    });
    test('proyeksi, rata-rata, dan batas aman per hari', () {
      expect(x.dailyAvg, 21000);
      expect(x.projected, 651000);
      expect(x.daysLeft, 22);
      expect(x.safePerDay, ((3100000 - 210000) / 22).floor());
      expect(x.topCategoryId, 'c1');
      expect(x.topAmount, 160000);
    });
    test('batas aman memakai anggaran bila ada', () {
      expect(
        monthInsight(
          list,
          cur,
          prev,
          DateTime(2026, 12, 10),
          budget: 430000,
        ).safePerDay,
        10000,
      );
    });
  });

  test('tagihan mendatang & biaya per bulan', () {
    final r = RecurringRule(
      id: 'r',
      bookId: 'b',
      amount: 120000,
      frequency: Frequency.month,
      nextDate: DateTime(2026, 12, 20),
    );
    final w = RecurringRule(
      id: 'w',
      bookId: 'b',
      amount: 10000,
      frequency: Frequency.week,
      nextDate: DateTime(2026, 12, 7),
    );
    final up = upcomingBills([r, w], DateTime(2026, 12, 5), days: 30);
    expect(up.map((u) => u.date.day).toList(), [7, 14, 20, 21, 28, 4]);
    expect(monthlyCost(r), 120000);
    expect(monthlyCost(w), 43333);
  });

  test('kebutuhan setoran bulanan target', () {
    final g = Goal(
      id: 'g',
      name: 'Laptop',
      target: 12000000,
      saved: 3000000,
      deadline: DateTime(2027, 5, 31),
    );
    expect(
      goalMonthlyNeed(g, DateTime(2026, 12, 5)),
      1500000,
    ); // 6 bulan (Des–Mei)
    expect(
      goalMonthlyNeed(
        Goal(id: 'x', name: 'x', target: 10),
        DateTime(2026, 12, 5),
      ),
      isNull,
    );
  });

  test(
    'repository menyimpan dan menyaring target, utang, data contoh',
    () async {
      final repo = Repository(null);
      await repo.upsertAll([
        Goal(
          id: 'g1',
          name: 'Liburan',
          target: 5000000,
          extra: {'sample': true},
        ),
        Debt(id: 'd1', person: 'Ani', amount: 200000),
      ]);
      expect(repo.goals.single.name, 'Liburan');
      expect(repo.debts.single.person, 'Ani');
      await repo.removeSamples();
      expect(repo.goals, isEmpty);
      expect(repo.debts, hasLength(1));
    },
  );
}
