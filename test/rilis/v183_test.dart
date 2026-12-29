import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/invest_ops.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/assistant.dart';
import 'package:catatku/domain/invest.dart';
import 'package:catatku/domain/invest_income.dart';
import 'package:catatku/domain/invest_mix.dart';
import 'package:catatku/domain/invest_return.dart';
import 'package:catatku/domain/rates.dart';
import 'package:catatku/domain/reminders.dart';
import 'package:catatku/domain/statement.dart' show readXlsx;
import 'package:catatku/main.dart';
import 'package:catatku/platform/invest_xlsx.dart';
import 'package:catatku/platform/rates.dart';
import 'package:catatku/ui/screens/invest_screen.dart';
import 'package:catatku/ui/sheets/invest_plan_sheets.dart';
import 'package:catatku/ui/sheets/invest_editor.dart';
import 'package:catatku/ui/sheets/invest_trade_sheet.dart';
import 'package:catatku/ui/sheets/invest_prices_sheet.dart';
import 'package:catatku/ui/sheets/invest_detail.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/fx.dart';
import 'package:catatku/ui/widgets/money_card.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../fixtures/surfaces.dart';

const buy = TradeKind.buy, sell = TradeKind.sell, inc = TradeKind.income;
const bonus = TradeKind.bonus, split = TradeKind.split;

int _n = 0;
InvestTrade tr(
  TradeKind k,
  DateTime at, {
  double qty = 0,
  int amount = 0,
  int fee = 0,
  double ratio = 1,
  double? fx,
}) => InvestTrade(
  id: 't${_n++}',
  kind: k,
  at: at,
  qty: qty,
  amount: amount,
  fee: fee,
  ratio: ratio,
  fx: fx,
);

Investment asset(
  String kind,
  List<InvestTrade> trades, {
  String id = 'i',
  DateTime? due,
}) => Investment(id: id, name: id, kind: kind, trades: trades, due: due);

