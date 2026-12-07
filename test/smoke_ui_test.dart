import 'package:catatku/core/theme.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/shell.dart';

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sembast/sembast_memory.dart';

Future<Repository> _repo() =>
    Repository.open(() => newDatabaseFactoryMemory().openDatabase('t.db'));

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    // Font asli supaya uji luapan tata letak sesuai tampilan nyata.
    Future<void> load(String family, List<String> files) async {
      final l = FontLoader(family);
      for (final f in files) {
        final b = File('assets/fonts/$f').readAsBytesSync();
        l.addFont(Future.value(ByteData.sublistView(b)));
      }
      await l.load();
    }

    await load('PlusJakartaSans', [
      for (final w in [400, 500, 600, 700, 800]) 'PlusJakartaSans-$w.ttf',
    ]);
    for (final f in ['Regular', 'Bold', 'Fill', 'Duotone']) {
      await load('Phosphor$f', ['Phosphor$f.ttf']);
    }
  });

  for (final size in [const Size(390, 844), const Size(1366, 900)]) {
    for (final pal in palettes.map((p) => p.key)) {
      for (final theme in ['light', 'dark']) {
        testWidgets('smoke $size $pal $theme', (t) async {
          t.view.physicalSize = size;
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          final r = await t.runAsync(_repo);
          r!.settings.palette = pal;
          r.settings.theme = theme;
          await t.pumpWidget(CatatkuApp(repo: r));
          await t.pump(const Duration(seconds: 1));
          // onboarding
          expect(find.text('Halo, aku Cipi!'), findsOneWidget);
          await t.tap(find.text('Lewati'));
          await t.pump(const Duration(seconds: 1));
          for (final tab in [1, 2, 3, 4, 0]) {
            t.state<ShellState>(find.byType(Shell)).go(tab);
            await t.pump(const Duration(seconds: 1));
            await t.pump(const Duration(seconds: 1));
          }
        });
      }
    }
  }
}
