import 'package:catatku/core/format.dart';
import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('angka ringkas: tanda minus tetap ada dan pembulatan naik satuan', () {
    final m = Money(Settings());
    expect(m.short(-25000), '−25rb');
    expect(m.short(999600), '1jt');
    expect(m.short(999400), '999rb');
    expect(m.short(1500000), '1,5jt');
    expect(m.short(-2000000), '−2jt');
    expect(m.short(999960000), '1M');
    expect(m.short(10000000), '10jt');
    expect(m.short(500), '500');
  });

  testWidgets('sorotan donat mengikuti kategori, bukan urutan irisan', (
    t,
  ) async {
    final repo = Repository(null);
    Widget app(List<Slice> s) => AppScope(
      repo: repo,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: Center(child: Donut(slices: s, size: 200)),
        ),
      ),
    );
    await t.pumpWidget(
      app([
        Slice('Makan', 70, 0xFFF76707, id: 'makan'),
        Slice('Ongkos', 30, 0xFF1C7ED6, id: 'ongkos'),
      ]),
    );
    // Ketuk irisan pertama (Makan) di sisi kanan atas cincin.
    final c = t.getCenter(find.byType(Donut));
    await t.tapAt(c + const Offset(60, -50));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Makan'), findsOneWidget);
    // Periode lain: urutan berubah, Makan sekarang irisan kedua.
    await t.pumpWidget(
      app([
        Slice('Ongkos', 80, 0xFF1C7ED6, id: 'ongkos'),
        Slice('Makan', 20, 0xFFF76707, id: 'makan'),
      ]),
    );
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Makan'), findsOneWidget);
    expect(find.text('Ongkos'), findsNothing);
    // Kategori terpilih tidak ada lagi: sorotan hilang.
    await t.pumpWidget(app([Slice('Ongkos', 80, 0xFF1C7ED6, id: 'ongkos')]));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Ongkos'), findsNothing);
  });
}
