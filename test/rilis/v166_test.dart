import 'package:catatku/core/look.dart';
import 'package:catatku/core/presets.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/seed.dart' show palette;
import 'package:catatku/ui/widgets/card_scene.dart';
import 'package:catatku/ui/widgets/money_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../fixtures/surfaces.dart';

/// Kartu dompet bergambar pemandangan kecil.
void main() {
  setUpAll(loadAppFonts);

  Future<void> show(
    WidgetTester t, {
    required String name,
    required String kind,
    double width = 173,
    double text = 1,
    int balance = 12620330,
    int variant = 1,
    String theme = 'lukisan',
  }) => t.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark, palette: theme),
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(text)),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: MoneyCard(
                account: Account(id: 'a', name: name)..kind = kind,
                balance: balance,
                variant: variant,
                onTap: () {},
              ),
            ),
          ),
        ),
      ),
    ),
  );

  CardScenePainter scene(WidgetTester t) =>
      t
              .widget<CustomPaint>(
                find.byWidgetPredicate(
                  (w) => w is CustomPaint && w.painter is CardScenePainter,
                ),
              )
              .painter!
          as CardScenePainter;

  test('teks terbaca di bukit terdepan untuk semua warna dompet', () {
    for (final color in [...palette, for (final m in bankMarks) m.color]) {
      for (final dark in [true, false]) {
        for (final style in CardStyle.values) {
          final ground = CardScenePainter.groundOf(
            moneyCardColors(color, dark: dark),
            style,
          );
          // Nama ditulis putih 90%.
          final name = Color.alphaBlend(const Color(0xE6FFFFFF), ground);
          expect(
            (name.computeLuminance() + .05) / (ground.computeLuminance() + .05),
            greaterThan(4.5),
            reason: '$color gelap: $dark $style',
          );
        }
      }
    }
  });

  for (final width in [130.0, 173.0, 241.0]) {
    for (final text in [1.0, 1.6, 2.0]) {
      testWidgets('teks tetap di tempatnya: lebar $width, huruf x$text', (
        t,
      ) async {
        for (final k in accountKinds) {
          await show(
            t,
            name: 'Tabungan bersama untuk rumah pertama',
            kind: k.key,
            width: width,
            text: text,
            balance: -1250000000,
          );
          expect(t.takeException(), isNull);
          final card = t.getRect(find.byType(MoneyCard));
          final painter = scene(t);
          // Nama dan saldo seluruhnya di atas bukit terdepan.
          expect(
            t.getRect(find.textContaining('Tabungan')).top,
            greaterThanOrEqualTo(card.bottom - painter.ground),
          );
          // Matahari tidak pernah di belakang tulisan jenis.
          final label = t.renderObject<RenderBox>(find.text(k.label));
          if (painter.sun) {
            final end =
                t.getTopLeft(find.text(k.label)).dx +
                label.getMaxIntrinsicWidth(double.infinity);
            expect(
              end,
              lessThanOrEqualTo(card.right - CardScenePainter.sunSpace + .5),
            );
          }
        }
      });
    }
  }

  testWidgets('di HP biasa jenis umum tampil bersama matahari', (t) async {
    for (final kind in ['cash', 'bank', 'ewallet', 'emoney']) {
      await show(t, name: 'BCA', kind: kind);
      expect(scene(t).sun, isTrue, reason: kind);
    }
    await show(t, name: 'BCA', kind: 'credit');
    expect(scene(t).sun, isFalse);
  });

  testWidgets('gambar kartu mengikuti tema', (t) async {
    for (final p in palettes) {
      await show(t, name: 'BCA', kind: 'bank', theme: p.key);
      await t.pumpAndSettle();
      expect(scene(t).style, p.light.look.style, reason: p.key);
    }
    expect({for (final p in palettes) p.light.look.style}, hasLength(3));
  });
}
