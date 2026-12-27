// v1.63: tema Lukisan. Jadi bawaan, terpasang sekali untuk pengguna lama, dan
// teks yang langsung di atas lukisannya terbaca.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/core/look.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

double _contrast(double x, double y) =>
    x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  test('bawaan, dan terpasang sekali untuk pengguna lama', () async {
    final f = newDatabaseFactoryMemory();
    Future<Repository> open() => Repository.open(() => f.openDatabase('a.db'));
    var r = await open();
    expect(r.settings.palette, 'lukisan');
    // Pengguna versi sebelumnya yang memilih tema lain.
    r.settings.palette = 'senja';
    r.settings.extra.remove('look163');
    await r.saveSettings();
    r = await open();
    expect(r.settings.palette, 'lukisan');
    // Pilihan sesudah itu tidak disentuh lagi.
    r.settings.palette = 'emerald';
    await r.saveSettings();
    r = await open();
    expect(r.settings.palette, 'emerald');
  });

  test('latar hitam pekat tidak memakai lukisan halaman', () {
    final c = colorsFor('lukisan', Brightness.dark, amoled: true);
    expect(c.pageArt(wide: false), isNull);
    expect(c.coverArt, isNotNull);
    expect(colorsFor('emerald', Brightness.dark).coverArt, isNull);
  });

  testWidgets('teks di atas lukisan halaman terbaca di semua tab', (t) async {
    final bad = <String>[];
    for (final b in Brightness.values) {
      for (final wide in [false, true]) {
        final file = colorsFor('lukisan', b).pageArt(wide: wide)!;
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
          final c = colorsFor('lukisan', b, tab: tab);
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
