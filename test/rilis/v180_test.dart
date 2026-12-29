// Tiga tema (Lukisan kertas, Lukisan Jepang, dan sejak v1.81 Batik Jawa),
// masing-masing dengan paket ikonnya. SHOT_DIR=... menyimpan gambar layarnya.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/core/icon_paint.dart';
import 'package:catatku/core/icons.dart';
import 'package:catatku/core/look.dart';
import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/season.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/sheets/theme_picker.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:catatku/ui/widgets/live_cover.dart';
import 'package:catatku/ui/widgets/painting.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

import '../fixtures/surfaces.dart';
import '../fixtures/worst_case.dart';

final _box = GlobalKey();
final _dir = Platform.environment['SHOT_DIR'];

Future<void> _shot(WidgetTester t, String name, {double scale = 2}) async {
  if (_dir == null) return;
  // Lukisan dibaca dari berkas, di luar waktu semu tes.
  for (final e in find.byType(Image).evaluate().toList()) {
    await t.runAsync(() => precacheImage((e.widget as Image).image, e));
  }
  await t.pump(const Duration(milliseconds: 50));
  await t.runAsync(() async {
    final b = _box.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final i = await b.toImage(pixelRatio: scale);
    final d = await i.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

Widget _sheet(String palette, Brightness b, List<String> icons) {
  const colors = [
    0xFFE5484D, 0xFFF08C1E, 0xFFE3A008, 0xFF45B058, 0xFF12A39B, //
    0xFF2B7CE3, 0xFF7752E2, 0xFFCB45AF, 0xFF64748B,
  ];
  return RepaintBoundary(
    key: _box,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(b, palette: palette),
      home: Scaffold(
        body: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (i, k) in icons.indexed)
              PackIcon(k, color: colors[i % colors.length], size: 44),
            for (final k in ['home', 'pie', 'target', 'wallet', 'gear']) ...[
              ArtIcon(k, size: 26, line: true),
              ArtIcon(k, size: 34),
            ],
          ],
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  test('hanya tiga tema, dan tema lama menjadi bawaan', () {
    expect(palettes.map((p) => p.key), ['lukisan', 'jepang', 'jawa']);
    final s = Settings();
    expect(s.palette, 'lukisan');
    for (final (saved, now) in [
      ('emerald', 'lukisan'),
      ('senja', 'lukisan'),
      ('jepang', 'jepang'),
      ('jawa', 'jawa'),
      ('lukisan', 'lukisan'),
    ]) {
      s.palette = saved;
      expect(s.palette, now);
    }
    // Setiap kunci tema bisa disimpan dan dibaca lagi.
    for (final p in palettes) {
      s.palette = p.key;
      expect(s.palette, p.key);
    }
  });

  test('gambar khas paket ikon sama dengan berkas SVG sumbernya', () {
    for (final (pack, dir) in [
      (IconPack.kertas, 'assets/ikon-kertas'),
      (IconPack.jepang, 'assets/ikon-jepang'),
      (IconPack.jawa, 'assets/ikon-jawa'),
    ]) {
      final svg = {
        for (final f in Directory(dir).listSync())
          f.uri.pathSegments.last.split('.').first,
      };
      expect(svg.difference(pack.art.keys.toSet()), isEmpty);
      expect(pack.art.keys.toSet().difference(appIcons.keys.toSet()), isEmpty);
      expect(pack.colors.keys, containsAll('wgGOrlkbpnh'.split('')));
    }
  });

  test('ikon tiap paket utuh di bidangnya', () {
    for (final pack in IconPack.values) {
      for (final key in pack.art.keys) {
        Rect? all;
        for (final l in iconLayers(key, pack)) {
          for (final m in l.path.computeMetrics()) {
            for (var d = 0.0; d <= m.length; d += .5) {
              final p = m.getTangentForOffset(d)!.position;
              final r = (p & Size.zero).inflate(l.width / 2);
              all = all?.expandToInclude(r) ?? r;
            }
          }
        }
        final why = '${pack.name} $key $all';
        expect(all!.left, greaterThanOrEqualTo(-.5), reason: why);
        expect(all.top, greaterThanOrEqualTo(-.5), reason: why);
        expect(all.right, lessThanOrEqualTo(48.5), reason: why);
        expect(all.bottom, lessThanOrEqualTo(48.5), reason: why);
        expect(all.longestSide, greaterThan(30), reason: why);
      }
    }
  });

  testWidgets('ikon yang sama tampil berbeda di tiap tema', (t) async {
    t.view
      ..physicalSize = const Size(1000, 800)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final seen = <String>{};
    for (final p in palettes) {
      for (final b in Brightness.values) {
        await t.pumpWidget(_sheet(p.key, b, appIcons.keys.toList()));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await _shot(t, 'ikon-${p.key}-${b.name}', scale: 1.5);
        await t.runAsync(() async {
          final box =
              _box.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final i = await box.toImage();
          final d = (await i.toByteData())!;
          // Ikon pertama saja sudah cukup sebagai pembeda.
          seen.add(
            [
              for (var y = 2; y < 42; y += 3)
                for (var x = 2; x < 42; x += 3)
                  d.getUint32((y * i.width + x) * 4),
            ].join(','),
          );
        });
      }
    }
    expect(seen, hasLength(palettes.length * 2));
  });

  testWidgets('tulisan di sampul terbaca di atas lukisannya', (t) async {
    final bad = <String>[];
    double lum(int v) => Color(0xFF000000 | v).computeLuminance();
    t.view
      ..physicalSize = const Size(358, 300)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final p in palettes) {
      for (final b in Brightness.values) {
        final c = colorsFor(p.key, b);
        for (final art in {
          for (final part in DayPart.values) c.coverArtAt(part),
        }) {
          for (final vivid in [true, false]) {
            await t.pumpWidget(
              RepaintBoundary(
                key: _box,
                child: MaterialApp(
                  theme: buildTheme(b, palette: p.key),
                  home: Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                      width: 358,
                      height: 190,
                      child: CoverArt(art, vivid: vivid),
                    ),
                  ),
                ),
              ),
            );
            await t.runAsync(
              () => precacheImage(
                t.widget<Image>(find.byType(Image)).image,
                t.element(find.byType(Image)),
              ),
            );
            await t.pump();
            await t.runAsync(() async {
              final i =
                  await (_box.currentContext!.findRenderObject()!
                          as RenderRepaintBoundary)
                      .toImage();
              final d = (await i.toByteData())!;
              final k = <double>[
                for (var y = 30; y < 180; y += 3)
                  // Pemandangan utuh: tulisannya berhenti di 62% lebar.
                  for (var x = 16; x < (vivid ? 222 : 342); x += 3)
                    1.05 / (.05 + lum(d.getUint32((y * i.width + x) * 4) >> 8)),
              ]..sort();
              final low = k[k.length * 3 ~/ 100];
              if (low < 4.5) {
                bad.add('$art vivid $vivid ${low.toStringAsFixed(2)}');
              }
            });
          }
        }
      }
    }
    expect(bad, isEmpty);
  });

  for (final p in palettes) {
    testWidgets('semua tab dan pemilih tema: ${p.key}', (t) async {
      addTearDown(t.view.reset);
      addTearDown(() => LiveCover.clock = DateTime.now);
      LiveCover.clock = () => DateTime(2026, 12, 29, 17);
      final repo = (await t.runAsync(() async {
        final r = await Repository.open(
          () => newDatabaseFactoryMemory().openDatabase('v180.db'),
        );
        await applyFixture(r, FixtureState.demo);
        r.settings.palette = p.key;
        return r;
      }))!;
      Future<void> settle() async {
        for (var i = 0; i < 3; i++) {
          await t.pump(const Duration(milliseconds: 700));
        }
      }

      for (final (size, theme) in [
        (const Size(390, 844), 'light'),
        (const Size(390, 844), 'dark'),
        if (_dir != null) (const Size(1280, 860), 'light'),
        if (_dir != null) (const Size(1280, 860), 'dark'),
      ]) {
        t.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        repo.settings.theme = theme;
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(
          RepaintBoundary(
            key: _box,
            child: CatatkuApp(repo: repo),
          ),
        );
        await settle();
        final kind = size.width > 600 ? 'lebar' : 'hp';
        for (var i = 0; i < 5; i++) {
          t.state<ShellState>(find.byType(Shell, skipOffstage: false)).go(i);
          await settle();
          expect(t.takeException(), isNull);
          await _shot(t, '${p.key}-$kind-$theme-$i');
        }
        final shell = find.byType(Shell, skipOffstage: false);
        showPanel(t.element(shell), (_) => const PalettePicker()).ignore();
        await settle();
        await _shot(t, '${p.key}-$kind-$theme-pilih');
        for (final x in palettes) {
          expect(find.text(x.label), findsWidgets);
        }
        Navigator.of(t.element(find.byType(PalettePicker))).pop();
        await settle();
      }
      expect(AppScope.maybeRepo(t.element(find.byType(Shell))), same(repo));
      await t.pump(const Duration(seconds: 6));
    });
  }
}
