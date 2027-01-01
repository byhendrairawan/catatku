// Versi 1.96: panduan fitur dan glosarium.
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/feature_guide.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/sheets/feature_hub.dart';
import 'package:catatku/ui/sheets/guide_sheet.dart';
import 'package:catatku/ui/sheets/watch_sheet.dart';
import 'package:catatku/ui/shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

import '../fixtures/surfaces.dart';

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
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  group('isi panduan', () {
    test('setiap alat di Semua fitur punya panduan', () {
      for (final simple in [false, true]) {
        for (final (group, tools) in featureGroups(simple: simple)) {
          for (final t in tools) {
            final g = guideFor(t.$1);
            expect(g, isNotNull, reason: t.$1);
            expect(g!.group, group, reason: t.$1);
          }
        }
      }
    });

    test('nama unik, isinya lengkap, dan kelompoknya dikenal', () {
      final names = [for (final g in featureGuide) g.name];
      expect(names.toSet().length, names.length);
      final titles = [for (final g in featureGuide) ...g.titles];
      expect(titles.toSet().length, titles.length);
      expect(titles.toSet().intersection(names.toSet()), isEmpty);
      for (final g in featureGuide) {
        expect(guideGroups, contains(g.group), reason: g.name);
        expect(g.what.length, greaterThan(20), reason: g.name);
        expect(g.what, endsWith('.'), reason: g.name);
        for (final s in g.steps) {
          expect(s, endsWith('.'), reason: '${g.name}: $s');
        }
      }
      for (final t in glossary) {
        expect(t.meaning, endsWith('.'), reason: t.term);
      }
    });

    test('cari fitur dan istilah', () {
      expect(guideFor('peringatan BELANJA')?.name, 'Peringatan belanja');
      expect(guideFor('Target tabungan')?.name, 'Target');
      expect(guideFor('Tidak ada'), isNull);
      expect(searchGuide('struk').map((g) => g.name), contains('Scan struk'));
      expect(searchGuide('zzz'), isEmpty);
      expect(searchGlossary('kantong').single.term, 'Kantong');
      final all = searchGlossary('');
      expect(all.length, glossary.length);
      expect([
        for (final t in all) t.term,
      ], [for (final t in all) t.term]..sort());
    });
  });

  testWidgets('panduan: cari, buka rincian, lalu buka fiturnya', (t) async {
    t.view.physicalSize = const Size(400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final r = (await t.runAsync(_repo))!;
    await t.pumpWidget(CatatkuApp(repo: r));
    await t.pump(const Duration(seconds: 2));
    final c = t.element(find.byType(Shell));
    openGuide(c).ignore();
    await _settle(t);
    expect(find.text('Panduan & glosarium'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'peringatan');
    await _settle(t);
    await t.tap(find.text('Peringatan belanja'));
    await _settle(t);
    expect(find.text('Cara pakai'), findsOneWidget);
    await t.tap(find.text('Buka Peringatan belanja'));
    await _settle(t);
    expect(find.byType(WatchSheet), findsOneWidget);
    expect(find.byType(GuideSheet), findsNothing);

    // Tombol Cara pakai di judul lembarnya membuka panduan fitur itu saja.
    await t.tap(find.byTooltip('Cara pakai'));
    await _settle(t);
    expect(find.byType(GuideSheet), findsOneWidget);
    expect(find.text('Lihat panduan semua fitur'), findsOneWidget);
    expect(find.text('Buka Peringatan belanja'), findsNothing);
    await t.tap(find.text('Lihat panduan semua fitur'));
    await _settle(t);
    expect(find.text('Dasar aplikasi'), findsOneWidget);

    // Istilah.
    await t.tap(find.text('Istilah'));
    await _settle(t);
    await t.enterText(find.byType(TextField), 'nisab');
    await _settle(t);
    expect(find.text('Nisab'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    expect(t.takeException(), isNull);
  });

  testWidgets('Semua fitur membuka panduan', (t) async {
    t.view.physicalSize = const Size(400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final r = (await t.runAsync(_repo))!;
    await t.pumpWidget(CatatkuApp(repo: r));
    await t.pump(const Duration(seconds: 2));
    openFeatures(t.element(find.byType(Shell))).ignore();
    await _settle(t);
    await t.tap(find.byTooltip('Panduan & glosarium'));
    await _settle(t);
    expect(find.byType(GuideSheet), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });
}
