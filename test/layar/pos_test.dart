import 'package:catatku/data/business_ops.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/pos.dart';
import 'package:catatku/main.dart';
import 'package:catatku/platform/invoice_pdf.dart';
import 'package:catatku/ui/screens/pos_screen.dart';
import 'package:catatku/ui/shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../fixtures/surfaces.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Repository r;
  late Book shop;
  late Product kopi, telur;
  late Account tunai, bank;

  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  setUp(() async {
    r = Repository(null);
    await seedDefaults(r);
    r.settings.extra['onboarded'] = true;
    r.settings.haptics = false;
    shop = await enableBusiness(r);
    kopi = Product(
      id: 'kopi',
      bookId: shop.id,
      name: 'Kopi susu',
      sku: '899100',
      price: 18000,
      cost: 7000,
      stock: 10,
    )..group = 'Minuman';
    telur = Product(
      id: 'telur',
      bookId: shop.id,
      name: 'Telur ayam',
      unit: 'kg',
      price: 28000,
      cost: 25000,
      stock: 5,
    )..group = 'Sembako';
    tunai = Account(id: 'tunai', name: 'Laci kasir')..kind = 'cash';
    bank = Account(id: 'bank', name: 'QRIS')..kind = 'bank';
    await r.upsertAll([kopi, telur, tunai, bank]);
  });

  group('keranjang', () {
    test('barang sama digabung, harga khusus jadi baris sendiri', () {
      final c = Cart()
        ..add(kopi)
        ..add(kopi);
      expect(c.lines.single.qty, 2);
      c.lines.single.price = 15000;
      c.add(kopi);
      expect(c.lines, hasLength(2));
      expect(c.qtyOf('kopi'), 3);
      expect(c.total, 48000);
    });

    test('diskon tidak melebihi subtotal', () {
      final c = Cart()..add(kopi);
      c
        ..percent = true
        ..discount = 10;
      expect(c.total, 16200);
      c.discount = 250;
      expect(c.total, 0);
      c
        ..percent = false
        ..discount = 99999;
      expect(c.total, 0);
    });

    test('jumlah pecahan, hapus baris, dan simpan ulang', () {
      final c = Cart()
        ..add(telur)
        ..addFree(' ', 5000);
      c.setQty(c.lines.first, 1.5);
      expect(c.total, 47000);
      expect(c.itemCount, 2);
      expect(c.lines.last.name, 'Barang lain');
      final again = Cart.fromJson(c.toJson());
      expect(again.total, 47000);
      c.setQty(c.lines.first, 0);
      expect(c.lines, hasLength(1));
    });

    test('usulan uang tunai', () {
      expect(
        cashSuggestions(37500),
        [
          37500,
          38000,
          40000,
          50000,
          60000,
        ].where((v) => v != 60000).followedBy([100000]),
      );
      expect(cashSuggestions(50000), [50000, 60000, 100000]);
      expect(cashSuggestions(0), isEmpty);
    });

    test('cari dan pindai kode', () {
      final all = [kopi, telur];
      expect(productByCode(all, ' 899100 ')!.id, 'kopi');
      expect(productByCode(all, '8991'), isNull);
      expect(productByCode(all, ''), isNull); // telur tanpa kode
      expect(filterProducts(all, query: 'ayam tel').single.id, 'telur');
      expect(filterProducts(all, group: 'Minuman').single.id, 'kopi');
      expect(productGroups(all), ['Minuman', 'Sembako']);
    });
  });

  test('bayar tunai: nota lunas, stok berkurang, kembalian tercatat', () async {
    final c = Cart()
      ..add(kopi)
      ..add(kopi)
      ..discount = 1000;
    final inv = await checkoutCart(
      r,
      shop,
      c,
      accountId: tunai.id,
      cash: 50000,
    );
    expect(inv.total, 35000);
    expect(inv.settled, isTrue);
    expect(inv.change, 15000);
    expect(inv.cogs, 14000);
    expect(r.product('kopi')!.stock, 8);
    expect(r.balanceOf(tunai), 35000); // bukan 50.000
    final again = Invoice.fromJson(inv.toJson());
    expect(again.change, 15000);
  });

  test('bayar nanti menjadi piutang tanpa transaksi', () async {
    final inv = await checkoutCart(
      r,
      shop,
      Cart()..add(kopi),
      accountId: tunai.id,
      cash: 50000,
      payLater: true,
    );
    expect(inv.remaining, 18000);
    expect(inv.cashGiven, 0);
    expect(r.allTxns.where((t) => t.invoiceId == inv.id), isEmpty);
  });

  test('rekap harian dan uang di laci', () async {
    final day = DateTime(2026, 12, 20, 10);
    final sale = Cart()
      ..add(kopi)
      ..add(telur);
    await checkoutCart(r, shop, sale, accountId: tunai.id, at: day);
    await checkoutCart(r, shop, Cart()..add(kopi), accountId: bank.id, at: day);
    await checkoutCart(
      r,
      shop,
      Cart()..add(kopi),
      payLater: true,
      at: day.add(const Duration(hours: 13, minutes: 59)),
    );
    await checkoutCart(
      r,
      shop,
      Cart()..add(kopi),
      accountId: tunai.id,
      at: DateTime(2026, 12, 21),
    );
    await r.upsertAll([
      Txn(
        id: 'es',
        bookId: shop.id,
        kind: TxKind.expense,
        amount: 6000,
        accountId: tunai.id,
        occurredAt: day,
      ),
      Txn(
        id: 'setor',
        bookId: shop.id,
        kind: TxKind.transfer,
        amount: 20000,
        accountId: tunai.id,
        toAccountId: bank.id,
        occurredAt: day,
      ),
    ]);
    final x = posRecap(
      r.invoicesOf(shop.id),
      r.allTxns.where((t) => t.bookId == shop.id).toList(),
      day,
      isCash: (a) => r.account(a)?.kind == 'cash',
    );
    expect(x.count, 3);
    expect(x.sales, 82000);
    expect(x.profit, 82000 - 3 * 7000 - 25000);
    expect(x.unpaid, 18000);
    expect(x.received, [(tunai.id, 46000), (bank.id, 18000)]);
    expect(x.cashFlow, 46000 - 6000 - 20000);
    expect(x.items.first, ('Kopi susu', 3, 54000));
  });

  test('pesanan ditahan tersimpan di pengaturan', () {
    r.settings.heldOrders = [
      HeldOrder(shop.id, 'Meja 4', DateTime(2026, 12, 20), Cart()..add(kopi)),
    ];
    final s = Settings.fromJson(r.settings.toJson());
    expect(s.heldOrders.single.name, 'Meja 4');
    expect(s.heldOrders.single.cart.total, 18000);
    s.heldOrders = [];
    expect(s.extra.containsKey('pos_held'), isFalse);
  });

  test('struk 58 dan 80 mm jadi PDF', () async {
    final inv = await checkoutCart(
      r,
      shop,
      Cart()..add(kopi),
      accountId: tunai.id,
      cash: 20000,
    );
    for (final w in [58, 80]) {
      shop.receiptWidth = w;
      final b = await buildReceiptPdf(r, inv);
      expect(String.fromCharCodes(b.take(4)), '%PDF');
    }
  });

  for (final width in [390.0, 1280.0]) {
    testWidgets('jual lewat layar kasir, lebar $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      Future<void> settle() async {
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 400));
        }
      }

      await tester.pumpWidget(CatatkuApp(repo: r));
      await settle();
      openPos(tester.element(find.byType(Shell)), shop).ignore();
      await settle();

      // Ketuk barang lalu pindai kode yang sama.
      await tester.tap(find.byKey(const ValueKey('kopi')));
      await tester.enterText(find.byType(TextField).first, '899100');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle();

      await tester.tap(find.text('Bayar'));
      await settle();
      await tester.tap(find.text('Laci kasir'));
      await settle();
      await tester.tap(find.text('Rp 50.000'));
      await settle();
      expect(find.text('Rp 14.000'), findsOneWidget);
      await tester.ensureVisible(find.text('Selesaikan'));
      await tester.tap(find.text('Selesaikan'));
      await settle();
      expect(find.text('Pembayaran diterima'), findsOneWidget);
      await tester.tap(find.text('Transaksi baru'));
      await settle();
      expect(find.text('Bayar'), findsNothing);
      expect(r.product('kopi')!.stock, 8);
      expect(r.invoicesOf(shop.id).single.change, 14000);
      expect(r.settings.posAccount, tunai.id);
      await tester.pump(const Duration(seconds: 6));
    });
  }

  testWidgets('menutup lembar setelah bayar tetap mengosongkan keranjang', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    await tester.pumpWidget(CatatkuApp(repo: r));
    await settle();
    openPos(tester.element(find.byType(Shell)), shop).ignore();
    await settle();
    await tester.tap(find.byKey(const ValueKey('kopi')));
    await settle();
    await tester.tap(find.text('Bayar'));
    await settle();
    await tester.ensureVisible(find.text('Selesaikan'));
    await tester.tap(find.text('Selesaikan'));
    await settle();
    await tester.tap(find.byTooltip('Tutup'));
    await settle();
    expect(find.text('Bayar'), findsNothing);
    expect(r.invoicesOf(shop.id), hasLength(1));
    await tester.pump(const Duration(seconds: 6));
  });
}
