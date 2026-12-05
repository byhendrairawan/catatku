import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/calc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('evalExpression', () {
    test('angka biasa', () => expect(evalExpression('25000'), 25000));
    test('penjumlahan & pengurangan', () => expect(evalExpression('10000+2500-500'), 12000));
    test('perkalian didahulukan', () => expect(evalExpression('1000+2×3000'), 7000));
    test('pembagian', () => expect(evalExpression('9000÷3'), 3000));
    test('operator di akhir diabaikan', () => expect(evalExpression('5000+'), 5000));
    test('kosong = 0', () => expect(evalExpression(''), 0));
    test('bagi nol aman', () => expect(evalExpression('5000÷0'), 5000));
  });

  group('periodRange', () {
    final now = DateTime(2026, 12, 5); // Sabtu
    test('bulan standar', () => expect(periodRange(PeriodType.month, 0, now), DateRange(DateTime(2026, 12, 1), DateTime(2026, 12, 31))));
    test('bulan lalu', () => expect(periodRange(PeriodType.month, -1, now), DateRange(DateTime(2026, 11, 1), DateTime(2026, 11, 30))));
    test('bulan mulai tanggal 25', () => expect(periodRange(PeriodType.month, 0, now, monthStart: 25), DateRange(DateTime(2026, 11, 25), DateTime(2026, 12, 24))));
    test('minggu mulai Senin', () => expect(periodRange(PeriodType.week, 0, now), DateRange(DateTime(2026, 11, 30), DateTime(2026, 12, 6))));
    test('minggu mulai Minggu', () => expect(periodRange(PeriodType.week, 0, now, weekStart: DateTime.sunday), DateRange(DateTime(2026, 11, 29), DateTime(2026, 12, 5))));
    test('tahun depan', () => expect(periodRange(PeriodType.year, 1, now), DateRange(DateTime(2027, 1, 1), DateTime(2027, 12, 31))));
    test('lintas tahun', () => expect(periodRange(PeriodType.month, 1, now), DateRange(DateTime(2027, 1, 1), DateTime(2027, 1, 31))));
  });

  Txn tx(TxKind k, int amt, {String acc = 'a', String? to, String? cat, DateTime? at}) =>
      Txn(id: newId(), bookId: 'b', kind: k, amount: amt, accountId: acc, toAccountId: to, categoryId: cat, occurredAt: at ?? DateTime(2026, 12, 3));

  test('saldo akun memperhitungkan transfer', () {
    final a = Account(id: 'a', name: 'Bank', initialBalance: 100000);
    final b = Account(id: 'b2', name: 'Tabungan');
    final list = [tx(TxKind.income, 50000), tx(TxKind.expense, 20000), tx(TxKind.transfer, 30000, to: 'b2')];
    expect(accountBalance(a, list), 100000);
    expect(accountBalance(b, list), 30000);
  });

  test('anggaran hanya menghitung kategori terpilih dalam siklus', () {
    final b = Budget(id: 'x', name: 'Makan', cycle: Cycle.month, limit: 100000, items: [BudgetItem('food', 80000)]);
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
    final r = RecurringRule(id: 'r', bookId: 'b', amount: 1000, frequency: Frequency.month, nextDate: DateTime(2026, 10, 31));
    final made = dueRecurring(r, DateTime(2026, 12, 5), newId);
    expect(made.map((t) => ymd(t.occurredAt)), ['2026-10-31', '2026-11-30']);
    expect(ymd(r.nextDate), '2026-12-31');
  });

  test('csvEscape', () {
    expect(csvEscape('biasa'), 'biasa');
    expect(csvEscape('a,b'), '"a,b"');
    expect(csvEscape('kata "kutip"'), '"kata ""kutip"""');
  });

  group('sinkron', () {
    test('baris server diterima bila lokal bersih', () {
      final l = Book(id: '1', name: 'A', updatedAt: DateTime.utc(2026, 12, 5, 10));
      expect(shouldAcceptRemote(l, DateTime.utc(2026, 12, 5, 9)), isTrue);
    });
    test('perubahan lokal yang lebih baru dipertahankan', () {
      final l = Book(id: '1', name: 'A', updatedAt: DateTime.utc(2026, 12, 5, 10), dirty: true);
      expect(shouldAcceptRemote(l, DateTime.utc(2026, 12, 5, 9)), isFalse);
      expect(shouldAcceptRemote(l, DateTime.utc(2026, 12, 5, 11)), isTrue);
    });
    test('model bolak-balik JSON tanpa kehilangan kolom server', () {
      final t = Txn.fromJson({
        'id': 'x', 'book_id': 'b', 'kind': 'expense', 'amount': 1500, 'occurred_at': '2026-12-05T03:00:00.000Z', 'user_id': 'u1',
        'updated_at': '2026-12-05T03:00:01.000Z', 'deleted': false, 'reimburse': 1,
      });
      final row = t.toRow();
      expect(row['user_id'], 'u1');
      expect(row['amount'], 1500);
      expect(row.containsKey('dirty'), isFalse);
      expect(Txn.fromJson(t.toJson()).reimburse, 1);
    });
  });

  test('repository: upsert menandai dirty, applyRemote menggabungkan', () async {
    final repo = Repository(null);
    final b = Book(id: 'b1', name: 'Pribadi');
    await repo.upsert(b);
    expect(repo.books.single.dirty, isTrue);
    final sentAt = b.updatedAt;
    await repo.markClean(tBooks, 'b1', DateTime.now().toUtc(), sentAt);
    expect(repo.books.single.dirty, isFalse);
    final changed = await repo.applyRemote(tBooks, {...b.toJson(), 'name': 'Keluarga', 'updated_at': DateTime.now().toUtc().add(const Duration(seconds: 5)).toIso8601String()});
    expect(changed, isTrue);
    expect(repo.books.single.name, 'Keluarga');
  });
}
