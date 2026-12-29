import 'package:catatku/data/invest_ops.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/data/txn_links.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/net_worth.dart';
import 'package:catatku/domain/forecast.dart';
import 'package:catatku/domain/invest.dart';
import 'package:catatku/domain/reminders.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/screens/invest_screen.dart';
import 'package:catatku/ui/sheets/invest_parts.dart';
import 'package:catatku/ui/sheets/invest_trade_sheet.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/fx.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../fixtures/surfaces.dart';

InvestTrade tr(
  String id,
  TradeKind k,
  DateTime at,
  double qty,
  int amount, [
  int fee = 0,
]) => InvestTrade(id: id, kind: k, at: at, qty: qty, amount: amount, fee: fee);

void main() {
  final d1 = DateTime(2026, 1, 10),
      d2 = DateTime(2026, 3, 5),
      d3 = DateTime(2026, 6, 1);
  const buy = TradeKind.buy, sell = TradeKind.sell, inc = TradeKind.income;

  group('hitungan', () {
    test('modal rata-rata, untung terjual, dan hasil', () {
      final i = Investment(
        id: 'i',
        name: 'Emas',
        trades: [
          tr('c', sell, d3, 5, 7000000, 100000),
          tr('a', buy, d1, 10, 10000000, 200000),
          tr('b', buy, d2, 10, 12000000),
          tr('d', inc, d3, 0, 50000, 5000),
        ],
      );
      setPrice(i, d3, 1500000);
      final s = investStat(i, d3);
      // Modal 22,2 juta untuk 20 gram: 1,11 juta per gram.
      expect(s.qty, 15);
      expect(s.cost, 16650000);
      expect(s.value, 22500000);
      expect(s.gain, 5850000);
      expect(s.realized, 6900000 - 5550000);
      expect(s.income, 45000);
      expect(s.total, 5850000 + 1350000 + 45000);
      // Sebelum pembelian kedua: harga dan modal saat itu.
      final early = investStat(i, DateTime(2026, 2));
      expect(early.cost, 10200000);
      expect(early.value, 10000000);
      expect(investStat(i, DateTime(2025)).held, false);
    });

    test('terjual habis tidak menyisakan modal atau pembulatan', () {
      final i = Investment(
        id: 'i',
        name: 'Koin',
        trades: [
          tr('a', buy, d1, 0.1, 100),
          tr('b', buy, d1, 0.2, 200),
          tr('c', sell, d2, 0.3, 450),
        ],
      );
      final s = investStat(i, d3);
      expect(s.held, false);
      expect((s.cost, s.value, s.realized), (0, 0, 150));
      expect(tradesValid(i.trades), true);
    });

    test('harga: yang terakhir berlaku, isian sendiri menang di hari sama', () {
      final i = Investment(
        id: 'i',
        name: 'X',
        trades: [tr('a', buy, d1, 2, 2000), tr('b', buy, d3, 1, 3000)],
      );
      expect(priceAt(i, DateTime(2025)), null);
      expect(priceAt(i, d1), 1000);
      setPrice(i, d2, 1500);
      setPrice(i, d2, 1600);
      expect(i.prices.length, 1);
      expect(priceAt(i, d2), 1600);
      expect(priceAt(i, d3), 3000);
      setPrice(i, d3, 2500);
      expect(priceAt(i, d3), 2500);
      expect(pricedOn(i), d3);
    });

    test('batas jual memperhitungkan penjualan sesudahnya', () {
      final i = Investment(
        id: 'i',
        name: 'X',
        trades: [tr('a', buy, d1, 10, 1000), tr('b', sell, d3, 8, 1000)],
      );
      expect(sellableAt(i, d2), 2);
      expect(sellableAt(i, d3, except: 'b'), 10);
      expect(sellableAt(i, DateTime(2025)), 0);
      expect(tradesValid([...i.trades, tr('c', sell, d2, 3, 1)]), false);
    });

    test('susunan aset dan riwayat nilai', () {
      final a = Investment(
        id: 'a',
        name: 'A',
        trades: [tr('1', buy, d1, 1, 300)],
      );
      final b = Investment(
        id: 'b',
        name: 'B',
        kind: 'stock',
        trades: [tr('2', buy, d2, 1, 700)],
      );
      expect(
        [
          for (final (k, v) in allocation([a, b], d3)) (k.key, v),
        ],
        [('stock', 700), ('gold', 300)],
      );
      final h = portfolioHistory([a, b], DateTime(2026, 4, 2), months: 5);
      expect([for (final x in h) x.$2], [0, 300, 300, 1000, 1000]);
      final n = netWorthHistory(
        [Account(id: 'k', name: 'K', initialBalance: 50)],
        const [],
        DateTime(2026, 4, 2),
        months: 5,
        investments: [a, b],
      );
      expect([for (final x in n) x.$2], [50, 350, 350, 1050, 1050]);
    });

    test('tulis dan baca angka', () {
      expect(fmtUnits(1234567.5), '1.234.567,5');
      expect(fmtUnits(0.00012345), '0,00012345');
      expect(fmtUnits(2), '2');
      expect(parseUnits('1.234.567,5'), 1234567.5);
      expect(parseUnits('0.5'), 0.5);
      expect(parseUnits('0.500'), 0.5);
      expect(parseUnits('1.500'), 1500);
      expect(parseUnits('1523.4571'), 1523.4571);
      expect(parseUnits('Rp 2.500'), 2500);
      expect(parseUnits(''), null);
      expect(parseUnits('1,2,3'), null);
      expect(qtyLabel(investKindOf('stock'), 500), '5 lot');
      expect(qtyLabel(investKindOf('stock'), 550), '550 lembar');
      expect(qtyLabel(investKindOf('deposit'), 550), '');
      expect(investKindOf('entah').key, 'other');
    });

    test('kolom desimal merapikan ketikan', () {
      String type(String old, String now) => DecimalFormatter()
          .formatEditUpdate(
            TextEditingValue(text: old),
            TextEditingValue(text: now),
          )
          .text;
      expect(type('123', '1234'), '1.234');
      expect(type('1', '1.'), '1,');
      expect(type('1,', '1,5'), '1,5');
      expect(type('', '1523.4571'), '1.523,4571');
      expect(type('1.234', '1.23'), '123');
      expect(type('5', ''), '');
      expect(type('0', '05'), '5');
    });
  });

  group('uang di dompet', () {
    late Repository r;
    late Investment i;
    late Account acc;
    setUp(() async {
      r = Repository(null);
      await seedDefaults(r);
      acc = r.accounts.first..initialBalance = 10000000;
      i = Investment(id: 'i', name: 'Emas Antam');
      await r.upsertAll([acc, i]);
    });

    test('beli dan jual memindahkan saldo tanpa masuk statistik', () async {
      await saveTrade(
        r,
        i,
        tr('a', buy, d1, 2, 3000000, 10000),
        accountId: acc.id,
      );
      expect(r.balanceOf(acc), 6990000);
      expect(sumKind(r.allTxns, TxKind.expense), 0);
      final t = tradeTxn(r, 'a')!;
      expect(t.memo, 'Beli Emas Antam 2 gram');
      expect(cashDelta(t), -3010000);
      expect(transferRoute(r, t), '${acc.name} → Emas Antam');
      expect(transferName(t), 'Investasi');

      await saveTrade(r, i, tr('b', sell, d2, 1, 1800000), accountId: acc.id);
      expect(r.balanceOf(acc), 8790000);
      expect(sumKind(r.allTxns, TxKind.income), 0);
      expect(tradeAccountId(r, 'b'), acc.id);
      expect(transferRoute(r, tradeTxn(r, 'b')!), 'Emas Antam → ${acc.name}');

      await saveTrade(r, i, tr('c', inc, d2, 0, 100000), accountId: acc.id);
      expect(sumKind(r.allTxns, TxKind.income), 100000);
      expect(r.category(tradeTxn(r, 'c')!.categoryId)?.name, 'Investasi');
    });

    test(
      'ubah jumlah, dompet, dan jenis; catatan buatan sendiri tetap',
      () async {
        await saveTrade(r, i, tr('a', buy, d1, 1, 1000000), accountId: acc.id);
        await saveTrade(r, i, tr('a', buy, d1, 2, 2000000), accountId: acc.id);
        expect(i.trades.length, 1);
        expect(tradeTxn(r, 'a')!.memo, 'Beli Emas Antam 2 gram');
        expect(r.balanceOf(acc), 8000000);

        await r.upsert(tradeTxn(r, 'a')!..memo = 'Kado #nikah');
        await saveTrade(r, i, tr('a', buy, d1, 3, 3000000), accountId: acc.id);
        expect(tradeTxn(r, 'a')!.memo, 'Kado #nikah');

        // Tidak lagi dibayar dari dompet.
        await saveTrade(r, i, tr('a', buy, d1, 3, 3000000));
        expect(tradeTxn(r, 'a'), null);
        expect(r.balanceOf(acc), 10000000);
        await saveTrade(r, i, tr('a', buy, d1, 3, 3000000), accountId: acc.id);
        expect(r.balanceOf(acc), 7000000);
      },
    );

    test(
      'hapus transaksi, batalkan, dan kembalikan dari Tempat sampah',
      () async {
        await saveTrade(r, i, tr('a', buy, d1, 1, 1000000), accountId: acc.id);
        final snap = await deleteTxnLinked(r, tradeTxn(r, 'a')!);
        expect(r.investment('i')!.trades, isEmpty);
        expect(r.balanceOf(acc), 10000000);
        await restoreTxns(r, snap);
        expect(r.investment('i')!.trades.single.qty, 1);
        expect(tradeTxn(r, 'a')!.extra.containsKey('invest_trade'), false);

        await deleteTrade(
          r,
          r.investment('i')!,
          r.investment('i')!.trades.first,
        );
        expect(tradeTxn(r, 'a'), null);
        final gone = trashedTxns(r).single;
        await restoreFromTrash(r, gone);
        expect(r.investment('i')!.trades.single.amount, 1000000);
        expect(r.balanceOf(acc), 9000000);
      },
    );

    test('hapus aset mengembalikan saldo dan bisa dibatalkan', () async {
      await saveTrade(r, i, tr('a', buy, d1, 1, 1000000), accountId: acc.id);
      final snap = await deleteInvestment(r, i);
      expect(r.investments, isEmpty);
      expect(r.balanceOf(acc), 10000000);
      expect(trashedTxns(r), isEmpty);
      await restoreTxns(r, snap);
      expect(r.investments.single.trades.length, 1);
      expect(r.balanceOf(acc), 9000000);
    });

    test('perkiraan saldo mulai dari sisa uang setelah membeli', () async {
      await saveTrade(r, i, tr('a', buy, d1, 1, 1000000), accountId: acc.id);
      final f = forecastBalance(
        accounts: [acc],
        txns: r.allTxns,
        rules: const [],
        debts: const [],
        now: DateTime(2026, 7),
        categoryName: (_) => '',
        withDaily: false,
      );
      expect(f.start, 9000000);
    });

    test('bolak-balik JSON', () {
      i
        ..trades = [tr('a', buy, d1, 1.23456789, 5, 1)..note = 'n']
        ..due = d3
        ..note = 'x';
      setPrice(i, d2, 1523.4571);
      final j = entityFromJson(tInvestments, i.toJson()) as Investment;
      expect(j.toJson(), i.toJson());
      expect(tableOf(j), tInvestments);
      expect(dataTables, contains(tInvestments));
    });

    test('pengingat jatuh tempo hanya untuk yang masih dimiliki', () async {
      final now = DateTime(2026, 7, 1, 8);
      final dep = Investment(
        id: 'd',
        name: 'Deposito',
        kind: 'deposit',
        due: DateTime(2026, 7, 3),
        trades: [tr('a', buy, d1, 100, 100)],
      );
      List<String> plan() => [
        for (final p in planReminders(
          settings: Settings()..remindBills = true,
          rules: const [],
          debts: const [],
          investments: [dep],
          money: (v) => '$v',
          now: now,
        ))
          p.title,
      ];
      expect(plan(), contains('Besok jatuh tempo: Deposito'));
      dep.trades.add(tr('b', sell, d2, 100, 100));
      expect(plan(), isNot(contains('Besok jatuh tempo: Deposito')));
    });
  });

  group('layar', () {
    // Animasi latar berjalan terus, jadi pumpAndSettle tidak pernah selesai.
    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 400));
      }
    }

    setUpAll(loadAppFonts);

    // Perayaan lencana menutupi layar yang diuji.
    setUp(() => holdCelebrations++);
    tearDown(() => holdCelebrations--);

    Future<Repository> app(WidgetTester t) async {
      await initializeDateFormatting('id_ID');
      t.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = Repository(null);
      await seedDefaults(r);
      r.settings.extra['onboarded'] = true;
      r.accounts.first.initialBalance = 50000000;
      await t.pumpWidget(CatatkuApp(repo: r));
      await settle(t);
      return r;
    }

    Finder field(String label) => find.widgetWithText(TextField, label);

    testWidgets('tambah saham, beli per lot, perbarui harga, jual', (t) async {
      final r = await app(t);
      final acc = r.accounts.first;
      openInvestments(t.element(find.byType(Shell))).ignore();
      await settle(t);
      await t.tap(find.text('Tambah aset'));
      await settle(t);
      await t.tap(find.text('Saham'));
      await t.enterText(field('Nama aset'), 'BBCA');
      await settle(t);
      await t.ensureVisible(find.text('Simpan'));
      await settle(t);
      await t.tap(find.text('Simpan'));
      await settle(t);

      // Langsung ke pembelian pertama: 5 lot x 100 lembar x 9.000.
      await t.enterText(field('Jumlah'), '5');
      await t.enterText(field('Harga per lembar'), '9000');
      await t.pump();
      expect(find.text('4.500.000'), findsOneWidget);
      await t.ensureVisible(find.text('Simpan'));
      await t.tap(find.text('Simpan'));
      await settle(t);
      final i = r.investments.single;
      expect(i.trades.single.qty, 500);
      expect(r.balanceOf(acc), 45500000);
      expect(find.text('5 lot'), findsOneWidget);

      await t.tap(find.byTooltip('Perbarui harga'));
      await settle(t);
      await t.enterText(field('Harga per lembar'), '9900');
      await t.tap(find.text('Simpan'));
      await settle(t);
      expect(investStat(r.investments.single, DateTime.now()).gain, 450000);

      await t.tap(find.text('BBCA'));
      await settle(t);
      await t.tap(find.text('Jual'));
      await settle(t);
      await t.enterText(field('Jumlah'), '6');
      await t.pump();
      await t.ensureVisible(find.text('Simpan'));
      await t.tap(find.text('Simpan'));
      await settle(t);
      expect(find.text('Paling banyak 5 lot yang bisa dijual'), findsOneWidget);
      await t.enterText(field('Jumlah'), '5');
      await t.pump();
      await t.ensureVisible(find.text('Simpan'));
      await t.tap(find.text('Simpan'));
      await settle(t);
      expect(r.balanceOf(acc), 50450000);
      expect(investStat(r.investments.single, DateTime.now()).realized, 450000);
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('deposito: nilai naik lalu dicairkan semua', (t) async {
      final r = await app(t);
      final today = DateTime.now();
      final i = Investment(id: 'd', name: 'Deposito', kind: 'deposit');
      await r.upsert(i);
      await saveTrade(
        r,
        i,
        tr('a', buy, DateTime(today.year - 1, 1, 5), 10000000, 10000000),
      );
      setPrice(i, today, 10333333 / 10000000);
      await r.upsert(i);
      openTrade(t.element(find.byType(Shell)), i, kind: sell).ignore();
      await settle(t);
      await t.tap(find.textContaining('Cairkan semua'));
      await t.pump();
      await t.ensureVisible(find.text('Simpan'));
      await t.tap(find.text('Simpan'));
      await settle(t);
      final s = investStat(r.investments.single, DateTime.now());
      expect(s.held, false);
      expect(s.realized, 333333);
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('ubah dari rincian transaksi membuka catatan investasi', (
      t,
    ) async {
      final r = await app(t);
      final i = Investment(id: 'e', name: 'Emas Antam');
      await r.upsert(i);
      await saveTrade(
        r,
        i,
        tr('a', buy, DateTime.now(), 1, 1500000),
        accountId: r.accounts.first.id,
      );
      await settle(t);
      await t.scrollUntilVisible(find.text('Beli Emas Antam 1 gram'), 300);
      await t.ensureVisible(find.text('Beli Emas Antam 1 gram'));
      await settle(t);
      await t.tap(find.text('Beli Emas Antam 1 gram'));
      await settle(t);
      expect(find.text('Detail transaksi'), findsOneWidget);
      await t.tap(find.text('Ubah'));
      await settle(t);
      expect(find.byType(TradeSheet), findsOneWidget);
      await t.pump(const Duration(seconds: 6));
    });
  });
}
