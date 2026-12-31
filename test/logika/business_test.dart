import 'package:catatku/data/business_ops.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/business.dart';
import 'package:catatku/domain/calc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Repository r;
  late Book biz;
  late Product kopi;
  final dec = DateRange(DateTime(2026, 12, 1), DateTime(2026, 12, 31));

  setUp(() async {
    r = Repository(null);
    await seedDefaults(r);
    biz = await enableBusiness(r);
    kopi = Product(
      id: 'kopi',
      bookId: biz.id,
      name: 'Kopi susu',
      price: 18000,
      cost: 7000,
      stock: 10,
      minStock: 5,
    );
    await r.upsert(kopi);
  });

  test('nomor nota berurutan per bulan', () {
    final at = DateTime(2026, 12, 6);
    final inv = [
      Invoice(id: 'a', bookId: 'b', number: 'INV-202612-001', date: at),
      Invoice(id: 'b', bookId: 'b', number: 'INV-202612-009', date: at),
    ];
    expect(nextInvoiceNumber(inv, InvoiceKind.sale, at), 'INV-202612-010');
    expect(nextInvoiceNumber(inv, InvoiceKind.purchase, at), 'BELI-202612-001');
  });

  test('penjualan mengurangi stok, mencatat HPP, dan piutang', () async {
    final inv = Invoice(
      id: 'i1',
      bookId: biz.id,
      number: 'INV-1',
      date: DateTime(2026, 12, 3),
      lines: [
        InvoiceLine(productId: 'kopi', name: 'Kopi susu', qty: 4, price: 18000),
      ],
      shipping: 5000,
    );
    await saveInvoice(r, inv, payNow: 50000, accountId: r.accounts.first.id);
    expect(r.product('kopi')!.stock, 6);
    expect(inv.total, 77000);
    expect(inv.cogs, 28000);
    expect(inv.remaining, 27000);
    final pay = r.allTxns.singleWhere((t) => t.invoiceId == 'i1');
    expect(pay.amount, 50000);
    expect(pay.kind, TxKind.income);
    expect(r.category(pay.categoryId)!.name, 'Penjualan');
    await payInvoice(r, inv, 99999, null);
    expect(inv.settled, isTrue);
    expect(r.allTxns.where((t) => t.invoiceId == 'i1'), hasLength(2));
    // ubah: qty jadi 2 → stok kembali 8
    final edited = Invoice.fromJson(inv.toJson())..lines.first.qty = 2;
    await saveInvoice(r, edited, previous: inv);
    expect(r.product('kopi')!.stock, 8);
    await deleteInvoice(r, r.invoice('i1')!);
    expect(r.product('kopi')!.stock, 10);
    expect(r.allTxns.where((t) => t.invoiceId == 'i1' && !t.deleted), isEmpty);
  });

  test('pembelian menambah stok dengan HPP rata-rata', () async {
    final buy = Invoice(
      id: 'p1',
      bookId: biz.id,
      kind: InvoiceKind.purchase,
      number: 'BELI-1',
      date: DateTime(2026, 12, 2),
      lines: [
        InvoiceLine(productId: 'kopi', name: 'Kopi susu', qty: 10, price: 9000),
      ],
    );
    await saveInvoice(r, buy);
    expect(r.product('kopi')!.stock, 20);
    expect(r.product('kopi')!.cost, 8000);
    expect(buy.remaining, 90000); // belum dibayar → utang usaha
  });

  test('laba rugi, arus kas, neraca, modal & prive', () async {
    await recordEquity(
      r,
      biz,
      capital: true,
      amount: 1000000,
      at: DateTime(2026, 12, 1),
    );
    final sale = Invoice(
      id: 's',
      bookId: biz.id,
      number: 'INV-2',
      date: DateTime(2026, 12, 5),
      lines: [
        InvoiceLine(productId: 'kopi', name: 'Kopi susu', qty: 5, price: 18000),
      ],
    );
    await saveInvoice(r, sale, payNow: 60000, paidAt: DateTime(2026, 12, 5));
    await r.upsert(
      Txn(
        id: 'sewa',
        bookId: biz.id,
        kind: TxKind.expense,
        amount: 20000,
        categoryId: r.byPath(TxKind.expense, 'Rumah')!.id,
        accountId: r.accounts.first.id,
        occurredAt: DateTime(2026, 12, 6),
      ),
    );
    await recordEquity(
      r,
      biz,
      capital: false,
      amount: 15000,
      at: DateTime(2026, 12, 7),
    );
    final txns = r.allTxns.where((t) => t.bookId == biz.id).toList();
    final inv = r.invoicesOf(biz.id);
    final pl = profitLoss(inv, txns, dec);
    expect(pl.sales, 90000);
    expect(pl.cogs, 35000);
    expect(pl.grossProfit, 55000);
    expect(pl.expenses, 20000); // modal & prive tidak dihitung
    expect(pl.netProfit, 35000);
    final cf = cashFlow(txns, dec);
    expect(cf.salesIn, 60000);
    expect(cf.capitalIn, 1000000);
    expect(cf.drawings, 15000);
    expect(cf.net, 1000000 + 60000 - 20000 - 15000);
    final bs = balanceSheet(inv, r.productsOf(biz.id), txns);
    expect(bs.cash, 1025000);
    expect(bs.receivables, 30000);
    expect(bs.inventory, 5 * 7000);
    expect(bs.capital, 985000);
    // laba bersih 35.000 + stok awal 10 × 7.000 yang belum tercatat sebagai modal
    expect(bs.retained, 105000);
    // modal/prive tidak masuk statistik pribadi
    expect(sumKind(txns, TxKind.income), 60000);
  });

  test('PPh final UMKM 0,5% dengan batas Rp500 juta orang pribadi', () {
    final omzet = List.filled(12, 60000000); // 720 jt setahun
    final t = umkmTax(omzet);
    expect(t[7].tax, 0); // Agustus: kumulatif 480 jt
    expect(t[8].taxable, 40000000); // September: lewat 500 jt
    expect(t[8].tax, 200000);
    expect(t[9].tax, 300000);
    expect(t.fold(0, (a, x) => a + x.tax), 1100000);
    final badan = umkmTax(omzet, individual: false);
    expect(badan.first.tax, 300000);
  });

  test('ongkir dan diskon nota pembelian masuk ke HPP', () async {
    final gula = Product(id: 'gula', bookId: biz.id, name: 'Gula', stock: 0);
    await r.upsert(gula);
    final beli = Invoice(
      id: 'b1',
      bookId: biz.id,
      kind: InvoiceKind.purchase,
      number: 'BELI-1',
      date: DateTime(2026, 12, 2),
      lines: [
        InvoiceLine(productId: 'gula', name: 'Gula', qty: 10, price: 10000),
      ],
      shipping: 20000,
    );
    await saveInvoice(r, beli, payNow: 120000, accountId: r.accounts.first.id);
    expect(r.product('gula')!.cost, 12000);
    final jual = Invoice(
      id: 'j1',
      bookId: biz.id,
      number: 'INV-9',
      date: DateTime(2026, 12, 4),
      lines: [
        InvoiceLine(productId: 'gula', name: 'Gula', qty: 10, price: 15000),
      ],
    );
    await saveInvoice(r, jual, payNow: 150000, accountId: r.accounts.first.id);
    final pl = profitLoss(
      r.invoicesOf(biz.id),
      r.allTxns.where((t) => t.bookId == biz.id).toList(),
      dec,
    );
    expect(pl.netProfit, 30000);

    // Diskon nota menurunkan HPP; menyimpan ulang tidak menggeser HPP.
    final teh = Product(id: 'teh', bookId: biz.id, name: 'Teh', stock: 0);
    await r.upsert(teh);
    final b2 = Invoice(
      id: 'b2',
      bookId: biz.id,
      kind: InvoiceKind.purchase,
      number: 'BELI-2',
      date: DateTime(2026, 12, 5),
      lines: [InvoiceLine(productId: 'teh', name: 'Teh', qty: 4, price: 5000)],
      discount: 2000,
    );
    await saveInvoice(r, b2);
    expect(r.product('teh')!.cost, 4500);
    await saveInvoice(r, b2, previous: Invoice.fromJson(b2.toJson()));
    expect(r.product('teh')!.cost, 4500);
    expect(r.product('teh')!.stock, 4);
  });

  test('nomor nota yang dihapus tidak dipakai ulang', () async {
    final a = Invoice(
      id: 'n1',
      bookId: biz.id,
      number: nextInvoiceNumber(
        r.invoicesEverOf(biz.id),
        InvoiceKind.sale,
        DateTime(2026, 12, 6),
      ),
      date: DateTime(2026, 12, 6),
      lines: [
        InvoiceLine(productId: 'kopi', name: 'Kopi', qty: 1, price: 18000),
      ],
    );
    await saveInvoice(r, a);
    await deleteInvoice(r, a);
    expect(
      nextInvoiceNumber(
        r.invoicesEverOf(biz.id),
        InvoiceKind.sale,
        DateTime(2026, 12, 6),
      ),
      isNot(a.number),
    );
  });
}
