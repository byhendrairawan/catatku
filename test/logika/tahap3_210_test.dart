// Versi 2.1: prediksi anggaran, pengingat otomatis, perjalanan, proteksi,
// dan kunci buku.
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/budget_forecast.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/plan_tools.dart';
import 'package:catatku/domain/policies.dart';
import 'package:catatku/domain/reminders.dart';
import 'package:catatku/domain/trips.dart';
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
  String? book,
}) => Txn(
  id: newId(),
  bookId: book ?? r.defaultBookId,
  kind: TxKind.expense,
  amount: amount,
  categoryId: r.byPath(TxKind.expense, cat)!.id,
  accountId: r.accounts.first.id,
  occurredAt: at,
  memo: memo,
);

void main() {
  group('prediksi anggaran', () {
    final b = Budget(id: 'b', name: 'Makan', limit: 3000000);
    final month = DateRange(DateTime(2027, 1), DateTime(2027, 1, 31));

    test('kemungkinan habis sebelum akhir bulan', () {
      final f = forecastOne(b, 3000000, 1500000, month, DateTime(2027, 1, 10))!;
      expect(f.tight, isTrue);
      expect(f.runOut, DateTime(2027, 1, 20));
      expect(f.projected, 4650000);
    });

    test('cukup sampai akhir bulan', () {
      final f = forecastOne(b, 3000000, 500000, month, DateTime(2027, 1, 10))!;
      expect(f.tight, isFalse);
      expect(f.runOut, isNull);
    });

    test('musim boros mempercepat', () {
      final f = forecastOne(
        b,
        3000000,
        800000,
        month,
        DateTime(2027, 1, 10),
        season: 1.6,
      )!;
      expect(f.tight, isTrue);
    });

    test('terlalu awal atau sudah habis', () {
      expect(
        forecastOne(b, 3000000, 900000, month, DateTime(2027, 1, 2)),
        isNull,
      );
      final done = forecastOne(
        b,
        3000000,
        3100000,
        month,
        DateTime(2027, 1, 10),
      )!;
      expect(done.runOut, DateTime(2027, 1, 10));
    });

    test('faktor musim', () {
      expect(seasonFactor(0, [1, 2, 3]), 1);
      expect(seasonFactor(300, [100, 100, 100]), 2);
      expect(seasonFactor(120, [100, 100]), closeTo(1.2, 1e-9));
      expect(seasonFactor(80, [100, 100]), 1);
      expect(seasonFactor(200, [100]), 1);
    });
  });

  group('jam pengingat otomatis', () {
    test('sejam setelah kebiasaan mencatat terakhir', () {
      final now = DateTime(2027, 1, 31, 23);
      final saved = [
        for (var d = 1; d <= 10; d++) ...[
          DateTime(2027, 1, d, 8),
          DateTime(2027, 1, d, d == 3 ? 23 : 19, 30),
        ],
      ];
      expect(smartRemindHour(saved, now), 20);
    });

    test('belum cukup hari atau terlalu pagi', () {
      final now = DateTime(2027, 1, 31, 23);
      expect(
        smartRemindHour([
          for (var d = 1; d <= 5; d++) DateTime(2027, 1, d, 9),
        ], now),
        isNull,
      );
      expect(
        smartRemindHour([
          for (var d = 1; d <= 9; d++) DateTime(2027, 1, d, 7),
        ], now),
        12,
      );
    });
  });

  group('perjalanan', () {
    test('semua belanja di tanggalnya, atau yang bertanda saja', () async {
      final r = await _repo();
      final trip = Trip(
        id: 't',
        name: 'Bali',
        start: DateTime(2027, 1, 10),
        end: DateTime(2027, 1, 12),
        budget: 1000000,
      );
      await r.upsert(_t(r, 'Makanan', 200000, DateTime(2027, 1, 10)));
      await r.upsert(_t(r, 'Transportasi', 300000, DateTime(2027, 1, 11)));
      await r.upsert(_t(r, 'Makanan', 99000, DateTime(2027, 1, 13)));
      var s = tripSpend(r, trip, DateTime(2027, 1, 11, 9));
      expect(s.spent, 500000);
      expect(s.left, 500000);
      expect(s.daysGone, 1);
      expect(s.daysLeft, 2);
      expect(s.perDayLeft, 250000);
      expect(s.categories.first.name, 'Transportasi');
      await r.upsert(
        _t(
          r,
          'Hiburan',
          150000,
          DateTime(2027, 1, 12),
          memo: 'snorkeling #bali',
        ),
      );
      s = tripSpend(r, trip, DateTime(2027, 1, 13));
      expect(s.spent, 150000);
      expect(s.count, 1);
    });

    test('tersimpan di pengaturan', () async {
      final r = await _repo();
      saveTrips(r.settings, [
        Trip(
          id: 'a',
          name: 'Mudik',
          start: DateTime(2027, 3, 1),
          end: DateTime(2027, 3, 5),
        ),
      ]);
      final back = tripsOf(r.settings);
      expect(back.single.name, 'Mudik');
      expect(back.single.days, 5);
      saveTrips(r.settings, []);
      expect(r.settings.extra.containsKey('trips'), isFalse);
    });
  });

  group('proteksi', () {
    test('premi setahun, jatuh tempo, dan cek jiwa', () {
      final l = [
        Policy(
          id: '1',
          name: 'BPJS',
          kind: PolicyKind.health,
          premium: 150000,
          every: 1,
        ),
        Policy(
          id: '2',
          name: 'Jiwa',
          kind: PolicyKind.life,
          premium: 3000000,
          every: 12,
          next: DateTime(2026, 3, 1),
          cover: 500000000,
        ),
      ];
      final p = protectionOf(l, 10000000);
      expect(p.premiumYear, 1800000 + 3000000);
      expect(p.hasHealth, isTrue);
      expect(p.lifeNeed, 1200000000);
      expect(p.lifeGap, 700000000);
      expect(p.premiumShare, closeTo(4800000 / 120000000, 1e-9));
      expect(l[1].dueFrom(DateTime(2027, 1, 15)), DateTime(2027, 3, 1));
      expect(Policy.fromJson(l[1].toJson())!.cover, 500000000);
    });

    test('premi tahunan masuk dana tagihan tahunan', () async {
      final r = await _repo();
      savePolicies(r.settings, [
        Policy(
          id: 'x',
          name: 'Mobil',
          kind: PolicyKind.vehicle,
          premium: 2400000,
          every: 12,
          next: DateTime(2027, 7, 1),
        ),
      ]);
      final bills = yearlyBills(r, DateTime(2027, 1, 10));
      expect(bills.single.name, 'Premi Mobil');
      expect(bills.single.perMonth, 200000);
    });
  });

  group('kunci buku', () {
    test('catatan buku berkunci tersembunyi sampai dibuka', () async {
      final r = await _repo();
      final secret = Book(id: 'rahasia', name: 'Rahasia')..locked = true;
      await r.upsert(secret);
      await r.upsert(_t(r, 'Makanan', 1000, DateTime(2027, 1, 5)));
      await r.upsert(
        _t(r, 'Makanan', 2000, DateTime(2027, 1, 5), book: 'rahasia'),
      );
      expect(r.allTxns, hasLength(2));
      expect(r.txns, hasLength(1));
      expect(r.defaultBookId, isNot('rahasia'));
      r.settings.selectedBookId = 'rahasia';
      expect(r.txns, hasLength(1)); // belum dibuka: seperti Semua buku
      r.unlockBook('rahasia');
      expect(r.txns.single.amount, 2000);
      r.settings.selectedBookId = null;
      expect(r.txns, hasLength(2));
      r.lockBooks();
      expect(r.txns, hasLength(1));
    });
  });
}
