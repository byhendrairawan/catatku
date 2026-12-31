import 'package:catatku/data/models.dart';
import 'package:catatku/domain/forecast.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bayar kartu yang dijadwalkan tidak dikurangkan dua kali', () {
    final card = Account(id: 'k', name: 'BCA', type: AccountType.liability)
      ..statementDay = 25
      ..dueDay = 10;
    final bank = Account(id: 'a', name: 'Bank', initialBalance: 5000000);
    final now = DateTime(2027, 1, 5);
    Forecast run(List<Txn> extra) => forecastBalance(
      accounts: [bank, card],
      txns: [
        Txn(
          id: 'beli',
          bookId: 'b',
          kind: TxKind.expense,
          amount: 1000000,
          accountId: 'k',
          occurredAt: DateTime(2026, 12, 20),
        ),
        ...extra,
      ],
      rules: const [],
      debts: const [],
      now: now,
      withDaily: false,
      categoryName: (_) => '',
    );
    int total(Forecast f) => f.events.fold(0, (a, e) => a + e.amount);
    expect(total(run(const [])), -1000000);
    final bayar = Txn(
      id: 'bayar',
      bookId: 'b',
      kind: TxKind.transfer,
      amount: 1000000,
      accountId: 'a',
      toAccountId: 'k',
      occurredAt: DateTime(2027, 1, 9),
    );
    expect(total(run([bayar])), -1000000);
    // Bayar sebagian: sisanya tetap jadi tagihan.
    expect(total(run([bayar..amount = 400000])), -1000000);
  });
}
