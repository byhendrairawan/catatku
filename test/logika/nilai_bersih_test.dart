import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/asset.dart';
import 'package:catatku/domain/calc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  test(
    'nilai bersih memakai sisa pokok cicilan, bukan bunga mendatang',
    () async {
      final r = await Repository.open(
        () => newDatabaseFactoryMemory().openDatabase('nb.db'),
      );
      r.settings.onboarded = true;
      await r.removeSamples();
      final d =
          Debt(
              id: 'kpr',
              person: 'Bank',
              amount: 36000000,
              paid: 12000000,
              startDate: DateTime(2025, 12, 1),
            )
            ..tenor = 36
            ..installment = 1000000
            ..principal = 30000000;
      await r.upsert(d);
      final now = DateTime(2026, 12, 15);
      final left = principalLeftAt(d, now, now: now);
      expect(left, lessThan(24000000));
      expect(left, greaterThan(20000000));
      expect(netWorth(r, now).debts, left);
      expect(openDebtTotals(r.debts, now: now).owe, left);
      expect(balanceAt(r, now, now).debts, left);
    },
  );

  test('utang biasa tanpa pokok tetap sisa utangnya', () async {
    final r = await Repository.open(
      () => newDatabaseFactoryMemory().openDatabase('nb2.db'),
    );
    r.settings.onboarded = true;
    await r.removeSamples();
    await r.upsert(
      Debt(id: 'teman', person: 'Budi', amount: 500000, paid: 200000),
    );
    expect(netWorth(r, DateTime.now()).debts, 300000);
  });
}
