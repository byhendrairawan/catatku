// Versi 1.99: lembar alat rencana tahap 1 terbuka tanpa galat dan tanpa meluap.
import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/sheets/plan_tool_sheets.dart';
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
    ('Bertahan tanpa gaji', openRunway, RunwaySheet),
    ('Tabel cicilan', openAmortization, AmortSheet),
    ('Dana tagihan tahunan', openYearlyBills, YearlyBillSheet),
    ('Cicilan kartu', openCardInstallments, CardInstallSheet),
    ('Toko termurah', openCheapest, CheapestSheet),
    ('Tonggak kekayaan', openMilestones, MilestoneSheet),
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

  testWidgets('tabel cicilan dan bayar lebih cepat', (t) async {
    t.view.physicalSize = const Size(400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final r = (await t.runAsync(_repo))!;
    await t.pumpWidget(CatatkuApp(repo: r));
    await t.pump(const Duration(seconds: 2));
    openAmortization(t.element(find.byType(Shell))).ignore();
    await _settle(t);
    final fields = find.byType(TextField);
    await t.enterText(fields.first, '100000000');
    await _settle(t);
    expect(find.text('Cicilan per bulan'), findsOneWidget);
    expect(find.text('Tampilkan semua bulan'), findsOneWidget);
    await t.enterText(fields.last, '1000000');
    await _settle(t);
    expect(find.text('Lunas lebih cepat'), findsOneWidget);
    expect(find.text('Hemat bunga'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    expect(t.takeException(), isNull);
  });
}
