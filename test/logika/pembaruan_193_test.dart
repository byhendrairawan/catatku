import 'package:catatku/data/models.dart';
import 'package:catatku/domain/csv_text.dart';
import 'package:catatku/domain/loan.dart';
import 'package:catatku/platform/sync_core.dart' show decodeRows;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sen dibulatkan sama di impor CSV', () {
    expect(parseLooseAmount('1.250,50'), 1251);
    expect(parseLooseAmount('1.250,49'), 1250);
    expect(parseLooseAmount('1,250.50'), 1251);
    expect(parseLooseAmount('25.000'), 25000);
    expect(parseLooseAmount('-25.000,00'), -25000);
    expect(wholeRupiah('99,5'), 100);
  });

  test('rencana lunas menghitung bunga kartu kredit', () {
    const card = PayoffDebt('Kartu', 1000000, 0, rate: cardRatePerMonth);
    // Tanpa bunga 4 bulan dengan 250rb; dengan bunga 1,75% butuh 5 bulan.
    expect(snowball(const [PayoffDebt('Kartu', 1000000, 0)], 250000).months, 4);
    expect(snowball(const [card], 250000).months, 5);
    // Tambahan yang tidak menutup bunga tidak akan pernah lunas.
    expect(snowball(const [card], 15000).months, isNull);
    expect(
      plainMonths(const [PayoffDebt('Pinjol', 1000000, 100000, rate: 2)]),
      12,
    );
    expect(
      plainMonths(const [PayoffDebt('Pinjol', 1000000, 10000, rate: 2)]),
      isNull,
    );
  });

  test('nota lunas yang diperkecil menunjukkan lebih bayar', () {
    final inv = Invoice(
      id: 'n1',
      bookId: 'toko',
      kind: InvoiceKind.sale,
      number: 'INV-1',
      date: DateTime(2026, 12, 31),
      lines: [InvoiceLine(name: 'Kopi', qty: 2, price: 20000)],
      paid: 40000,
    );
    expect(inv.overpaid, 0);
    inv.lines.first.qty = 1;
    expect(inv.overpaid, 20000);
    expect(inv.settled, isTrue);
  });

  test('bagian transaksi ikut berubah saat jumlah atau rincian berubah', () {
    final t = Txn(
      id: 't',
      bookId: 'b',
      kind: TxKind.expense,
      amount: 10000,
      categoryId: 'makan',
      accountId: 'a',
      occurredAt: DateTime(2026, 12, 31),
    );
    expect(t.parts, [('makan', 10000)]);
    expect(identical(t.parts, t.parts), isTrue);
    t.amount = 12000;
    expect(t.parts, [('makan', 12000)]);
    t.splits = [TxSplit('makan', 7000), TxSplit('kopi', 5000)];
    expect(t.parts, [('makan', 7000), ('kopi', 5000)]);
    t.splits = [];
    expect(t.parts, [('makan', 12000)]);
  });

  test('baris sinkron rusak atau tertukar dilewati, sisanya dipakai', () {
    final d = decodeRows([
      ('categories', 'c1', '{"id":"c1","name":"Makan","kind":"expense"}'),
      ('categories', 'c2', '{"id":"lain","name":"X","kind":"expense"}'),
      ('categories', 'c3', 'bukan json'),
    ]);
    expect([for (final (_, j) in d.ok) j['id']], ['c1']);
    expect(d.bad, 2);
    expect(d.why, contains('c2'));
  });
}
