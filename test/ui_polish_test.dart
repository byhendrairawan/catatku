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
    expect(bankMarkOf('BCA')?.$1, 'BCA');
    expect(bankMarkOf('bca tabungan')?.$1, 'BCA');
    expect(bankMarkOf('Rekening BRI')?.$1, 'BRI');
    expect(bankMarkOf('GoPayLater')?.$1, 'GPL');
    expect(bankMarkOf('GoPay')?.$1, 'Go');
    expect(bankMarkOf('Dompet harian'), isNull);
    expect(bankMarkOf('Abcabc'), isNull);
    expect(bankMarkOf(''), isNull);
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
        }
      }
      buildTheme(Brightness.light, palette: p.key);
      buildTheme(Brightness.dark, palette: p.key, amoled: true);
    }
    expect(
      colorsFor('pastel', Brightness.dark, amoled: true).bg,
      const Color(0xFF000000),
    );
    expect(paletteOf('tidak-ada').key, 'emerald');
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
