import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/auto_budget.dart';
import 'package:catatku/domain/month.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('a.db'),
  );
  r.settings.onboarded = true;
  await r.removeSamples();
  return r;
}

Txn _spend(Repository r, String book, int v, DateTime at, String cat) => Txn(
  id: newId(),
  bookId: book,
  kind: TxKind.expense,
  amount: v,
  categoryId: r
      .categoriesOf(TxKind.expense)
      .firstWhere((c) => c.name == cat)
      .id,
  accountId: r.accounts.first.id,
  occurredAt: at,
);

void main() {
  test('saran anggaran tidak ikut belanja buku usaha', () async {
    final r = await _repo();
    final shop = Book(id: 'toko', name: 'Toko')..business = true;
    await r.upsert(shop);
    final now = DateTime(2026, 12, 20);
    await r.upsertAll([
      for (final m in [9, 10, 11]) ...[
        _spend(
          r,
          r.defaultBookId,
          300000,
          DateTime(2026, m, 10),
          'Transportasi',
        ),
        _spend(r, 'toko', 700000, DateTime(2026, m, 12), 'Transportasi'),
      ],
    ]);
    final idea = budgetIdeas(
      r,
      now,
    ).firstWhere((x) => x.category.name == 'Transportasi');
    // Bulan pertama yang baru setengah tercatat dilewati.
    expect(idea.months, everyElement(300000));
  });

  test('aman per hari memakai sisa bulan lalu anggaran bergulir', () async {
    final r = await _repo();
    // Anggaran lama, sebelum tanggal mulai bergulir dicatat.
    final b = Budget(id: 'semua', name: 'Bulanan', limit: 3000000)
      ..rollover = true;
    b.extra.remove('rollover_from');
    await r.upsertAll([
      b,
      _spend(r, r.defaultBookId, 2500000, DateTime(2026, 11, 10), 'Makanan'),
      _spend(r, r.defaultBookId, 100000, DateTime(2026, 12, 2), 'Makanan'),
    ]);
    final now = DateTime(2026, 12, 20, 9);
    expect(r.usageOf(b, now).cap(b.limit), 3500000);
    final on = currentMonthInsight(r, now);
    b.rollover = false;
    await r.upsert(b);
    final off = currentMonthInsight(r, now);
    expect(on.daysLeft, off.daysLeft);
    expect(
      (on.safePerDay - off.safePerDay - 500000 / on.daysLeft).abs(),
      lessThan(2),
    );
  });

  test('anggaran bergulir yang baru dibuat tidak membawa sisa', () async {
    final r = await _repo();
    final b = Budget(id: 'baru', name: 'Bulanan', limit: 3000000)
      ..rollover = true;
    expect(b.rolloverFrom, isNotNull);
    b.extra['rollover_from'] = '2026-12-05';
    await r.upsertAll([
      b,
      _spend(r, r.defaultBookId, 2500000, DateTime(2026, 11, 10), 'Makanan'),
      _spend(r, r.defaultBookId, 100000, DateTime(2026, 12, 2), 'Makanan'),
    ]);
    // Dibuat 5 Desember: sisa November tidak dibawa.
    expect(r.usageOf(b, DateTime(2026, 12, 20, 9)).cap(b.limit), 3000000);
    // Januari membawa sisa Desember.
    expect(r.usageOf(b, DateTime(2027, 1, 10, 9)).cap(b.limit), 5900000);
    b.rollover = false;
    expect(b.rolloverFrom, isNull);
  });

  test(
    'satu buku pribadi dengan anggaran semua buku ikut belanja buku lain',
    () async {
      final r = await _repo();
      final kel = Book(id: 'kel', name: 'Keluarga');
      await r.upsertAll([
        kel,
        Budget(id: 'semua', name: 'Bulanan', limit: 5000000),
        _spend(r, r.defaultBookId, 1000000, DateTime(2026, 12, 3), 'Makanan'),
        _spend(r, 'kel', 3000000, DateTime(2026, 12, 4), 'Makanan'),
      ]);
      final now = DateTime(2026, 12, 20, 9);
      r.settings.selectedBookId = r.defaultBookId;
      final one = currentMonthInsight(r, now);
      r.settings.selectedBookId = null;
      final all = currentMonthInsight(r, now);
      // Sisa batasnya sama: 5 juta dikurangi belanja kedua buku.
      expect((one.safePerDay - all.safePerDay).abs(), lessThan(2));
    },
  );
}
