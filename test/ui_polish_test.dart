import 'dart:io';

import 'package:catatku/core/presets.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + .05) / (lo + .05);
}

void main() {
  test('lencana bank/e-wallet dikenali dari nama akun', () {
    expect(bankMarkOf('BCA')?.key, 'BCA');
    expect(bankMarkOf('bca tabungan')?.key, 'BCA');
    expect(bankMarkOf('Rekening BRI')?.key, 'BRI');
    expect(bankMarkOf('GoPayLater')?.key, 'GoPayLater');
    expect(bankMarkOf('GoPay')?.key, 'GoPay');
    expect(bankMarkOf('Sea Bank')?.key, 'SeaBank');
    expect(bankMarkOf('seabank')?.key, 'SeaBank');
    expect(bankMarkOf('Super Bank')?.key, 'Superbank');
    expect(bankMarkOf('Shopee Pay')?.key, 'ShopeePay');
    expect(bankMarkOf('Danamon')?.key, 'Danamon');
    expect(bankMarkOf('Bank Jago')?.key, 'Bank Jago');
    expect(bankMarkOf('Jagoan'), isNull);
    expect(bankMarkOf('Brian'), isNull);
    expect(bankMarkOf('Dompet harian'), isNull);
    expect(bankMarkOf('Abcabc'), isNull);
    expect(bankMarkOf(''), isNull);
  });

  test('setiap logo bank ada berkasnya dan setiap preset punya warna', () {
    for (final m in bankMarks) {
      expect(accountPresets.any((p) => p.$1 == m.key), isTrue, reason: m.key);
      final a = m.asset;
      if (a != null) expect(File(a).existsSync(), isTrue, reason: a);
    }
  });

  test('setiap tema warna: warna merek lolos kontras AA di kartu', () {
    for (final p in palettes) {
      for (final b in Brightness.values) {
        for (final amoled in [false, true]) {
          final c = colorsFor(p.key, b, amoled: amoled);
          expect(
            _contrast(c.brand, c.surface),
            greaterThanOrEqualTo(4.5),
            reason: '${p.key} $b',
          );
          expect(_contrast(c.onBrand, c.brand), greaterThanOrEqualTo(4.5));
          expect(_contrast(c.ink, c.bg), greaterThanOrEqualTo(7));
          // teks putih di kartu bergradasi
          expect(_contrast(Colors.white, c.hero[1]), greaterThanOrEqualTo(4.5));
          // Teks kecil (keterangan, status) terbaca di latar dan kartu.
          for (final (n, fg) in [
            ('mute', c.mute),
            ('faint', c.faint),
            ('gold', c.gold),
            ('expense', c.expense),
            ('income', c.income),
          ]) {
            for (final bg in [c.bg, c.surface]) {
              expect(
                _contrast(fg, bg),
                greaterThanOrEqualTo(4.5),
                reason: '${p.key} $b $amoled $n',
              );
            }
          }
        }
      }
      buildTheme(Brightness.light, palette: p.key);
      buildTheme(Brightness.dark, palette: p.key, amoled: true);
    }
    expect(
      colorsFor('pastel', Brightness.dark, amoled: true).bg,
      const Color(0xFF000000),
    );
    expect(paletteOf('tidak-ada').key, palettes.first.key);
  });

  testWidgets('logo dan maskot tergambar di semua suasana', (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: Wrap(
            children: [
              const BrandMark(size: 48),
              const BrandMark(size: 16),
              for (final m in Mood.values) Mascot(mood: m, size: 64),
              const Sparkline(values: [0, 3, 1, 5, 2, 8, 4]),
            ],
          ),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(Mascot), findsNWidgets(Mood.values.length));
    expect(t.takeException(), isNull);
  });
}
