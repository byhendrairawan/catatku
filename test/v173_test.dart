// Fitur v1.73: penjaga catatan, simulasi perkiraan saldo, dan anggaran dari
// kebiasaan.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/anomaly.dart';
import 'package:catatku/domain/auto_budget.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/forecast.dart';
import 'package:catatku/ui/sheets/forecast_sheet.dart';
import 'package:catatku/ui/sheets/guard_sheet.dart';
import 'package:catatku/ui/sheets/managers.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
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

final _now = DateTime(2026, 12, 15, 12);

String _cat(Repository r, String name) => r.allCategories
    .firstWhere((c) => c.name == name && !c.deleted && c.parentId == null)
    .id;

Txn _t(
  Repository r,
  int amount,
  DateTime at, {
  String memo = '',
  String cat = 'Makanan',
}) => Txn(
  id: newId(),
  bookId: r.defaultBookId,
  kind: TxKind.expense,
  amount: amount,
  categoryId: _cat(r, cat),
  accountId: 'bca',
  occurredAt: at,
  memo: memo,
);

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

  group('penjaga catatan', () {
    test('kelebihan dan kekurangan nol', () async {
      final r = await _repo();
      final odd = _t(r, 180000, DateTime(2026, 12, 10), memo: 'Kopi');
      final less = _t(r, 1800, DateTime(2025, 2, 3), memo: 'kopi');
      await r.upsertAll([
        for (var i = 1; i < 7; i++)
          _t(r, 18000 + i * 500, DateTime(2026, 11, i), memo: 'kopi'),
        odd,
        less,
      ]);
      final list = findOdd(r, _now);
      expect(list.map((x) => x.kind), [OddKind.zeros, OddKind.zeros]);
      expect(list.map((x) => x.fix), [18000, 18000]);
      final undo = await fixZeros(r, list.first);
      expect(r.txn(odd.id)!.amount, 18000);
      expect(findOdd(r, _now).length, 1);
      await undo();
      expect(r.txn(odd.id)!.amount, 180000);
      // Yang dibilang benar tidak ditanya lagi, sampai jumlahnya berubah.
      await markFine(r, list.first);
      expect(findOdd(r, _now).length, 1);
      await r.upsert(r.txn(odd.id)!..amount = 1800000);
      expect(findOdd(r, _now).length, 2);
    });

    test('kembar di hari yang sama, bukan kebiasaan', () async {
      final r = await _repo();
      final day = DateTime(2026, 12, 3, 9);
      await r.upsertAll([
        _t(r, 50000, day, memo: 'bensin'),
        _t(r, 50000, day.add(const Duration(hours: 2)), memo: 'Bensin'),
        _t(r, 50000, DateTime(2026, 12, 4), memo: 'bensin'),
        // parkir kecil dan ojek pulang pergi memang berulang
        _t(r, 2000, day, memo: 'parkir'),
        _t(r, 2000, day, memo: 'parkir'),
        for (var i = 1; i < 5; i++)
          for (final h in [8, 17])
            _t(r, 12000, DateTime(2026, 12, i, h), memo: 'ojek'),
      ]);
      final x = findOdd(r, _now).single;
      expect(x.kind, OddKind.twin);
      expect(x.txns.length, 2);
      await r.remove(x.first);
      expect(findOdd(r, _now), isEmpty);
    });

    test('jauh di atas kebiasaan hanya untuk yang baru', () async {
      final r = await _repo();
      await r.upsertAll([
        for (var i = 1; i < 29; i++)
          _t(r, 20000 + i * 1000, DateTime(2026, 10, i)),
        _t(r, 900000, DateTime(2026, 12, 9), memo: 'katering'),
        _t(r, 950000, DateTime(2026, 5, 9), memo: 'syukuran'),
        _t(r, 90000, DateTime(2026, 12, 9), memo: 'traktir'),
      ]);
      final x = findOdd(r, _now).single;
      expect((x.kind, x.first.amount), (OddKind.high, 900000));
    });
  });

  group('bagaimana kalau', () {
    final f = Forecast(
      start: 1000000,
      days: [for (var i = 0; i <= 60; i++) DateTime(2026, 12, 15 + i)],
      balances: [for (var i = 0; i <= 60; i++) 1000000 - i * 10000],
      events: const [],
      dailySpend: 10000,
      hasIncome: false,
    );
    test('beli sekali, tagihan bulanan, dan hemat', () {
      final buy = tryWhatIf(f, [WhatIf('HP', -500000, DateTime(2026, 12, 20))]);
      expect(buy.balances[4], f.balances[4]);
      expect(buy.balances[5], f.balances[5] - 500000);
      expect(buy.shortDay, DateTime(2027, 2, 4));
      final bill = tryWhatIf(f, [
        WhatIf('Kos', -100000, DateTime(2026, 12, 31), monthly: true),
      ]);
      expect(bill.events.map((e) => e.date), [
        DateTime(2026, 12, 31),
        DateTime(2027, 1, 31),
      ]);
      expect(bill.end, f.end - 200000);
      expect(tryWhatIf(f, const [], cut: 20).end, f.end + 60 * 2000);
      // tanggal yang sudah lewat dianggap besok
      expect(tryWhatIf(f, [WhatIf('x', 5, DateTime(2020))]).balances.take(2), [
        1000000,
        990005,
      ]);
    });
  });

  group('anggaran dari kebiasaan', () {
    Future<Repository> habit() async {
      final r = await _repo();
      await r.upsertAll([
        for (final (m, food, move) in [
          (9, 900000, 300000),
          (10, 1210000, 310000),
          (11, 1000000, 290000),
        ]) ...[
          _t(r, food, DateTime(2026, m, 2)),
          _t(r, move, DateTime(2026, m, 3), cat: 'Transportasi'),
        ],
        _t(r, 5000000, DateTime(2026, 10, 3), cat: 'Belanja'),
      ]);
      return r;
    }

    test('nilai tengah tiga bulan, dibulatkan ke atas', () async {
      final r = await habit();
      final ideas = budgetIdeas(r, _now);
      expect(ideas.map((x) => (x.category.name, x.amount)), [
        ('Makanan', 1000000),
        ('Transportasi', 300000),
      ]);
      final food = _cat(r, 'Makanan');
      await r.upsert(
        Budget(id: 'a', name: 'M', limit: 1, items: [BudgetItem(food, 1)]),
      );
      expect(budgetIdeas(r, _now).single.category.name, 'Transportasi');
      expect(budgetIdeas(r, DateTime(2026, 10, 15)), isEmpty);
    });

    test('geser jatah hanya berlaku bulan ini dan bisa dibatalkan', () async {
      final r = await habit();
      Budget b(String id, String cat, int v) => Budget(
        id: id,
        name: cat,
        limit: v,
        items: [BudgetItem(_cat(r, cat), v)],
      );
      await r.upsertAll([
        b('a', 'Makanan', 1000000),
        b('b', 'Transportasi', 500000),
        _t(r, 1045000, DateTime(2026, 12, 5)),
        _t(r, 100000, DateTime(2026, 12, 5), cat: 'Transportasi'),
      ]);
      final x = shiftIdea(r, _now)!;
      expect((x.from.id, x.to.id, x.amount), ('b', 'a', 50000));
      final undo = await applyShift(r, x);
      Budget get(String id) => r.budgets.firstWhere((b) => b.id == id);
      int cap(String id, DateTime at) =>
          r.usageOf(get(id), at).cap(get(id).limit);
      expect((cap('a', _now), cap('b', _now)), (1050000, 450000));
      expect(cap('a', DateTime(2027, 1, 3)), 1000000);
      expect(Budget.fromJson(get('a').toJson()).shiftAt(x.start), 50000);
      expect(shiftIdea(r, _now), isNull);
      await undo();
      expect(cap('a', _now), 1000000);
      expect(get('a').extra.containsKey('shift'), isFalse);
      // longgar di awal bulan belum tentu longgar sampai akhir
      await r.upsert(_t(r, 200000, DateTime(2026, 12, 6), cat: 'Transportasi'));
      expect(shiftIdea(r, _now), isNull);
    });
  });

  testWidgets('penjaga: betulkan nol lalu semua wajar', (t) async {
    final r = (await t.runAsync(_repo))!;
    final n = DateTime.now();
    DateTime ago(int d) => DateTime(n.year, n.month, n.day - d, 9);
    final odd = _t(r, 180000, ago(1), memo: 'kopi');
    await t.runAsync(
      () => r.upsertAll([
        for (var i = 2; i < 8; i++) _t(r, 18000, ago(i), memo: 'kopi'),
        odd,
        _t(r, 75000, ago(2), memo: 'pulsa'),
        _t(r, 75000, ago(2), memo: 'pulsa'),
      ]),
    );
    await _pump(t, r, const GuardSheet(), height: 800);
    await _save(t, 'penjaga');
    await t.tap(find.textContaining('Jadikan'));
    await _settle(t);
    expect(r.txn(odd.id)!.amount, 18000);
    await t.tap(find.text('Sudah benar'));
    await _settle(t);
    expect(find.text('Semua tampak wajar'), findsOneWidget);
    await t.pump(const Duration(seconds: 8));
    expect(t.takeException(), isNull);
  });

  testWidgets('perkiraan: coba beli sesuatu', (t) async {
    final r = (await t.runAsync(_repo))!;
    await t.runAsync(
      () => r.upsert(r.account('bca')!..initialBalance = 3000000),
    );
    await _pump(t, r, const ForecastSheet());
    await t.tap(find.text('Beli sesuatu'));
    await _settle(t);
    await t.enterText(find.byType(TextField).first, '4000000');
    await _save(t, 'andai-isi');
    await t.tap(find.text('Lihat hasilnya'));
    await _settle(t);
    expect(find.textContaining('Saldo bisa minus'), findsOneWidget);
    expect(find.textContaining('lebih sedikit'), findsOneWidget);
    await _save(t, 'andai');
    await t.tap(find.byTooltip('Hapus Beli sesuatu'));
    await _settle(t);
    expect(find.textContaining('Saldo bisa minus'), findsNothing);
    expect(r.allTxns, isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('anggaran: dibuatkan dari kebiasaan', (t) async {
    final r = (await t.runAsync(_repo))!;
    final n = DateTime.now();
    await t.runAsync(
      () => r.upsertAll([
        for (var i = 1; i < 4; i++) ...[
          _t(r, 1000000, DateTime(n.year, n.month - i, 1, 9)),
          _t(r, 300000, DateTime(n.year, n.month - i, 2), cat: 'Transportasi'),
        ],
        _t(r, 1200000, DateTime(n.year, n.month, n.day)),
      ]),
    );
    await _pump(
      t,
      r,
      Builder(
        builder: (c) => TextButton(
          onPressed: () => openBudgets(c),
          child: const Text('buka'),
        ),
      ),
      height: 800,
    );
    await t.tap(find.text('buka'));
    await _settle(t);
    await t.tap(find.text('Buatkan dari kebiasaanku'));
    await _settle(t);
    await _save(t, 'anggaran-usul');
    await t.tap(find.text('Buat 2 anggaran'));
    await _settle(t);
    expect(r.budgets.length, 2);
    expect(cycleRange(r.budgets.first, n).contains(n), isTrue);
    await _save(t, 'anggaran-jadi');
    await t.tap(find.text('Geser jatah'));
    await _settle(t);
    expect(find.textContaining('digeser ke sini'), findsOneWidget);
    await _save(t, 'anggaran-geser');
    await t.pump(const Duration(seconds: 8));
    expect(t.takeException(), isNull);
  });
}
