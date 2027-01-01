// Versi 1.99: alat rencana tahap 1.
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/loan.dart';
import 'package:catatku/domain/plan_tools.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Repository> _repo() async {
  final r = Repository(null);
  await seedDefaults(r);
  return r;
}

void main() {
  group('bertahan tanpa gaji', () {
    test('bulan dari tabungan dan kebutuhan', () {
      expect(runwayMonths(30000000, 5000000), 6);
      expect(runwayMonths(30000000, 5000000, other: 2000000), 10);
      expect(runwayMonths(30000000, 5000000, other: 5000000), isNull);
      expect(runwayMonths(-100, 5000000), 0);
    });

    test('kebutuhan setelah pindah kota', () {
      expect(needAfter(6000000, -30, 1000000), 5200000);
      expect(needAfter(6000000, 0, 0), 6000000);
      expect(needAfter(6000000, -150, 0), 0);
    });
  });

  group('tabel cicilan', () {
    for (final method in LoanMethod.values) {
      test('pokok lunas tepat dan bunga cocok ($method)', () {
        final a = amortize(120000000, 9, 60, method);
        expect(a.months, 60);
        expect(a.rows.last.left, 0);
        expect(a.rows.fold<int>(0, (s, r) => s + r.principal), 120000000);
        final l = loan(120000000, 9, 60, method)!;
        // Selisih pembulatan kecil saja.
        expect((a.paid - l.total).abs(), lessThan(120));
        for (final r in a.rows) {
          expect(r.pay, r.interest + r.principal);
        }
      });
    }

    test('anuitas: bunga menurun, pokok naik', () {
      final a = amortize(100000000, 12, 24, LoanMethod.annuity);
      expect(a.rows.first.interest, 1000000);
      expect(a.rows[10].interest, lessThan(a.rows.first.interest));
      expect(a.rows[10].principal, greaterThan(a.rows.first.principal));
    });

    test('bayar lebih tiap bulan: lebih cepat dan bunga lebih kecil', () {
      final base = amortize(300000000, 8, 180, LoanMethod.annuity);
      final fast = amortize(
        300000000,
        8,
        180,
        LoanMethod.annuity,
        extra: 1000000,
      );
      expect(fast.months, lessThan(base.months));
      expect(fast.interest, lessThan(base.interest));
      expect(fast.rows.last.left, 0);
      expect(fast.rows.fold<int>(0, (s, r) => s + r.principal), 300000000);
    });

    test('isian kosong', () {
      expect(amortize(0, 9, 12, LoanMethod.flat).rows, isEmpty);
    });
  });

  group('dana tagihan tahunan', () {
    test('tagihan 3 bulan atau lebih, disisihkan per bulan', () async {
      final r = await _repo();
      final now = DateTime(2027, 1, 10);
      final book = r.defaultBookId;
      await r.upsert(
        RecurringRule(
          id: newId(),
          bookId: book,
          amount: 1200000,
          frequency: Frequency.year,
          nextDate: DateTime(2027, 4, 1),
          memo: 'Pajak motor',
        ),
      );
      await r.upsert(
        RecurringRule(
          id: newId(),
          bookId: book,
          amount: 50000,
          nextDate: DateTime(2027, 2, 1),
          memo: 'Internet',
        ),
      );
      await r.upsert(
        RecurringRule(
          id: newId(),
          bookId: book,
          amount: 600000,
          nextDate: DateTime(2027, 3, 1),
          memo: 'Asuransi',
        )..every = 6,
      );
      final l = yearlyBills(r, now);
      expect([for (final b in l) b.name], ['Asuransi', 'Pajak motor']);
      expect(l[0].perMonth, 100000);
      expect(l[0].ready, 400000); // 4 dari 6 bulan sudah lewat
      expect(l[1].perMonth, 100000);
      expect(l[1].ready, 900000); // 9 dari 12 bulan
    });
  });

  group('cicilan 0%', () {
    test('sisa dan lunas', () async {
      final r = await _repo();
      final card = Account(id: newId(), name: 'Kartu BCA')..kind = 'credit';
      await r.upsert(card);
      final t = Txn(
        id: newId(),
        bookId: r.defaultBookId,
        kind: TxKind.expense,
        amount: 6000000,
        accountId: card.id,
        occurredAt: DateTime(2026, 10, 5),
      );
      await r.upsert(t);
      expect(installable(r, DateTime(2027, 1, 10)).map((x) => x.id), [t.id]);
      setTenor(t, 6);
      await r.upsert(t);
      final l = cardInstallments(r, DateTime(2027, 1, 10));
      expect(l, hasLength(1));
      expect(l.single.perMonth, 1000000);
      expect(l.single.paid, 3);
      expect(l.single.left, 3000000);
      expect(l.single.lastMonth, DateTime(2027, 4));
      expect(installmentsThisMonth(l), 1000000);
      expect(installable(r, DateTime(2027, 1, 10)), isEmpty);
      expect(cardInstallments(r, DateTime(2027, 6, 1)).single.done, isTrue);
      setTenor(t, 1);
      expect(tenorOf(t), 0);
    });
  });

  group('toko termurah', () {
    test('harga satuan terbaru per toko', () async {
      final r = await _repo();
      Future<void> buy(String store, DateTime at, List<BoughtItem> items) =>
          r.upsert(
            Txn(
              id: newId(),
              bookId: r.defaultBookId,
              kind: TxKind.expense,
              amount: items.fold(0, (a, i) => a + i.price),
              accountId: r.accounts.first.id,
              occurredAt: at,
              memo: store,
            )..items = items,
          );
      final now = DateTime(2027, 1, 20);
      await buy('Indomaret', DateTime(2027, 1, 5), [
        BoughtItem('Susu UHT', 39800, qty: 2),
        BoughtItem('Gula', 15000),
      ]);
      await buy('Alfamart', DateTime(2027, 1, 10), [
        BoughtItem('SUSU UHT', 18500),
        BoughtItem('Gula', 15000),
      ]);
      await buy('Superindo', DateTime(2027, 1, 12), [
        BoughtItem('Susu UHT', 60000), // beda ukuran, diabaikan
      ]);
      final l = cheapestStores(r, now);
      expect(l, hasLength(1));
      expect(l.single.best.store, 'Alfamart');
      expect(l.single.worst.store, 'Indomaret');
      expect(l.single.saving, 1400);
    });
  });

  group('tonggak kekayaan', () {
    test('yang sudah lewat, berikutnya, dan perkiraannya', () {
      final h = [
        (DateTime(2026, 8), 4000000),
        (DateTime(2026, 9), 8000000),
        (DateTime(2026, 10), 12000000),
        (DateTime(2026, 11), 16000000),
      ];
      final m = milestonesOf(h);
      expect([for (final x in m.reached) x.$1], [1000000, 5000000, 10000000]);
      expect(m.reached[0].$2, isNull); // sudah lewat sebelum riwayat
      expect(m.reached[1].$2, DateTime(2026, 9));
      expect(m.reached[2].$2, DateTime(2026, 10));
      expect(m.next, 25000000);
      expect(m.monthly, 4000000);
      expect(m.monthsToNext, 3);
      expect(m.progress, closeTo(6 / 15, 1e-9));
    });

    test('tanpa riwayat atau kekayaan turun', () {
      expect(milestonesOf([]).next, 1000000);
      final down = milestonesOf([
        (DateTime(2026, 10), 3000000),
        (DateTime(2026, 11), 2000000),
      ]);
      expect(down.monthsToNext, isNull);
    });
  });
}
