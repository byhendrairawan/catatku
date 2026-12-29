import 'dart:async';

import 'package:catatku/core/theme.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/sheets/feature_hub.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/paper_folder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' hide Finder;

import '../fixtures/surfaces.dart';

/// Map kertas di Semua fitur.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  const names = [
    'Catat',
    'Rencanakan',
    'Lihat hasilnya',
    'Harta dan kewajiban',
  ];

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 400));
    }
  }

  Future<Repository> open(WidgetTester t, Size size, {double text = 1}) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final r = (await t.runAsync(
      () => Repository.open(
        () => newDatabaseFactoryMemory().openDatabase('v165.db'),
      ),
    ))!;
    r.settings.onboarded = true;
    await t.pumpWidget(CatatkuApp(repo: r));
    await settle(t);
    unawaited(openFeatures(t.element(find.byType(Shell))));
    await settle(t);
    return r;
  }

  Finder folder(String name) =>
      find.byWidgetPredicate((w) => w is PaperFolder && w.name == name);

  for (final (size, text) in const [
    (Size(320, 640), 1.0),
    (Size(320, 640), 1.6),
    (Size(390, 844), 1.0),
    (Size(390, 844), 1.6),
    (Size(844, 390), 1.0),
    (Size(1180, 720), 1.0),
  ]) {
    testWidgets('tiap map menampilkan isinya: $size, huruf x$text', (t) async {
      await open(t, size, text: text);
      expect(find.byType(FolderContents), findsNothing);
      for (final name in names) {
        await t.ensureVisible(folder(name));
        await settle(t);
        await t.tap(folder(name));
        await settle(t);
        // Satu map terbuka pada satu waktu.
        expect(find.byType(FolderContents), findsOneWidget);
        expect(t.widget<PaperFolder>(folder(name)).open, isTrue);
        expect(t.takeException(), isNull);
        final note = t.widget<PaperFolder>(folder(name)).note;
        final tools = find.descendant(
          of: find.byType(FolderContents),
          matching: find.byType(Text),
        );
        expect(note, '${tools.evaluate().length} alat');
        // Isi yang baru dibuka terlihat tanpa digulir sendiri.
        expect(tools.first.hitTestable(), findsOneWidget, reason: name);
      }
      await t.ensureVisible(folder(names.last));
      await settle(t);
      await t.tap(folder(names.last));
      await settle(t);
      expect(find.byType(FolderContents), findsNothing);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 10));
    });
  }

  testWidgets('mencari menampilkan alat tanpa membuka map', (t) async {
    await open(t, const Size(390, 844));
    await t.enterText(find.byType(TextField).last, 'pajak');
    await settle(t);
    expect(find.byType(PaperFolder), findsNothing);
    expect(find.text('Rekap SPT').hitTestable(), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '');
    await settle(t);
    expect(find.byType(PaperFolder), findsNWidgets(4));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });

  test('teks putih terbaca di sampul map pada semua tema', () {
    for (final p in palettes) {
      for (final color in [p.light.brand, ...p.tabs]) {
        for (final dark in [false, true]) {
          final front = PaperFolder.frontOf(color, dark: dark);
          expect(
            1.05 / (front.computeLuminance() + .05),
            greaterThanOrEqualTo(4.5),
            reason: '${p.key} $color gelap: $dark',
          );
        }
      }
    }
  });
}
