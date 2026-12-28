// Fitur v1.74: kurs dan harga emas, tombol di notifikasi, barcode kamera,
// dan perkiraan stok habis.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/calc.dart' show recurringTxnId;
import 'package:catatku/domain/pos.dart';
import 'package:catatku/domain/rates.dart';
import 'package:catatku/domain/reminders.dart';
import 'package:catatku/domain/stock.dart';
import 'package:catatku/platform/notify.dart';
import 'package:catatku/platform/rates.dart';
import 'package:catatku/ui/screens/business_screen.dart';
import 'package:catatku/ui/screens/pos_screen.dart';
import 'package:catatku/ui/screens/scan_screen.dart';
import 'package:catatku/ui/sheets/bill_pay.dart';
import 'package:catatku/ui/sheets/extras.dart' show askForeign;
import 'package:catatku/ui/sheets/invest_sheets.dart';
import 'package:catatku/ui/sheets/notice_open.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  r.settings.onboarded = true;
  await r.removeSamples();
  for (final a in r.accounts.toList()) {
    await r.remove(a);
  }
  await r.upsertAll([
    Account(id: 'bca', name: 'BCA Tabungan', extra: {'main': true}),
    Account(id: 'gopay', name: 'GoPay'),
    Account(id: 'tunai', name: 'Tunai'),
  ]);
  return r;
}

String _rp(int v) => 'Rp$v';

/// Kurs palsu: mencatat alamat yang diminta.
RateService _rates(Map<String, double> rates, List<Uri> asked) => RateService(
  client: MockClient((q) async {
    asked.add(q.url);
    final code = q.url.pathSegments[2];
    final v = rates[code];
    return v == null
        ? http.Response('{}', 500)
        : http.Response(
            '{"date":"2026-12-24","base":"$code","quote":"IDR","rate":$v}',
            200,
          );
  }),
);

RecurringRule _bill(Repository r, DateTime next, {bool ask = false}) =>
    RecurringRule(
      id: 'listrik',
      bookId: r.defaultBookId,
      kind: TxKind.expense,
      amount: 350000,
      accountId: 'bca',
      memo: 'Listrik',
      frequency: Frequency.month,
      nextDate: next,
    )..ask = ask;

final _shot = GlobalKey();

Future<void> _pump(
  WidgetTester t,
  Repository r,
  Widget child, {
  double height = 1500,
}) async {
  t.view.physicalSize = Size(400, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    AppScope(
      repo: r,
      child: RepaintBoundary(
        key: _shot,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          home: Scaffold(body: child),
        ),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 300));
}

/// Basis data berjalan di waktu nyata, animasinya di waktu tes.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 200));
  }
}

