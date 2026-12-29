// v1.40: grafik, kesimpulan kesehatan, dan warna tidak boleh menyesatkan.
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/health.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/sheets/health_sheet.dart';
import 'package:catatku/ui/sheets/debt_sheets.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

import '../fixtures/surfaces.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  late Repository r;
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
  }

  Future<BuildContext> open(WidgetTester t, {int tab = 0}) async {
    t.view.physicalSize = const Size(390, 3400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    r = (await t.runAsync(
      () => Repository.open(
        () => newDatabaseFactoryMemory().openDatabase('t.db'),
      ),
    ))!;
    r.settings.onboarded = true;
    await t.pumpWidget(CatatkuApp(repo: r));
    t.state<ShellState>(find.byType(Shell)).go(tab);
    await settle(t);
    return t.element(find.byType(Shell));
  }

  test('skala grafik saldo selalu memuat nol', () {
    expect(chartRange([21900, 14600], zero: true), (lo: 0.0, hi: 21900.0));
    expect(chartRange([-500, 300], zero: true), (lo: -500.0, hi: 300.0));
    expect(chartRange([-500, -200], zero: true), (lo: -500.0, hi: 0.0));
    expect(chartRange([90, 100], zero: false), (lo: 90.0, hi: 100.0));
  });

  test('satu masalah berat tidak tertutup rata-rata', () {
    const h = FinanceHealth(
      income: 1,
      expense: 1,
      months: 1,
      liquid: 1,
      installments: 0,
      items: [
        HealthItem('save', HealthLevel.good, .8),
        HealthItem('emergency', HealthLevel.good, 13),
        HealthItem('debt', HealthLevel.fair, .35),
        HealthItem('solvency', HealthLevel.poor, 1.1),
      ],
    );
    expect(h.alerts, 1);
    expect(
      [for (final i in h.byUrgency) i.key],
      ['solvency', 'debt', 'save', 'emergency'],
    );
  });

  for (final dark in [false, true]) {
    test('irisan donat mudah dibedakan (${dark ? 'gelap' : 'terang'})', () {
      final slices = [
        for (final n in [
          'Belanja',
          'Makanan',
          'Kesehatan',
          'Kopi',
          'Transportasi',
          'Listrik',
          'Hiburan',
          'Internet & Pulsa',
        ])
          Slice(n, 1, rootColors[n]!),
      ];
      final c = sliceColors(slices, dark: dark);
      for (var i = 0; i < c.length; i++) {
        for (var j = 0; j < i; j++) {
          expect(
            colorDistance(c[i], c[j]),
            greaterThan(.09),
            reason: '${slices[i].label} dan ${slices[j].label}',
          );
        }
      }
      // Warna yang sudah beda dibiarkan.
      expect(c.first, toneOf(slices.first.color, dark: dark));
    });
  }

  testWidgets('Cek kesehatan tidak bilang sehat saat utang melebihi harta', (
    t,
  ) async {
    final c = await open(t);
    openHealth(c).ignore();
    await settle(t);
    expect(find.text('Perlu perhatian'), findsOneWidget);
    expect(find.text('Keuanganmu sehat'), findsNothing);
    expect(find.text('Ada 1 hal yang perlu perhatian'), findsOneWidget);
    expect(
      t.getTopLeft(find.text('Utang dibanding harta')).dy,
      lessThan(t.getTopLeft(find.text('Menabung')).dy),
    );
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Utang yang makin lunas tidak berwarna merah', (t) async {
    await open(t, tab: 2);
    expect(r.debts.any((d) => d.kind == DebtKind.owe), isTrue);
    await t.tap(find.text('Utang & piutang'));
    await settle(t);
    final list = find.byType(DebtSummary);
    expect(list, findsOneWidget);
    final red = t.element(list).c.expense;
    expect(
      t.widgetList<ProgressBar>(find.byType(ProgressBar)).map((b) => b.color),
      isNot(contains(red)),
    );
    await t.pump(const Duration(seconds: 6));
  });
}
