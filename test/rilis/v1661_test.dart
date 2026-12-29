import 'package:catatku/core/theme.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' hide Finder;

import '../fixtures/surfaces.dart';

/// Tombol yang langsung di atas halaman punya alas di tema berlukisan, supaya
/// terbaca saat digulir melewati bunga.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  double contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
  }

  for (final (palette, theme, amoled, plate) in const [
    ('lukisan', 'dark', false, true),
    ('lukisan', 'light', false, true),
    ('lukisan', 'dark', true, false),
    ('jepang', 'dark', false, true),
    ('jepang', 'light', false, true),
  ]) {
    testWidgets('tombol di Dompet: $palette $theme, hitam pekat $amoled', (
      t,
    ) async {
      t.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = (await t.runAsync(
        () => Repository.open(
          () => newDatabaseFactoryMemory().openDatabase('v1661.db'),
        ),
      ))!;
      r.settings
        ..onboarded = true
        ..palette = palette
        ..theme = theme
        ..amoled = amoled;
      await t.pumpWidget(CatatkuApp(repo: r));
      Future<void> settle() async {
        for (var i = 0; i < 4; i++) {
          await t.pump(const Duration(milliseconds: 400));
        }
      }

      await settle();
      await t.tap(find.bySemanticsLabel(RegExp('^Dompet')).first);
      await settle();
      for (final label in ['Tambah dompet', 'Impor mutasi']) {
        final link = find.widgetWithText(
          LinkButton,
          label,
          skipOffstage: false,
        );
        await t.ensureVisible(link);
        await settle();
        final c = t.element(link).c;
        final material = t.widget<Material>(
          find.descendant(of: link, matching: find.byType(Material)).first,
        );
        if (plate) {
          expect(material.color, c.surface, reason: label);
          final text = t.renderObject<RenderParagraph>(
            find.descendant(of: link, matching: find.text(label)),
          );
          expect(
            contrast(text.text.style!.color!, c.surface),
            greaterThan(4.5),
            reason: label,
          );
        } else {
          expect(material.color?.a ?? 0, 0, reason: label);
        }
        expect(t.getSize(link).height, greaterThanOrEqualTo(48));
      }
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 10));
    });
  }
}
