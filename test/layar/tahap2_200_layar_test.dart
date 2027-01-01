// Versi 2.0: lembar grafik tahap 2 terbuka tanpa galat dan tanpa meluap.
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/sheets/chart_sheets.dart';
import 'package:catatku/ui/shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  r.settings.onboarded = true;
  return r;
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await t.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  final sheets = <(String, Future<void> Function(BuildContext), Type)>[
    ('Kalender arus kas', openCashCalendar, CashCalendarSheet),
    ('Aliran uang', openMoneyFlow, MoneyFlowSheet),
    ('Kalender belanja', openYearHeat, YearHeatSheet),
    ('Peta kategori', openTreemap, TreemapSheet),
    ('Cerita bulanan', openMonthStory, MonthStorySheet),
  ];
  for (final (name, open, type) in sheets) {
    for (final width in [360.0, 800.0]) {
      testWidgets('$name terbuka di lebar $width', (t) async {
        t.view.physicalSize = Size(width, 800);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final r = (await t.runAsync(_repo))!;
        await t.pumpWidget(CatatkuApp(repo: r));
        await t.pump(const Duration(seconds: 2));
        open(t.element(find.byType(Shell))).ignore();
        await _settle(t);
        expect(find.byType(type), findsOneWidget);
        expect(find.text(name), findsWidgets);
        final fields = find.byType(TextField);
        if (fields.evaluate().isNotEmpty) {
          await t.enterText(fields.first, '12000000');
          await _settle(t);
        }
        await t.pump(const Duration(seconds: 6));
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('grafik dengan data: aliran, peta, cerita', (t) async {
    t.view.physicalSize = const Size(400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final r = (await t.runAsync(_repo))!;
    final now = DateTime.now();
    final last = DateTime(now.year, now.month - 1, 5);
    Txn tx(String cat, int v, DateTime at, [TxKind k = TxKind.expense]) => Txn(
      id: newId(),
      bookId: r.defaultBookId,
      kind: k,
      amount: v,
      categoryId: r.byPath(k, cat)!.id,
      accountId: r.accounts.first.id,
      occurredAt: at,
    );
    await t.runAsync(() async {
      for (final at in [last, DateTime(now.year, now.month, 1)]) {
        await r.upsert(tx('Gaji', 9000000, at, TxKind.income));
        await r.upsert(tx('Makanan', 2000000, at));
        await r.upsert(tx('Transportasi', 700000, at));
      }
    });
    await t.pumpWidget(CatatkuApp(repo: r));
    await t.pump(const Duration(seconds: 2));
    final c = t.element(find.byType(Shell));
    openMoneyFlow(c).ignore();
    await _settle(t);
    expect(find.byType(CustomPaint), findsWidgets);
    expect(find.textContaining('Diagram aliran uang'), findsNothing);
    Navigator.of(t.element(find.byType(MoneyFlowSheet))).pop();
    await _settle(t);
    openTreemap(c).ignore();
    await _settle(t);
    final food = find.descendant(
      of: find.byType(TreemapSheet),
      matching: find.text('Makanan'),
    );
    expect(food, findsOneWidget);
    await t.tap(food);
    await _settle(t);
    expect(find.textContaining('Semua kategori'), findsOneWidget);
    Navigator.of(t.element(find.byType(TreemapSheet))).pop();
    await _settle(t);
    openMonthStory(c).ignore();
    await _settle(t);
    expect(find.text('Bagikan slide ini'), findsOneWidget);
    await t.drag(find.byType(PageView), const Offset(-300, 0));
    await _settle(t);
    expect(find.text('Paling banyak untuk'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    expect(t.takeException(), isNull);
  });
}