/// Gambar layar untuk diperiksa mata, hanya bila SHOTS diisi nama folder.
Future<void> _save(WidgetTester t, String name) async {
  final dir = Platform.environment['SHOTS'];
  if (dir == null) return;
  await t.runAsync(() async {
    final b =
        _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await b.toImage();
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    for (final (family, files) in [
      (
        'PlusJakartaSans',
        [for (var w = 400; w <= 800; w += 100) 'PlusJakartaSans-$w'],
      ),
      ('PhosphorRegular', ['PhosphorRegular']),
      ('PhosphorBold', ['PhosphorBold']),
      ('PhosphorFill', ['PhosphorFill']),
    ]) {
      final loader = FontLoader(family);
      for (final f in files) {
        final bytes = File('assets/fonts/$f.ttf').readAsBytesSync();
        loader.addFont(Future.value(bytes.buffer.asByteData()));
      }
      await loader.load();
    }
  });

  tearDown(() => RateService.instance = RateService());

  group('kurs dan emas', () {
    test('jawaban dibaca, yang aneh ditolak', () {
      final q = RateQuote.parse('XAU', {
        'date': '2026-12-24',
        'base': 'XAU',
        'quote': 'IDR',
        'rate': 72000000,
      })!;
      expect(q.perGram.round(), 2314854);
      for (final bad in [
        null,
        'x',
        {'date': '2026-12-24', 'rate': 0},
        {'date': 'kemarin', 'rate': 5},
        {'date': '2026-12-24', 'base': 'USD', 'rate': 5},
        {'date': '2026-12-24', 'quote': 'EUR', 'rate': 5},
      ]) {
        expect(RateQuote.parse('XAU', bad), isNull, reason: '$bad');
      }
      expect(RateQuote('USD', 16312.4567, DateTime(2026)).neat, 16312.46);
      expect(RateQuote('JPY', 107.23184, DateTime(2026)).neat, 107.2318);
    });

    test('sekali sehari, dan hanya kode mata uang yang dikirim', () async {
      final r = await _repo();
      final asked = <Uri>[];
      final s = _rates({'USD': 16300}, asked);
      final day = DateTime(2026, 12, 28, 9);
      expect((await s.quote(r, 'USD', now: day))!.rate, 16300);
      expect((await s.quote(r, 'USD', now: day))!.rate, 16300);
      expect('${asked.single}', 'https://api.frankfurter.dev/v2/rate/USD/IDR');
      // Tanpa internet: yang lama dipakai paling lama seminggu.
      final off = _rates({}, []);
      expect(
        (await off.quote(r, 'USD', now: DateTime(2026, 12, 30)))!.rate,
        16300,
      );
      expect(await off.quote(r, 'USD', now: DateTime(2027, 1, 9)), isNull);
      expect(await off.quote(r, 'SGD', now: day), isNull);
    });

    test('emas yang mengikuti harga dunia diisi sekali sehari', () async {
      final r = await _repo();
      final day = DateTime(2026, 12, 28, 9);
      Investment gold(String id, {bool follow = false, String kind = 'gold'}) =>
          Investment(
            id: id,
            name: id,
            kind: kind,
            trades: [
              InvestTrade(
                id: 'b$id',
                kind: TradeKind.buy,
                at: DateTime(2026, 1, 5),
                qty: 10,
                amount: 15000000,
              ),
            ],
          )..followGold = follow;
      await r.upsertAll([gold('antam', follow: true), gold('cincin')]);
      final asked = <Uri>[];
      final s = _rates({'XAU': 72000000}, asked);
      expect(await _rates({}, []).updateGold(r, now: day), 0);
      expect(await s.updateGold(r, now: day), 1);
      expect(await s.updateGold(r, now: day), 0);
      expect(asked.length, 1);
      Investment at(String id) => r.investments.firstWhere((i) => i.id == id);
      expect(at('antam').prices.single.price, 2314854);
      expect(at('cincin').prices, isEmpty);
      // Besoknya tanpa internet: harga lama tidak ditulis sebagai harga baru.
      expect(
        await _rates({}, []).updateGold(r, now: DateTime(2026, 12, 29)),
        0,
      );
      expect(at('antam').prices.length, 1);
      // Tersimpan dan dibaca kembali.
      expect(Investment.fromJson(at('antam').toJson()).followGold, isTrue);
    });

    testWidgets('kurs terisi di lembar mata uang asing', (t) async {
      final r = (await t.runAsync(_repo))!;
      final asked = <Uri>[];
      RateService.instance = _rates({'USD': 16312.4567}, asked);
      (String, double, double)? got;
      await _pump(
        t,
        r,
        height: 900,
        Builder(
          builder: (c) => TextButton(
            onPressed: () async => got = await askForeign(c),
            child: const Text('buka'),
          ),
        ),
      );
      await t.tap(find.text('buka'));
      await _settle(t);
      expect(asked, isEmpty);
      await t.enterText(find.widgetWithText(TextField, 'Nominal'), '10');
      await t.tap(find.text('Ambil kurs hari ini'));
      await _settle(t);
      expect(find.text('16312,46'), findsOneWidget);
      expect(find.textContaining('Kurs tengah 24 Des 2026'), findsOneWidget);
      await _save(t, 'v174_kurs');
      // Pindah mata uang: kurs dolar tidak boleh terbawa.
      await t.tap(find.byType(DropdownButtonFormField<String>));
      await _settle(t);
      await t.tap(find.textContaining('SGD').last);
      await _settle(t);
      expect(find.text('16312,46'), findsNothing);
      await t.tap(find.text('Ambil kurs hari ini'));
      await _settle(t);
      expect(find.textContaining('Kurs belum bisa diambil'), findsOneWidget);
      await t.enterText(
        find.widgetWithText(TextField, 'Kurs: 1 SGD = ... rupiah'),
        '12500',
      );
      await t.pump();
      await t.tap(find.text('Pakai'));
      await _settle(t);
      expect(got, ('SGD', 10.0, 12500.0));
    });

    testWidgets('harga emas dunia mengisi kolomnya', (t) async {
      final r = (await t.runAsync(_repo))!;
      RateService.instance = _rates({'XAU': 72000000}, []);
      final i = Investment(
        id: 'antam',
        name: 'Emas Antam',
        trades: [
          InvestTrade(
            id: 'b',
            kind: TradeKind.buy,
            at: DateTime(2026, 1, 5),
            qty: 10,
            amount: 15000000,
          ),
        ],
      );
      await t.runAsync(() => r.upsert(i));
      await _pump(t, r, height: 800, PricesSheet(only: i));
      await t.tap(find.text('Ambil harga emas dunia'));
      await _settle(t);
      expect(find.text('2.314.854'), findsOneWidget);
      expect(r.investments.single.prices, isEmpty);
      await _save(t, 'v174_emas');
      await t.tap(find.text('Ikuti harga emas dunia'));
      await _settle(t);
      expect(r.investments.single.followGold, isTrue);
      expect(r.investments.single.prices.single.price, 2314854);
      await t.pump(const Duration(seconds: 8));
    });
  });

  group('tombol notifikasi', () {
    final s = Settings()..remindBills = true;
    List<PlannedReminder> plan(
      List<RecurringRule> rules,
      DateTime now, {
      List<Debt> debts = const [],
    }) => planReminders(
      settings: s,
      rules: rules,
      debts: debts,
      money: _rp,
      now: now,
    );
    tearDown(() => s.snoozed = {});

    test('tanda tombol dan kunci', () {
      const key = 'bill:listrik:2026-12-27';
      for (final a in NoticeAction.values) {
        expect(NoticeAction.read(a.tag(key)), (a, key));
      }
      expect(NoticeAction.read(key), (null, key));
      expect(baseKey('$key@2026-12-28'), key);
      expect(keyDay('$key@2026-12-28'), DateTime(2026, 12, 27));
    });

    test('besok diingatkan lagi, hilang bila sudah dibayar', () async {
      final r = await _repo();
      final rule = _bill(r, DateTime(2026, 12, 28), ask: true);
      final first = plan([rule], DateTime(2026, 12, 27, 8)).first;
      expect(first.key, 'bill:listrik:2026-12-27');
      expect((first.payable, first.snoozable), (true, true));

      s.snoozed = snooze(s.snoozed, first.key, DateTime(2026, 12, 27, 20));
      var x = plan([rule], DateTime(2026, 12, 27, 20)).first;
      expect(x.at, DateTime(2026, 12, 28, 9));
      expect(x.title, 'Hari ini jatuh tempo: Listrik');
      // Ditunda lagi dari pengingat tundaan.
      s.snoozed = snooze(s.snoozed, x.key, DateTime(2026, 12, 28, 10));
      expect(s.snoozed.length, 1);
      x = plan([rule], DateTime(2026, 12, 28, 10)).first;
      expect(x.at, DateTime(2026, 12, 29, 9));
      expect(x.title, 'Lewat 1 hari: Listrik');
      // Dibayar: jadwalnya maju dan tundaannya tidak tampil.
      rule.nextDate = DateTime(2027, 1, 28);
      expect(
        plan([rule], DateTime(2026, 12, 28, 10)).first.key,
        'bill:listrik:2027-01-27',
      );
      // Yang sudah lewat dibuang saat menunda yang lain.
      expect(
        snooze(s.snoozed, 'debt:a:2027-01-01', DateTime(2027, 1, 2)).keys,
        ['debt:a:2027-01-01'],
      );
    });

    test('piutang orang lain tidak diberi tombol bayar', () {
      final x = plan(
        [],
        DateTime(2026, 12, 18, 7),
        debts: [
          Debt(
            id: 'd',
            person: 'Budi',
            amount: 5000,
            kind: DebtKind.lend,
            due: DateTime(2026, 12, 19),
          ),
        ],
      ).single;
      expect((x.payable, x.snoozable), (false, true));
    });

    test('tombol di tiap sistem', () {
      final x = PlannedReminder(
        key: 'bill:a:2026-12-27',
        at: DateTime(2026, 12, 27, 9),
        title: '',
        body: '',
        payable: true,
        snoozable: true,
      );
      final d = Notifier.detailsOf(x);
      expect(d.android!.actions!.map((a) => a.title), [
        'Sudah dibayar',
        'Ingatkan besok',
      ]);
      expect(d.android!.actions!.every((a) => a.showsUserInterface), isTrue);
      expect(d.iOS!.categoryIdentifier, 'tagihan');
      expect(d.linux!.actions.length, 2);
      NotificationResponse res(String payload, String? action) =>
          NotificationResponse(
            notificationResponseType:
                NotificationResponseType.selectedNotificationAction,
            payload: payload,
            actionId: action,
          );
      const tag = 'bayar|bill:a:2026-12-27';
      expect(Notifier.tagOf(res(x.key, 'bayar')), tag);
      // Windows: isi dan tanda tombolnya teks yang sama.
      final w = d.windows!.actions.first.arguments;
      expect(Notifier.tagOf(res(w, w)), tag);
      expect(Notifier.tagOf(res(x.key, x.key)), x.key);
      expect(Notifier.tagOf(res(x.key, null)), x.key);
      expect(Notifier.tagOf(null), isNull);
    });

    testWidgets('sudah dibayar: mencatat sekali, bukan tagihan bulan depan', (
      t,
    ) async {
      final r = (await t.runAsync(_repo))!;
      final today = dayOf(DateTime.now());
      final due = DateTime(today.year, today.month, today.day + 1);
      final key = 'bill:listrik:${ymd(today)}';
      await t.runAsync(() => r.upsert(_bill(r, due)));
      await _pump(
        t,
        r,
        height: 800,
        Builder(
          builder: (c) => TextButton(
            onPressed: () => openNotice(c, key, paid: true),
            child: const Text('buka'),
          ),
        ),
      );
      await t.tap(find.text('buka'));
      await _settle(t);
      expect(find.byType(BillPaySheet), findsOneWidget);
      await _save(t, 'v174_bayar');
      await t.enterText(find.byType(TextField).first, '360000');
      await t.tap(find.text('Catat'));
      await _settle(t);
      expect(r.txn(recurringTxnId('listrik', due))!.amount, 360000);
      final rule = r.recurring.single;
      // Jumlah tetapnya tidak ikut berubah.
      expect(rule.amount, 350000);
      expect(rule.nextDate.isAfter(due), isTrue);
      await t.pump(const Duration(seconds: 8));
      // Tombol yang sama ditekan lagi dari notifikasi lama.
      await t.tap(find.text('buka'));
      await _settle(t);
      expect(find.byType(BillPaySheet), findsNothing);
      expect(find.text('Sudah tercatat'), findsOneWidget);
      await t.pump(const Duration(seconds: 8));
    });
  });

  group('kasir', () {
    test('kode kamera dan pengulangan', () {
      final p = [
        Product(id: 'a', bookId: 'b', name: 'Teh', sku: '036000291452'),
      ];
      expect(productByCode(p, '0036000291452')?.id, 'a');
      expect(productByCode(p, '36000291452'), isNull);
      final g = ScanGate();
      final t = DateTime(2026);
      DateTime ms(int v) => t.add(Duration(milliseconds: v));
      expect(g.accept('1', t), isTrue);
      expect(g.accept('1', ms(1000)), isFalse);
      // Masih terlihat terus: tetap satu.
      expect(g.accept('1', ms(2000)), isFalse);
      expect(g.accept('2', ms(2100)), isTrue);
      expect(g.accept('2', ms(4000)), isTrue);
    });

    test('perkiraan stok habis', () {
      final now = DateTime(2026, 12, 28, 15);
      Product p(String id, num stock) =>
          Product(id: id, bookId: 'b', name: id, stock: stock);
      Invoice sale(String id, int ago, num qty) => Invoice(
        id: '$id$ago',
        bookId: 'b',
        number: '',
        date: DateTime(2026, 12, 28 - ago),
        lines: [InvoiceLine(productId: id, name: id, price: 1, qty: qty)],
      );
      final out = stockForecasts(
        [p('kopi', 12), p('teh', 500), p('roti', 5), p('habis', 0)],
        [
          for (final d in [0, 3, 6, 9]) sale('kopi', d, 10),
          for (final d in [0, 3, 6, 9]) sale('teh', d, 10),
          // Baru laku dua hari: belum bisa diperkirakan.
          sale('roti', 0, 20),
          sale('roti', 9, 20),
          for (final d in [0, 3, 6, 9]) sale('habis', d, 1),
        ],
        now,
      );
      final f = out.single;
      expect((f.product.id, f.perDay, f.days), ('kopi', 4.0, 3));
      expect(f.toBuy(), 44);
    });

    testWidgets('kamera: barang masuk keranjang, kode asing ditawarkan', (
      t,
    ) async {
      final r = (await t.runAsync(_repo))!;
      late ValueChanged<String> seen;
      String? back;
      await _pump(
        t,
        r,
        height: 800,
        Builder(
          builder: (c) => TextButton(
            onPressed: () async => back = await Navigator.of(c).push<String>(
              MaterialPageRoute(
                builder: (_) => ScanScreen(
                  camera: (fn) {
                    seen = fn;
                    return const ColoredBox(color: Colors.black);
                  },
                  onCode: (code) => code == '899'
                      ? const ScanReply('Kopi, 1 di keranjang')
                      : ScanReply(
                          'Belum ada barang dengan kode $code',
                          ok: false,
                          actionLabel: 'Tambah',
                        ),
                ),
              ),
            ),
            child: const Text('buka'),
          ),
        ),
      );
      await t.tap(find.text('buka'));
      await _settle(t);
      seen('899');
      await _settle(t);
      expect(find.text('Kopi, 1 di keranjang'), findsOneWidget);
      seen('123');
      await _settle(t);
      await _save(t, 'v174_pindai');
      await t.tap(find.text('Tambah'));
      await _settle(t);
      expect(back, '123');
    });

    testWidgets('tombol pindai hanya di perangkat berkamera', (t) async {
      final r = (await t.runAsync(_repo))!;
      await t.runAsync(
        () => r.upsert(Book(id: 'toko', name: 'Toko')..business = true),
      );
      final now = DateTime.now();
      await t.runAsync(
        () => r.upsertAll([
          Product(id: 'k', bookId: 'toko', name: 'Kopi susu', stock: 12),
          for (final d in [0, 3, 6, 9])
            Invoice(
              id: 'i$d',
              bookId: 'toko',
              number: 'N$d',
              date: DateTime(now.year, now.month, now.day - d),
              lines: [
                InvoiceLine(
                  productId: 'k',
                  name: 'Kopi susu',
                  price: 5000,
                  qty: 10,
                ),
              ],
            ),
        ]),
      );
      for (final (os, n) in [
        (TargetPlatform.android, 1),
        (TargetPlatform.windows, 0),
      ]) {
        debugDefaultTargetPlatformOverride = os;
        await _pump(
          t,
          r,
          height: 800,
          PosScreen(key: UniqueKey(), bookId: 'toko'),
        );
        await _settle(t);
        expect(find.byTooltip('Pindai dengan kamera'), findsNWidgets(n));
      }
      debugDefaultTargetPlatformOverride = null;
      await _pump(t, r, height: 2400, const BusinessScreen());
      await _settle(t);
      expect(
        find.textContaining('Habis kira-kira 3 hari lagi'),
        findsOneWidget,
      );
      await _save(t, 'v174_stok');
      await t.pump(const Duration(seconds: 8));
    });
  });
}
