import 'package:catatku/core/format.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/screens/invest_screen.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

import '../fixtures/surfaces.dart';
import '../fixtures/worst_case.dart';

Future<void> _open(WidgetTester t, int tab) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(390, 3000);
  addTearDown(t.view.reset);
  final repo = (await t.runAsync(() async {
    final r = await Repository.open(
      () => newDatabaseFactoryMemory().openDatabase('v162.db'),
    );
    await applyFixture(r, FixtureState.demo);
    return r;
  }))!;
  await t.pumpWidget(CatatkuApp(repo: repo));
  await t.pump(const Duration(seconds: 1));
  t.state<ShellState>(find.byType(Shell)).go(tab);
  for (var i = 0; i < 3; i++) {
    await t.pump(const Duration(seconds: 1));
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  test('nominal di tengah kalimat tidak terpisah dari "Rp"', () {
    final m = Money(Settings());
    expect(m.tight(300000), 'Rp\u00A0300.000');
    expect(m.tight(-5000), m(-5000).replaceAll(' ', '\u00A0'));
  });

  testWidgets('tombol penutup kartu sejajar dengan judulnya', (t) async {
    await _open(t, 2);
    expect(
      t.getTopLeft(find.text('Tagihan & langganan')).dx,
      moreOrLessEquals(t.getTopLeft(find.text('Jadwal uang')).dx, epsilon: 1),
    );
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Dompet: investasi, aset, dan utang dalam satu kartu', (t) async {
    await _open(t, 3);
    final menu = find.byType(MenuCard);
    expect(menu, findsOneWidget);
    expect(
      find.descendant(of: menu, matching: find.byType(MenuRow)),
      findsNWidgets(3),
    );
    await t.tap(find.descendant(of: menu, matching: find.text('Investasi')));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(InvestScreen), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });
}