DateTime d(int y, int m, int day) => DateTime(y, m, day);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('saham bonus dan pecah saham', () {
    final i = asset('stock', [
      tr(buy, d(2026, 1, 5), qty: 100, amount: 1000000),
      tr(split, d(2026, 2, 2), ratio: 5),
      tr(sell, d(2026, 3, 2), qty: 100, amount: 300000),
      tr(bonus, d(2026, 4, 1), qty: 100),
    ]);
    test('jumlah berubah, modal dan nilai tidak melompat', () {
      expect(investStat(i, d(2026, 2, 1)).value, 1000000);
      final s = investStat(i, d(2026, 2, 3));
      expect((s.qty, s.cost, s.value), (500, 1000000, 1000000));
      expect(priceAt(i, d(2026, 2, 3)), 2000);
      final now = investStat(i, d(2026, 4, 2));
      // Seperlima terjual: modal 200 ribu, untung 100 ribu.
      expect((now.qty, now.cost, now.realized), (500, 800000, 100000));
      expect(now.value, 500 * 3000);
    });
    test('harga yang diisi di hari pecah saham sudah harga baru', () {
      final x = Investment.fromJson(i.toJson());
      setPrice(x, d(2026, 1, 20), 12000);
      expect(priceAt(x, d(2026, 2, 2)), 2400);
      setPrice(x, d(2026, 2, 2), 2100);
      expect(priceAt(x, d(2026, 2, 2)), 2100);
    });
    test('batas jual sebelum pecah memakai satuan lama', () {
      // 500 - 100 terjual = 400 lembar baru = 80 lembar lama.
      expect(sellableAt(i, d(2026, 1, 10)), 80);
      final more = tr(sell, d(2026, 1, 10), qty: 80, amount: 1);
      expect(tradesValid([...i.trades, more]), isTrue);
      more.qty = 81;
      expect(tradesValid([...i.trades, more]), isFalse);
    });
    test('tersimpan utuh dan tidak menyentuh dompet', () async {
      final r = Repository(null);
      await seedDefaults(r);
      final x = Investment(id: 'x', name: 'X', kind: 'stock');
      await r.upsert(x);
      final before = r.balanceOf(r.accounts.first);
      for (final t in i.trades) {
        await saveTrade(r, x, t);
      }
      expect(r.balanceOf(r.accounts.first), before);
      final back = Investment.fromJson(
        jsonDecode(jsonEncode(x.toJson())) as Json,
      );
      expect(investStat(back, d(2026, 4, 2)).qty, 500);
      expect(back.trades.map((t) => t.kind), i.trades.map((t) => t.kind));
    });
  });

  group('hasil', () {
    test('per tahun: kasus yang jawabannya diketahui', () {
      double? x(List<(DateTime, int)> f, int v) => yearlyReturn(
        [for (final (on, a) in f) (on: on, amount: a)],
        v,
        d(2026, 1, 1),
      );
      expect(x([(d(2025, 1, 1), 1000000)], 1100000), closeTo(.1, 1e-6));
      expect(x([(d(2024, 1, 2), 1000000)], 1210000), closeTo(.1, 1e-6));
      expect(x([(d(2025, 1, 1), 1000000)], 500000), closeTo(-.5, 1e-6));
      expect(x([(d(2025, 1, 1), 1000000)], 1000000), 0);
      expect(x([(d(2025, 12, 1), 1000000)], 1100000), isNull);
      expect(x([(d(2025, 1, 1), 1000000)], 0), isNull);
      expect(x(const [], 0), isNull);
    });
    test('per tahun: arus acak, uangnya tepat habis dengan bunga itu', () {
      final rnd = Random(7);
      for (var k = 0; k < 200; k++) {
        final rate = -.4 + rnd.nextDouble() * 1.2;
        final now = d(2026, 6, 1);
        final flows = <MoneyFlow>[];
        var end = 0.0;
        for (var n = 0; n < 6; n++) {
          final ago = 100 + rnd.nextInt(900);
          final amount = 1000000 + rnd.nextInt(9000000);
          flows.add((on: d(2026, 6, 1 - ago), amount: amount));
          end += amount * pow(1 + rate, ago / 365);
        }
        expect(yearlyReturn(flows, end.round(), now), closeTo(rate, 1e-4));
      }
    });
    test('periode: uang baru bukan untung', () {
      final i = asset('gold', [
        tr(buy, d(2026, 1, 1), qty: 10, amount: 10000000),
        tr(buy, d(2026, 3, 1), qty: 10, amount: 11000000),
        tr(inc, d(2026, 3, 10), amount: 100000),
      ]);
      setPrice(i, d(2026, 3, 31), 1200000);
      final g = periodGain([i], d(2026, 2, 28), d(2026, 3, 31));
      expect(g.start, 10000000);
      expect(g.end, 24000000);
      expect(g.added, 10900000);
      expect(g.gain, 24000000 - 10000000 - 10900000);
      final all = periodGain(
        [i],
        spanStart(Span.all, d(2026, 3, 31), firstTrade([i])!),
        d(2026, 3, 31),
      );
      expect(all.gain, investStat(i, d(2026, 3, 31)).total);
    });
    test('awal rentang', () {
      final now = d(2026, 3, 31), first = d(2020, 5, 5);
      expect(spanStart(Span.month, now, first), d(2026, 2, 28));
      expect(spanStart(Span.quarter, now, first), d(2025, 12, 31));
      expect(spanStart(Span.ytd, now, first), d(2025, 12, 31));
      expect(spanStart(Span.year, now, first), d(2025, 3, 31));
      expect(spanStart(Span.all, now, first), d(2020, 5, 4));
      expect(spanStart(Span.year, now, d(2026, 3, 1)), d(2026, 2, 28));
    });
    test('pembanding menumbuhkan uang yang sama', () {
      expect(
        benchmarkValue(
          [
            (on: d(2024, 1, 2), amount: 1000000),
            (on: d(2025, 1, 1), amount: -500000),
          ],
          10,
          d(2026, 1, 1),
        ),
        1210000 - 550000,
      );
    });
    test('rekap tahun cocok dengan ringkasan aset', () {
      final i = asset('stock', [
        tr(buy, d(2024, 3, 1), qty: 200, amount: 2000000, fee: 3000),
        tr(sell, d(2025, 3, 1), qty: 100, amount: 1500000, fee: 4000),
        tr(inc, d(2025, 5, 1), amount: 100000, fee: 10000),
        tr(sell, d(2026, 1, 5), qty: 50, amount: 400000),
      ]);
      final now = d(2026, 2, 1);
      final y = investYears([i], now), s = investStat(i, now);
      expect([for (final x in y) x.year], [2026, 2025, 2024]);
      expect(y.fold(0, (a, x) => a + x.realized), closeTo(s.realized, 1));
      expect(y.fold(0, (a, x) => a + x.income), s.income);
      expect(
        (y[1].soldGross, y[1].fees, y[1].withheld),
        (1500000, 4000, 10000),
      );
      expect(incomeLastYear([i], now), 90000);
    });
    test('untung aset asing dibagi antara harga dan kurs', () {
      final i = asset('foreign', [
        tr(buy, d(2025, 1, 1), qty: 10, amount: 15000000, fx: 15000),
      ])..currency = 'USD';
      // 100 dolar jadi 110 dolar, kurs 15.000 jadi 16.500.
      setPrice(i, d(2026, 1, 1), 110 * 16500, fx: 16500);
      final g = splitGain(i, d(2026, 1, 1))!;
      expect(g.price, 1500000);
      expect(g.currency, 18150000 - 16500000);
      expect(g.price + g.currency, investStat(i, d(2026, 1, 1)).gain);
      i.trades.add(tr(buy, d(2025, 2, 1), qty: 1, amount: 1));
      expect(splitGain(i, d(2026, 1, 1)), isNull);
    });
  });

  group('bunga dan jadwal', () {
    test('kupon bulanan: masa pertama sebagian, lalu tetap', () {
      final i =
          asset('bond', [
              tr(buy, d(2026, 1, 25), qty: 12000000, amount: 12000000),
            ], due: d(2028, 1, 10))
            ..rate = 6
            ..payEvery = 1;
      final c = coupons(i, d(2026, 1, 26), d(2026, 4, 30));
      expect(
        [for (final x in c) x.on],
        [d(2026, 2, 10), d(2026, 3, 10), d(2026, 4, 10)],
      );
      // 6% dari 12 juta = 60 ribu sebulan, pajak 10%.
      expect((c[1].gross, c[1].tax, c[1].net), (60000, 6000, 54000));
      expect(c[0].gross, (60000 * 16 / 31).round());
      expect(coupons(i, d(2028, 1, 1), d(2030, 1, 1)).length, 1);
    });
    test('kupon akhir bulan tidak bergeser', () {
      final i =
          asset('bond', [
              tr(buy, d(2025, 12, 1), qty: 1e6, amount: 1000000),
            ], due: d(2027, 1, 31))
            ..rate = 12
            ..payEvery = 1;
      expect(
        [for (final x in coupons(i, d(2026, 1, 1), d(2026, 4, 30))) x.on],
        [d(2026, 1, 31), d(2026, 2, 28), d(2026, 3, 31), d(2026, 4, 30)],
      );
    });
    test('deposito: bunga harian sampai jatuh tempo, lalu diperpanjang', () {
      final i = asset('deposit', [
        tr(buy, d(2026, 1, 10), qty: 1e8, amount: 100000000),
      ], due: d(2026, 4, 10))..rate = 5;
      final c = coupons(i, d(2026, 1, 10), d(2027, 1, 1)).single;
      expect(c.on, d(2026, 4, 10));
      expect(c.gross, (100000000 * .05 * 90 / 365).round());
      expect(c.tax, (c.gross * .2).round());
      expect(dueOf(i, d(2026, 5, 1)), d(2026, 4, 10));
      expect(accruedInterest(i, d(2026, 2, 24)), closeTo(c.net / 2, 1));
      i.rollMonths = 3;
      expect(dueOf(i, d(2026, 5, 1)), d(2026, 7, 10));
      expect(
        [for (final x in coupons(i, d(2026, 1, 10), d(2026, 12, 31))) x.on],
        [d(2026, 4, 10), d(2026, 7, 10), d(2026, 10, 10)],
      );
      i.taxPct = 0;
      expect(coupons(i, d(2026, 1, 10), d(2026, 5, 1)).single.tax, 0);
    });
    test('sudah dicairkan atau tanpa bunga: tidak ada jadwal', () {
      final i = asset('deposit', [
        tr(buy, d(2026, 1, 1), qty: 100, amount: 100000),
        tr(sell, d(2026, 2, 1), qty: 100, amount: 100000),
      ], due: d(2026, 6, 1))..rate = 5;
      expect(investEvents([i], d(2026, 2, 2), d(2027, 1, 1)), isEmpty);
    });
    test('nabung rutin: terlewat, sudah dibeli, dan rencana baru', () {
      final i = asset('gold', [])
        ..planAmount = 500000
        ..planDay = 31;
      expect(nextPlan(i, d(2026, 2, 10)), (on: d(2026, 2, 28), late: false));
      i
        ..planDay = 5
        ..planSince = d(2026, 1, 1);
      expect(nextPlan(i, d(2026, 2, 10))!.late, isTrue);
      i.planSince = d(2026, 2, 9);
      expect(nextPlan(i, d(2026, 2, 10)), (on: d(2026, 3, 5), late: false));
      i.planSince = d(2026, 1, 1);
      i.trades.add(tr(buy, d(2026, 2, 6), qty: 1, amount: 500000));
      expect(nextPlan(i, d(2026, 2, 10)), (on: d(2026, 3, 5), late: false));
      expect(
        [
          for (final e in investEvents([i], d(2026, 2, 10), d(2026, 5, 31)))
            e.on,
        ],
        [d(2026, 3, 5), d(2026, 4, 5), d(2026, 5, 5)],
      );
    });
    test('pengingat bunga dan nabung', () {
      final dep =
          asset(
              'bond',
              [tr(buy, d(2026, 1, 1), qty: 12e6, amount: 12000000)],
              id: 'SBN',
              due: d(2027, 2, 10),
            )
            ..rate = 6
            ..payEvery = 1
            ..planAmount = 100000
            ..planDay = 20;
      final p = planReminders(
        settings: Settings(),
        rules: const [],
        debts: const [],
        investments: [dep],
        money: (v) => '$v',
        now: DateTime(2026, 2, 5, 8),
      );
      final by = {for (final x in p) x.title: x};
      expect(by['Bunga SBN hari ini']!.body, contains('54000'));
      expect(by['Waktunya nabung SBN'], isNotNull);
    });
    test('perkiraan saldo hanya untuk dompet harian', () {
      final i = asset('gold', [])
        ..planAmount = 500000
        ..planDay = 20;
      final bank = Account(id: 'b', name: 'B')..kind = 'bank';
      final rdn = Account(id: 'r', name: 'R')..kind = 'investment';
      final now = d(2026, 2, 5);
      expect(
        investForecast([i], now, d(2026, 3, 1), (_, _) => bank).single.amount,
        -500000,
      );
      expect(investForecast([i], now, d(2026, 3, 1), (_, _) => rdn), isEmpty);
    });
  });

  group('susunan', () {
    final now = d(2026, 2, 1);
    final list = [
      asset('gold', [tr(buy, d(2026, 1, 1), qty: 1, amount: 700)], id: 'a'),
      asset('stock', [tr(buy, d(2026, 1, 1), qty: 1, amount: 300)], id: 'b'),
    ];
    const target = {'gold': 50, 'stock': 30, 'bond': 20};
    test('jual beli berjumlah nol, uang baru terbagi habis tanpa menjual', () {
      final g = rebalance(list, target, now);
      expect(
        {for (final x in g) x.kind.key: x.move},
        {'gold': -200, 'stock': 0, 'bond': 200},
      );
      final add = rebalance(list, target, now, add: 101);
      expect(add.fold(0, (a, x) => a + x.move), 101);
      expect(add.every((x) => x.move >= 0), isTrue);
      expect(add.first.move, 0);
    });
    test('contoh susunan berjumlah 100 dan jenisnya dikenal', () {
      for (final (_, _, mix) in mixIdeas) {
        expect(mix.values.fold(0, (a, b) => a + b), 100);
        expect(
          mix.keys.every((k) => investKinds.any((x) => x.key == k)),
          isTrue,
        );
      }
    });
    test('yang perlu dicek', () {
      final x = Investment.fromJson(list[1].toJson())
        ..priceHigh = 300
        ..planAmount = 5
        ..planDay = 1;
      final kinds = [
        for (final c in investChecks(
          [list[0], x],
          d(2026, 3, 9),
          target: target,
        ))
          c.kind,
      ];
      expect(kinds, [
        CheckKind.high,
        CheckKind.plan,
        CheckKind.stale,
        CheckKind.mix,
      ]);
      expect(investChecks([list[0]], d(2026, 1, 5)), isEmpty);
    });
    test('per dompet: yang belum dipilih di bawah', () {
      final x = Investment.fromJson(list[1].toJson())..accountId = 'w';
      final p = investPlaces([list[0], x], now, (id) => id == 'w');
      expect(
        [for (final y in p) (y.accountId, y.value)],
        [('w', 300), (null, 700)],
      );
    });
  });

  group('harga kripto', () {
    test('kode dan jawaban', () {
      expect(coinPair(' BTC '), 'btcidr');
      expect(coinPair('b/../x'), isNull);
      expect(coinPair(''), isNull);
      expect(
        parseTicker(
          jsonDecode('{"ticker":{"last":"117136000","server_time":1}}'),
        ),
        117136000,
      );
      expect(parseTicker({'error': 'x'}), isNull);
    });
    test('diisi sekali sehari, hanya yang diminta', () async {
      final asked = <String>[];
      final s = RateService(
        client: MockClient((q) async {
          asked.add('${q.url}');
          return q.url.path.endsWith('btcidr')
              ? http.Response('{"ticker":{"last":"1500000000"}}', 200)
              : http.Response('{"error":"invalid_pair"}', 200);
        }),
      );
      final r = Repository(null);
      Investment coin(String id, String code, {bool follow = true}) =>
          asset('crypto', [
              tr(buy, d(2026, 1, 1), qty: .5, amount: 500000000),
            ], id: id)
            ..code = code
            ..followCoin = follow;
      await r.upsertAll([
        coin('a', 'btc'),
        coin('b', 'BTC'),
        coin('c', 'NGAWUR'),
        coin('d', 'ETH', follow: false),
      ]);
      final day = d(2026, 2, 2);
      expect(await s.updateCoins(r, now: day), 2);
      expect(asked, [
        'https://indodax.com/api/ticker/btcidr',
        'https://indodax.com/api/ticker/ngawuridr',
      ]);
      expect(investStat(r.investment('a')!, day).value, 750000000);
      asked.clear();
      expect(await s.updateCoins(r, now: day), 0);
      expect(asked.length, 1);
    });
    test('harga lama dirapikan, akhir bulan tetap ada', () {
      final i = asset('crypto', []);
      for (var k = 0; k < 1500; k++) {
        setPrice(i, d(2022, 11, 25 + k), 100.0 + k);
      }
      final now = d(2027, 1, 2);
      final ends = [for (var m = 0; m < 48; m++) d(2023, m + 1, 0)]
          .where((x) => !x.isBefore(d(2022, 11, 25)))
          .toList();
      final before = [for (final e in ends) priceAt(i, e)];
      final last = priceAt(i, now);
      thinPrices(i, now);
      expect(i.prices.length, lessThan(280));
      expect([for (final e in ends) priceAt(i, e)], before);
      expect(priceAt(i, now), last);
      final n = i.prices.length;
      thinPrices(i, now);
      expect(i.prices.length, n);
    });
  });

  test('laporan Excel dan asisten', () async {
    final r = Repository(null);
    await seedDefaults(r);
    final i = asset('stock', [
      tr(buy, d(2025, 1, 1), qty: 100, amount: 1000000),
      tr(split, d(2025, 2, 1), ratio: 2),
    ], id: 'BBCA')..code = 'bbca';
    setPrice(i, d(2025, 6, 1), 6000);
    await r.upsert(i);
    final now = d(2026, 1, 1);
    final sheets = readXlsx(buildInvestXlsx(r, now));
    expect(sheets.length, 3);
    expect('${sheets.first}', allOf(contains('BBCA'), contains('1200000')));
    final a = Assistant(r, now: now).answer('gimana investasiku?').text;
    expect(a, allOf(contains('untung'), contains('20,0%')));
  });

  group('layar', () {
    setUpAll(loadAppFonts);
    setUp(() => holdCelebrations++);
    tearDown(() => holdCelebrations--);
    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 400));
      }
    }

    final box = GlobalKey();
    Future<void> shot(WidgetTester t, String name) async {
      final dir = Platform.environment['SHOT_DIR'];
      if (dir == null) return;
      await t.runAsync(() async {
        final b =
            box.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final i = await b.toImage(pixelRatio: 2);
        final data = await i.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
    }

    Future<Repository> app(
      WidgetTester t, {
      Size? size,
      bool rich = true,
    }) async {
      t.view
        ..physicalSize = size ?? const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = Repository(null);
      await seedDefaults(r);
      r.settings.extra['onboarded'] = true;
      if (rich) await _fill(r);
      await t.pumpWidget(
        RepaintBoundary(
          key: box,
          child: CatatkuApp(repo: r),
        ),
      );
      await settle(t);
      return r;
    }

    Finder field(String label) => find.widgetWithText(TextField, label);
    Future<void> save(WidgetTester t) async {
      await settle(t);
      await t.ensureVisible(find.text('Simpan'));
      await settle(t);
      await t.tap(find.text('Simpan'));
      await settle(t);
    }

    for (final (name, size, dark) in const [
      ('hp', Size(390, 3400), false),
      ('hp-gelap', Size(390, 3400), true),
      ('desktop', Size(1366, 1700), false),
    ]) {
      testWidgets('halaman investasi lengkap: $name', (t) async {
        final r = await app(t, size: size);
        if (dark) {
          r.settings.theme = 'dark';
          r.settings.extra['amoled'] = true;
          await r.saveSettings();
        }
        openInvestments(t.element(find.byType(Shell))).ignore();
        await settle(t);
        for (final x in [
          'Perlu dicek',
          'Hasil investasi',
          'Dompet investasi',
          'Susunan aset',
          'Jadwal dan penghasilan',
          'Rekap per tahun',
        ]) {
          expect(find.text(x), findsOneWidget, reason: x);
        }
        await shot(t, 'investasi-$name');
        await t.pump(const Duration(seconds: 6));
      });
    }

    testWidgets('biaya terisi dari dompet, rencana mengisi jumlah lot', (
      t,
    ) async {
      final r = await app(t);
      final ctx = t.element(find.byType(Shell));
      final i = r.investment('saham')!;
      openTrade(ctx, i, amount: 5000000).ignore();
      await settle(t);
      // Harga 10.200: 4 lot = 4.080.000, biaya beli 0,15%.
      expect(find.text('4.080.000'), findsOneWidget);
      expect(find.text('6.120'), findsOneWidget);
      expect(find.textContaining('Modal rata-rata jadi'), findsOneWidget);
      await shot(t, 'beli');
      await save(t);
      expect(r.investment('saham')!.trades.last.fee, 6120);
      openInvestment(ctx, i).ignore();
      await settle(t);
      await shot(t, 'rincian');
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('pecah saham lewat layar', (t) async {
      final r = await app(t);
      final i = r.investment('saham')!;
      final had = investStat(i, DateTime.now());
      openAdjust(t.element(find.byType(Shell)), i).ignore();
      await settle(t);
      await t.tap(find.text('Pecah saham'));
      await t.pump();
      await t.enterText(field('1 lembar jadi berapa'), '5');
      await t.pump();
      await settle(t);
      await shot(t, 'pecah');
      await save(t);
      final s = investStat(r.investment('saham')!, DateTime.now());
      expect((s.qty, s.value, s.cost), (had.qty * 5, had.value, had.cost));
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('harga dolar dan kursnya', (t) async {
      final r = await app(t);
      openPrices(
        t.element(find.byType(Shell)),
        only: r.investment('voo'),
      ).ignore();
      await settle(t);
      await t.enterText(field('Kurs 1 USD dalam rupiah'), '17000');
      await t.enterText(field('Harga per lembar'), '600');
      await save(t);
      final q = quoteAt(r.investment('voo')!, DateTime.now())!;
      expect((q.price, q.fx), (600 * 17000, 17000));
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('susunan target: contoh, simpan, lalu uang baru', (t) async {
      final r = await app(t, size: const Size(390, 1400));
      openMix(t.element(find.byType(Shell))).ignore();
      await settle(t);
      await t.tap(find.text('Seimbang'));
      await t.pump();
      await save(t);
      expect(r.settings.investMix, {
        'bond': 30,
        'fund': 30,
        'stock': 25,
        'gold': 15,
      });
      await t.enterText(
        field('Uang yang mau ditambahkan (opsional)'),
        '5000000',
      );
      await t.pump();
      expect(find.textContaining('Jual'), findsNothing);
      await settle(t);
      await shot(t, 'susunan');
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('deposito baru dengan bunga, dompet, dan perpanjangan', (
      t,
    ) async {
      final r = await app(t, size: const Size(390, 1500));
      final ctx = t.element(find.byType(Shell));
      openInvestmentEditor(ctx, place: 'rdn').ignore();
      await settle(t);
      await t.tap(find.text('Deposito'));
      await t.pump();
      await t.enterText(field('Nama aset'), 'Deposito Jago');
      await t.enterText(field('Bunga per tahun'), '5,5');
      await t.pump();
      await settle(t);
      await shot(t, 'deposito');
      await save(t);
      final i = r.investments.firstWhere((x) => x.name == 'Deposito Jago');
      expect((i.rate, i.taxPct, i.payEvery, i.accountId), (5.5, 20, 0, 'rdn'));
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('kartu dompet investasi memperlihatkan nilai asetnya', (
      t,
    ) async {
      final r = await app(t);
      final a = r.accounts.firstWhere((x) => x.id == 'rdn');
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light, palette: 'lukisan'),
          home: AppScope(
            repo: r,
            child: Material(
              child: Align(
                child: SizedBox(
                  width: 173,
                  child: MoneyCard(
                    account: a,
                    balance: 0,
                    note: 'Aset 15jt',
                    onTap: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('Aset 15jt'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('nomor berakhir')), findsNothing);
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('isi dompet investasi dan rekap', (t) async {
      await app(t, size: const Size(390, 1100));
      final ctx = t.element(find.byType(Shell));
      openPlace(ctx, 'rdn').ignore();
      await settle(t);
      expect(find.text('Kas belum dibelikan'), findsOneWidget);
      await shot(t, 'dompet');
      Navigator.of(ctx, rootNavigator: true).popUntil((x) => x.isFirst);
      await settle(t);
      openInvestReport(ctx).ignore();
      await settle(t);
      expect(find.text('Simpan sebagai Excel'), findsOneWidget);
      await shot(t, 'rekap');
      await t.pump(const Duration(seconds: 6));
    });
  });
}

/// Portofolio contoh yang memakai semua kemampuan baru.
Future<void> _fill(Repository r) async {
  final n = DateTime.now();
  DateTime ago(int k) => DateTime(n.year, n.month, n.day - k);
  final rdn = Account(id: 'rdn', name: 'Stockbit', color: 0xFF00A66C)
    ..kind = 'investment'
    ..initialBalance = 2350000
    ..buyFee = .15
    ..sellFee = .25;
  final gold =
      Investment(
          id: 'emas',
          name: 'Emas Antam',
          trades: [
            tr(buy, ago(500), qty: 10, amount: 14500000),
            tr(buy, ago(200), qty: 5, amount: 9000000),
          ],
        )
        ..planAmount = 500000
        ..planDay = 1
        ..planSince = ago(90);
  setPrice(gold, ago(300), 1600000);
  setPrice(gold, ago(100), 2050000);
  setPrice(gold, ago(2), 2250000);
  final stock =
      Investment(
          id: 'saham',
          name: 'Bank Central Asia',
          kind: 'stock',
          trades: [
            tr(buy, ago(400), qty: 2000, amount: 18000000, fee: 27000),
            tr(sell, ago(150), qty: 500, amount: 5000000, fee: 12500),
            tr(inc, ago(120), amount: 450000, fee: 45000),
          ],
        )
        ..code = 'BBCA'
        ..accountId = 'rdn'
        ..priceHigh = 10000;
  setPrice(stock, ago(1), 10200);
  final voo =
      Investment(
          id: 'voo',
          name: 'Vanguard S&P 500',
          kind: 'foreign',
          trades: [tr(buy, ago(300), qty: 2, amount: 16000000, fx: 16000)],
        )
        ..code = 'VOO'
        ..currency = 'USD';
  setPrice(voo, ago(45), 560 * 16500, fx: 16500);
  final bond =
      Investment(
          id: 'sbn',
          name: 'Sukuk Ritel',
          kind: 'bond',
          due: DateTime(n.year + 2, n.month, 10),
          trades: [tr(buy, ago(250), qty: 2e7, amount: 20000000)],
        )
        ..rate = 6.25
        ..payEvery = 1;
  r.settings.investBench = 4;
  await r.saveSettings();
  await r.upsertAll([rdn, gold, stock, voo, bond]);
}
