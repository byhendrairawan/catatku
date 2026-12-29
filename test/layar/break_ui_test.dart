import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

import '../fixtures/surfaces.dart';
import '../fixtures/worst_case.dart';

/// Membuka semua tab dan lembar dengan data terburuk (nama terpanjang yang
/// diizinkan formulir, nominal besar, kosong, satu huruf) lalu memastikan
/// tidak ada tata letak yang meluap.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  for (final (width, scale, state) in const [
    (320.0, 1.0, FixtureState.worst),
    (320.0, 2.0, FixtureState.worst),
    (390.0, 1.0, FixtureState.demo),
    (390.0, 2.0, FixtureState.worst),
    (390.0, 1.0, FixtureState.empty),
    (1366.0, 1.0, FixtureState.worst),
  ]) {
    testWidgets('tidak meluap: ${state.name}, lebar $width, huruf x$scale', (
      tester,
    ) async {
      final breaks = <String>[];
      var where = '';
      final old = FlutterError.onError;
      FlutterError.onError = (d) =>
          breaks.add('$where: ${d.exceptionAsString().split('\n').first}');
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      final height = width < 700 ? 844.0 : 900.0;
      final repo = (await tester.runAsync(() async {
        final r = await Repository.open(
          () => newDatabaseFactoryMemory().openDatabase('break.db'),
        );
        await applyFixture(r, state);
        return r;
      }))!;

      Future<void> settle() async {
        for (var i = 0; i < 3; i++) {
          await tester.pump(const Duration(milliseconds: 700));
        }
      }

      // Layar dibuat tinggi supaya bagian bawah halaman ikut ditata.
      Future<void> stretch() async {
        tester.view.physicalSize = Size(width, 4400);
        await settle();
        tester.view.physicalSize = Size(width, height);
        await settle();
      }

      try {
        tester.view.physicalSize = Size(width, height);
        await tester.pumpWidget(CatatkuApp(repo: repo));
        await settle();
        final shell = find.byType(Shell, skipOffstage: false);
        for (var i = 0; i < 5; i++) {
          where = 'tab $i';
          tester.state<ShellState>(shell).go(i);
          await stretch();
        }
        tester.state<ShellState>(shell).go(0);
        await settle();
        for (final e in surfaces.entries) {
          if (!surfaceReady(e.key, repo)) continue;
          where = e.key;
          e.value(tester.element(shell), repo).ignore();
          await settle();
          if (e.key == 'usaha') await stretch();
          Navigator.of(
            tester.element(shell),
            rootNavigator: true,
          ).popUntil((r) => r.isFirst);
          await settle();
        }
        await tester.pump(const Duration(seconds: 6));
      } finally {
        FlutterError.onError = old;
      }
      expect(breaks, isEmpty);
    });
  }
}
