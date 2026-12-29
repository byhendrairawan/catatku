import 'dart:convert';
import 'dart:io';

import 'package:animated_flip_counter/animated_flip_counter.dart';
import 'package:catatku/core/icons.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('setiap ikon punya emoji 3D', () {
    for (final k in appIcons.keys) {
      expect(File('assets/emoji/$k.webp').existsSync(), isTrue, reason: k);
    }
  });

  test('animasi Lottie bisa dibaca', () async {
    for (final n in ['coins', 'sparkle', 'twinkle']) {
      final bytes = File('assets/lottie/$n.json').readAsBytesSync();
      final c = await LottieComposition.fromBytes(bytes);
      expect(c.layers, isNotEmpty, reason: n);
      expect(c.duration, greaterThan(Duration.zero), reason: n);
      expect(jsonDecode(utf8.decode(bytes))['fr'], 60);
    }
  });

  test('berkas suara tersedia', () {
    for (final s in Sfx.values) {
      expect(File('assets/sfx/${s.file}').existsSync(), isTrue, reason: s.file);
    }
  });

  test('efek suara aktif secara bawaan dan bisa dimatikan', () {
    final s = Settings();
    expect(s.sounds, isTrue);
    s.sounds = false;
    expect(Settings.fromJson(s.toJson()).sounds, isFalse);
  });

  Future<void> pumpAmount(WidgetTester t, int v, String Function(int) f) =>
      t.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: AnimatedAmount(v, format: f),
        ),
      );

  testWidgets('angka bergulir untuk format rupiah, teks biasa untuk lainnya', (
    t,
  ) async {
    await pumpAmount(t, 1250000, (v) => 'Rp 1.250.000');
    expect(find.byType(AnimatedFlipCounter), findsOneWidget);
    expect(find.bySemanticsLabel('Rp 1.250.000'), findsOneWidget);

    await pumpAmount(t, -4500, (v) => '−Rp 4.500');
    expect(find.bySemanticsLabel('−Rp 4.500'), findsOneWidget);

    await pumpAmount(t, 1234567, (v) => '1234567');
    expect(find.bySemanticsLabel('1234567'), findsOneWidget);

    await pumpAmount(t, 1000, (v) => '••••');
    expect(find.byType(AnimatedFlipCounter), findsNothing);
    expect(find.text('••••'), findsOneWidget);
  });
}
