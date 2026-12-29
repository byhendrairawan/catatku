import 'dart:io';

import 'package:catatku/core/format.dart';
import 'package:catatku/core/icon_paint.dart';
import 'package:catatku/core/icons.dart';
import 'package:catatku/core/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('tiap ikon tergambar utuh di bidang 48 x 48', () {
    for (final key in appIcons.keys) {
      // Diukur dari titik di sepanjang garis: getBounds ikut menghitung titik
      // kendali lengkungan yang tidak tergambar.
      Rect? all;
      for (final l in iconLayers(key)) {
        for (final m in l.path.computeMetrics()) {
          for (var d = 0.0; d <= m.length; d += .5) {
            final p = m.getTangentForOffset(d)!.position;
            final r = (p & Size.zero).inflate(l.width / 2);
            all = all?.expandToInclude(r) ?? r;
          }
        }
      }
      expect(all!.left, greaterThanOrEqualTo(-.5), reason: key);
      expect(all.top, greaterThanOrEqualTo(-.5), reason: key);
      expect(all.right, lessThanOrEqualTo(48.5), reason: key);
      expect(all.bottom, lessThanOrEqualTo(48.5), reason: key);
      expect(all.longestSide, greaterThan(30), reason: key);
    }
  });

  test('gambar ikon sama dengan berkas SVG sumbernya', () {
    final svg = {
      for (final f in Directory('assets/ikon').listSync())
        f.uri.pathSegments.last.split('.').first,
    };
    // Empat kunci lama memakai gambar ikon lain.
    expect(appIcons.keys.toSet().difference(svg), {
      'shop',
      'quick',
      'credit',
      'camera2',
    });
    expect(svg.difference(appIcons.keys.toSet()), isEmpty);
  });

  test('aksen tidak hilang di atas kotak sewarna', () {
    for (final dark in [false, true]) {
      for (var hue = 0; hue < 360; hue += 10) {
        final tile = iconTileColor(
          HSLColor.fromAHSL(1, hue.toDouble(), .8, .5).toColor().toARGB32(),
          IconPack.kertas,
          dark: dark,
        );
        for (final slot in ['g', 'r', 'l', 'O']) {
          final a = iconSlotColor(slot, tile);
          final d =
              (a.r - tile.r).abs() +
              (a.g - tile.g).abs() +
              (a.b - tile.b).abs();
          expect(d, greaterThan(.35), reason: '$slot di rona $hue $dark');
        }
      }
    }
  });

  test('teks putih terbaca di sampul semua tema', () {
    for (final p in palettes) {
      for (final c in [p.light, p.dark]) {
        for (final h in c.hero) {
          final ratio = 1.05 / (h.computeLuminance() + .05);
          expect(ratio, greaterThanOrEqualTo(4.5), reason: '${p.key} $h');
        }
      }
    }
  });

  test('tiap tab punya warna yang berbeda di semua tema', () {
    for (final p in palettes) {
      for (final b in Brightness.values) {
        final brand = [
          for (var i = 0; i < 4; i++) colorsFor(p.key, b, tab: i).brand,
        ];
        for (var i = 0; i < 4; i++) {
          for (var j = 0; j < i; j++) {
            expect(
              colorDistance(brand[i], brand[j]),
              greaterThan(.08),
              reason: '${p.key} $b tab $i dan $j',
            );
          }
        }
        expect(colorsFor(p.key, b, tab: 4).brand, colorsFor(p.key, b).brand);
      }
    }
  });

  test('persen dan jumlah memakai koma desimal', () {
    expect(fmtPercent(.967), '96,7%');
    expect(fmtPercent(1), '100,0%');
    expect(fmtQty(3), '3');
    expect(fmtQty(-12.5), '-12,5');
    expect(fmtQty(1.25), '1,25');
  });

  test('teks label berwarna selalu berkontras minimal 4,5:1', () {
    for (final dark in [false, true]) {
      final surface = colorsFor(
        'lukisan',
        dark ? Brightness.dark : Brightness.light,
      ).surface;
      for (var hue = 0; hue < 360; hue += 15) {
        final c = toneOf(
          HSLColor.fromAHSL(1, hue.toDouble(), .7, .5).toColor().toARGB32(),
          dark: dark,
        );
        final bg = Color.alphaBlend(c.withValues(alpha: .12), surface);
        final x = readableOn(c, bg, dark: dark).computeLuminance();
        final y = bg.computeLuminance();
        final ratio = x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
        expect(ratio, greaterThanOrEqualTo(4.5), reason: 'rona $hue');
      }
    }
  });
}
