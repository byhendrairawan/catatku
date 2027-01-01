// Versi 1.98: alat rencana keuangan baru.
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/loan.dart';
import 'package:catatku/domain/money_plans.dart';
import 'package:catatku/ui/sheets/money_plan_sheets.dart' show spanText;
import 'package:flutter_test/flutter_test.dart';

Future<Repository> _repo() async {
  final r = Repository(null);
  await seedDefaults(r);
  return r;
}

Txn _t(
  Repository r,
  String cat,
  int amount,
  DateTime at, {
  String memo = '',
  TxKind kind = TxKind.expense,
}) => Txn(
  id: newId(),
  bookId: r.defaultBookId,
  kind: kind,
  amount: amount,
  categoryId: r.byPath(kind, cat)!.id,
  accountId: r.accounts.first.id,
  occurredAt: at,
  memo: memo,
);

void main() {
  group('bebas finansial', () {
    test('25 kali pengeluaran setahun untuk aturan 4%', () {
      expect(freedomNumber(5000000), 1500000000);
      expect(freedomNumber(5000000, withdraw: 5), 1200000000);
      expect(freedomNumber(5000000, withdraw: 0), 0);
    });

    test('bulan sampai tercapai', () {
      expect(monthsToReach(1000, 1000, 0, 0), 0);
      expect(monthsToReach(1200, 0, 100, 0), 12);
      // Dengan hasil, lebih cepat daripada tanpa hasil.
      expect(monthsToReach(120000000, 0, 1000000, 6)!, lessThan(120));
      expect(monthsToReach(1000, 0, 0, 0), isNull);
    });

    test('dari catatan', () async {
      final r = await _repo();
      final now = DateTime(2027, 1, 15);
      for (var m = 1; m <= 3; m++) {
        await r.upsert(
          _t(
            r,
            'Gaji',
            10000000,
            DateTime(2026, 9 + m, 1),
            kind: TxKind.income,
          ),
        );
        await r.upsert(_t(r, 'Makanan', 6000000, DateTime(2026, 9 + m, 2)));
      }
      final f = freedomOf(r, now);
      expect(f.expense, 6000000);
      expect(f.target, 1800000000);
      expect(f.monthlySave, 4000000);
      expect(f.months, isNotNull);
      expect(f.progress, inInclusiveRange(0, 1));
    });
  });

  group('mampu cicil', () {
    test('batas 30% dikurangi cicilan berjalan', () {
      expect(affordable(10000000, 1000000).maxInstallment, 2000000);
      expect(affordable(10000000, 4000000).maxInstallment, 0);
    });

    test('pokok kebalikan dari cicilan, tidak pernah lewat batas', () {
      for (final method in LoanMethod.values) {
        for (final (pay, rate, n) in [
          (2000000, 11.0, 60),
          (1500000, 0.0, 24),
          (3333333, 7.5, 180),
        ]) {
          final p = principalFor(pay, rate, n, method);
          expect(loan(p, rate, n, method)!.installment, lessThanOrEqualTo(pay));
          // Seribu rupiah lebih sudah lewat batas, atau sangat dekat.
          final more = loan(p + 1000, rate, n, method)!.installment;
          expect(more, greaterThan(pay - 1000));
        }
      }
      expect(principalFor(0, 10, 12, LoanMethod.annuity), 0);
      expect(principalFor(1000000, 0, 12, LoanMethod.flat), 12000000);
    });
  });

  group('bagi bonus', () {
    test('urutan dan batas tiap pos, jumlahnya selalu utuh', () {
      final parts = splitBonus(
        10000000,
        monthlyExpense: 5000000,
        liquid: 12000000,
        cardDebt: 2000000,
        goalsLeft: 100000000,
        zakat: true,
      );
      final by = {for (final p in parts) p.key: p.amount};
      expect(by['zakat'], 250000);
      expect(by['fun'], 975000);
      expect(by['debt'], 2000000);
      expect(by['emergency'], 2925000); // kurang 3 juta, dibatasi 30%
      expect(by['goals'], 1950000);
      expect(parts.fold<int>(0, (a, p) => a + p.amount), 10000000);
      expect(parts.last.key, 'save');
    });

    test('tanpa utang dan dana darurat cukup', () {
      final parts = splitBonus(
        1000000,
        monthlyExpense: 1000000,
        liquid: 9000000,
        cardDebt: 0,
        goalsLeft: 0,
      );
      expect([for (final p in parts) p.key], ['fun', 'save']);
      expect(
        splitBonus(0, monthlyExpense: 1, liquid: 0, cardDebt: 0, goalsLeft: 0),
        isEmpty,
      );
    });
  });

  group('bocor halus', () {
    test('belanja kecil yang sering, dikelompokkan menurut catatan', () async {
      final r = await _repo();
      final now = DateTime(2027, 1, 30);
      for (var i = 0; i < 12; i++) {
        await r.upsert(
          _t(
            r,
            'Makanan',
            25000,
            now.subtract(Duration(days: i * 5)),
            memo: 'Kopi susu',
          ),
        );
      }
      // Sekali bayar besar dan yang jarang tidak dihitung.
      for (var i = 0; i < 8; i++) {
        await r.upsert(
          _t(
            r,
            'Makanan',
            80000,
            now.subtract(Duration(days: i)),
            memo: 'Resto',
          ),
        );
      }
      for (var i = 0; i < 3; i++) {
        await r.upsert(
          _t(
            r,
            'Makanan',
            10000,
            now.subtract(Duration(days: i)),
            memo: 'Parkir',
          ),
        );
      }
      final l = smallLeaks(r, now);
      expect(l, hasLength(1));
      expect(l.first.name, 'Kopi susu');
      expect(l.first.count, 12);
      expect(l.first.perYear, (300000 * 365 / 90).round());
      expect(l.first.tenYears(5), greaterThan(l.first.perYear * 10));
    });
  });

  group('biaya hidup', () {
    test('tanpa catatan setahun lalu tidak dibandingkan', () async {
      final r = await _repo();
      await r.upsert(_t(r, 'Makanan', 100000, DateTime(2026, 12, 5)));
      expect(livingCost(r, DateTime(2027, 1, 15)), isNull);
    });

    test('per kategori, yang paling naik dulu', () async {
      final r = await _repo();
      final now = DateTime(2027, 1, 15);
      for (var m = 10; m <= 12; m++) {
        await r.upsert(_t(r, 'Makanan', 1000000, DateTime(2025, m, 5)));
        await r.upsert(_t(r, 'Transportasi', 500000, DateTime(2025, m, 5)));
        await r.upsert(_t(r, 'Makanan', 1200000, DateTime(2026, m, 5)));
        await r.upsert(_t(r, 'Transportasi', 450000, DateTime(2026, m, 5)));
      }
      final l = livingCost(r, now)!;
      expect(l.before, 1500000);
      expect(l.now, 1650000);
      expect(l.change, closeTo(.1, 1e-9));
      expect(l.categories.first.name, 'Makanan');
      expect(l.categories.first.change, closeTo(.2, 1e-9));
      expect(l.categories.last.change, closeTo(-.1, 1e-9));
    });
  });

  test('lama waktu dalam tahun dan bulan', () {
    expect(spanText(5), '5 bulan');
    expect(spanText(24), '2 tahun');
    expect(spanText(99), '8 tahun 3 bulan');
  });
}
