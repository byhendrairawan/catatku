// Karakter tema: tiap tema berbeda bentuk, huruf, dan latarnya di semua tab,
// dan semua teks tetap terbaca.
import 'dart:io';

import 'package:catatku/core/look.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/screens/settings_screen.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

import 'fixtures/surfaces.dart';
import 'fixtures/worst_case.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  test('tiap tema punya huruf, jilid, latar, sudut, dan nada sendiri', () {
    final looks = [for (final p in palettes) p.light.look];
    for (final of in <Object Function(Look)>[
      (l) => l.binding,
      (l) => l.scene,
      (l) => l.card,
      (l) => l.cover,
    ]) {
      expect(looks.map(of).toSet(), hasLength(palettes.length));
    }
    // Zamrud dan Lukisan sama-sama memakai huruf isi untuk judulnya.
    expect(looks.map((l) => l.font).toSet(), hasLength(palettes.length - 1));
    expect(palettes.map((p) => p.light.bg).toSet(), hasLength(palettes.length));
    for (final p in palettes) {
      expect(p.dark.look, same(p.light.look), reason: p.key);
    }
  });

  test('huruf judul terdaftar, ada berkasnya, dan tercatat lisensinya', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final notice = File('NOTICE.md').readAsStringSync();
    for (final p in palettes) {
      final f = p.light.look.font;
      if (f == kFont) continue;
      expect(File('assets/fonts/$f.ttf').existsSync(), isTrue, reason: f);
      expect(pubspec, contains('family: $f'));
      expect(notice, contains(f));
    }
  });

  test('teks terbaca di semua tema, tab, dan navigasi', () {
    final bad = <String>[];
    for (final p in palettes) {
      for (final b in Brightness.values) {
        for (final amoled in [false, true]) {
          for (var tab = 0; tab < 4; tab++) {
            final why = '${p.key} $b amoled:$amoled tab $tab';
            final c = colorsFor(p.key, b, amoled: amoled, tab: tab);
            final dock = buildTheme(
              b,
              palette: p.key,
              amoled: amoled,
              tab: tab,
              dock: true,
            ).extension<AppColors>()!;
            for (final (fg, bg) in [
              (c.brand, c.surface),
              (c.brand, c.bg),
              (c.onBrand, c.brand),
              (c.ink, c.brandSoft),
              (c.mute, c.soft),
              (c.expense, c.bg),
              (c.income, c.bg),
              (c.gold, c.bg),
              (dock.ink, dock.surface),
              (dock.mute, dock.surface),
              (dock.brand, dock.surface),
              // Sampul polos dan di atas gambar khasnya.
              // Gambar malam hanya titik kecil, bukan bidang di balik teks.
              for (final h in c.hero) ...[
                (Colors.white, h),
                if (c.look.scene != Scene.night)
                  (Colors.white, Color.alphaBlend(c.look.sceneTint, h)),
              ],
            ]) {
              final k = _contrast(fg, bg);
              if (k < 4.5) bad.add('$why $fg di $bg: $k');
            }
          }
        }
      }
    }
    expect(bad, isEmpty);
  });

  testWidgets('memilih tema mengubah kartu di semua tab', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final repo = (await t.runAsync(() async {
      final r = await Repository.open(
        () => newDatabaseFactoryMemory().openDatabase('v153.db'),
      );
      await applyFixture(r, FixtureState.demo);
      return r;
    }))!;
    await t.pumpWidget(CatatkuApp(repo: repo));
    Future<void> settle() async {
      for (var i = 0; i < 3; i++) {
        await t.pump(const Duration(milliseconds: 700));
      }
    }

    final shell = find.byType(Shell, skipOffstage: false);
    showPanel(t.element(shell), (_) => const PalettePicker()).ignore();
    await settle();
    await t.tap(find.text('Senja'));
    await settle();
    expect(repo.settings.palette, 'senja');
    Navigator.of(t.element(find.byType(PalettePicker))).pop();
    await settle();
    final brands = <Color>{};
    for (var i = 0; i < 4; i++) {
      t.state<ShellState>(shell).go(i);
      await settle();
      final c = t.element(find.byType(AppCard).first).c;
      expect(c.look, same(senjaLook), reason: 'tab $i');
      brands.add(c.brand);
    }
    expect(brands, hasLength(4));

    // Tanpa warna tiap tab: satu warna, bentuk tetap milik tema.
    repo.settings.tabColors = false;
    await t.runAsync(repo.saveSettings);
    await settle();
    final c = t.element(find.byType(AppCard).first).c;
    expect(c.brand, paletteOf('senja').light.brand);
    await t.pump(const Duration(seconds: 6));
  });
}
