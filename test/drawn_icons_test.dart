import 'package:catatku/core/drawn_icons.dart';
import 'package:catatku/core/format.dart';
import 'package:catatku/core/icons.dart';
import 'package:catatku/core/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('ikon buatan sendiri tergambar di dalam bidang 256 x 256', () {
    final own = {
      for (final e in appIcons.entries)
        if (e.value case final DrawnIcon d) e.key: d,
    };
    expect(own, hasLength(8));
    for (final e in own.entries) {
      final fill = Path(), line = Path();
      e.value.draw(fill, line);
      // Diukur dari titik di sepanjang garis: getBounds ikut menghitung titik
      // kendali lengkungan yang tidak tergambar.
      final points = [
        for (final m in line.computeMetrics())
          for (var d = 0.0; d <= m.length; d += 2)
            m.getTangentForOffset(d)!.position,
      ];
      final b = points
          .map((p) => p & Size.zero)
          .reduce((a, b) => a.expandToInclude(b))
          .inflate(8);
      expect(b.left, greaterThanOrEqualTo(8), reason: e.key);
      expect(b.top, greaterThanOrEqualTo(8), reason: e.key);
      expect(b.right, lessThanOrEqualTo(248), reason: e.key);
      expect(b.bottom, lessThanOrEqualTo(248), reason: e.key);
      expect(b.longestSide, greaterThan(180), reason: e.key);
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
        'emerald',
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
