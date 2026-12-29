// Teks yang langsung di atas lukisan halaman terbaca di kedua tema.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/core/look.dart';
import 'package:catatku/core/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(double x, double y) =>
    x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);

void main() {
  test('latar hitam pekat tidak memakai lukisan halaman', () {
    final c = colorsFor('lukisan', Brightness.dark, amoled: true);
    expect(c.pageArt(wide: false), isNull);
  });

  testWidgets('teks di atas lukisan halaman terbaca di semua tab', (t) async {
    final bad = <String>[];
    for (final (key, b) in [
      for (final p in palettes)
        for (final b in Brightness.values) (p.key, b),
    ]) {
      for (final wide in [false, true]) {
        final file = colorsFor(key, b).pageArt(wide: wide)!;
        final (w, h, px) = (await t.runAsync(() async {
          final codec = await ui.instantiateImageCodec(
            File(file).readAsBytesSync(),
          );
          final i = (await codec.getNextFrame()).image;
          return (i.width, i.height, (await i.toByteData())!);
        }))!;
        // Dari judul (di bawah bar status) sampai navigasi bawah; tepi kiri
        // dan kanan 16 px tidak pernah berisi teks.
        final s = wide ? w / 1280 : w / 390;
        final left = ((wide ? 136 : 16) * s).round();
        final right = w - ((wide ? 28 : 16) * s).round();
        final top = ((wide ? 24 : 60) * s).round();
        final bottom = h - ((wide ? 90 : 130) * s).round();
        final lum = <double>[];
        for (var y = top; y < bottom; y += 7) {
          for (var x = left; x < right; x += 7) {
            final o = (y * w + x) * 4;
            lum.add(
              Color.fromARGB(
                255,
                px.getUint8(o),
                px.getUint8(o + 1),
                px.getUint8(o + 2),
              ).computeLuminance(),
            );
          }
        }
        for (var tab = 0; tab < 4; tab++) {
          final c = colorsFor(key, b, tab: tab);
          for (final (n, fg) in [
            ('ink', c.ink),
            ('mute', c.mute),
            ('brand', c.brand),
          ]) {
            final l = fg.computeLuminance();
            final k = [for (final x in lum) _contrast(l, x)]..sort();
            // Persentil 3: garis tipis di balik huruf tidak mengganggu.
            final low = k[k.length * 3 ~/ 100];
            if (low < 4.5) {
              bad.add('$file tab $tab $n ${low.toStringAsFixed(2)}');
            }
          }
        }
      }
    }
    expect(bad, isEmpty);
  });
}
