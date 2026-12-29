// Tampilan: warna kartu dompet dan grafik tetap terbaca, dan bentuk khas
// (kartu dompet, sampul buku, kertas struk) muncul di tempatnya.
import 'package:catatku/core/presets.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/seed.dart' show palette;
import 'package:catatku/data/models.dart';
import 'package:catatku/ui/widgets/money_card.dart';
import 'package:catatku/ui/widgets/paper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

void main() {
  test('teks putih terbaca di semua warna kartu dompet', () {
    final all = [
      ...palette,
      for (final m in bankMarks) m.color,
      0xFFFFFFFF,
      0xFFFFFF00,
      0xFF000000,
    ];
    for (final c in all) {
      for (final dark in [true, false]) {
        for (final x in moneyCardColors(c, dark: dark)) {
          expect(_contrast(x, Colors.white), greaterThan(4.5), reason: '$c');
        }
      }
    }
  });

  test('warna grafik pengeluaran terbaca di kartu semua tema', () {
    for (final p in palettes) {
      for (final c in [p.light, p.dark]) {
        expect(_contrast(c.spend, c.surface), greaterThan(4.5), reason: p.key);
        for (final t in [c.ink, c.mute, c.faint]) {
          expect(_contrast(t, c.bg), greaterThan(4.5), reason: p.key);
          expect(_contrast(t, c.soft), greaterThan(4.5), reason: p.key);
        }
      }
    }
  });

  testWidgets('kartu dompet: utang diberi keterangan, logo bank dipakai', (
    t,
  ) async {
    var taps = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: SizedBox(
            width: 170,
            child: Column(
              children: [
                MoneyCard(
                  account: Account(
                    id: 'k',
                    name: 'BCA Kartu',

                    type: AccountType.liability,
                  ),
                  balance: -50000,
                  onTap: () => taps++,
                ),
                const DashedRule(),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.textContaining('50.000 terpakai'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    await t.tap(find.byType(MoneyCard));
    expect(taps, 1);
  });
}
