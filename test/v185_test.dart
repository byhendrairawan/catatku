// v1.85: ikon disimpan sebagai gambar, kartu di kisi tidak ditata ulang tanpa
// perlu, dan bunga yang dicatat lebih awal tidak terhitung dua kali.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:catatku/core/icon_paint.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/domain/invest_income.dart';
import 'package:catatku/ui/widgets/grid.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Kartu yang menghitung berapa kali ditata.
class _Card extends SingleChildRenderObjectWidget {
  const _Card(this.log, this.name, this.height);
  final Map<String, int> log;
  final String name;
  final double height;
  @override
  _CardBox createRenderObject(BuildContext context) =>
      _CardBox(log, name, height);
  @override
  void updateRenderObject(BuildContext context, _CardBox box) {
    if (box.tall == height) return;
    box
      ..tall = height
      ..markNeedsLayout();
  }
}

class _CardBox extends RenderProxyBox {
  _CardBox(this.log, this.name, this.tall);
  final Map<String, int> log;
  final String name;
  double tall;
  @override
  void performLayout() {
    log[name] = (log[name] ?? 0) + 1;
    size = constraints.constrain(Size(constraints.maxWidth, tall));
  }
}

/// [on]: ikon di dalamnya selalu digambar dari jalurnya.
class _Plain extends StatelessWidget {
  const _Plain(this.on, this.child);
  final bool on;
  final Widget child;
  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      devicePixelRatio: on ? 0 : MediaQuery.devicePixelRatioOf(context),
    ),
    child: child,
  );
}

void main() {
  group('ikon', () {
    final key = GlobalKey();
    const icons = ['home', 'food', 'wallet', 'gear', 'gift', 'car'];
    Widget page(
      String pal,
      bool dark, {
      bool moving = false,
      bool plain = false,
    }) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(
        dark ? Brightness.dark : Brightness.light,
        palette: pal,
      ),
      home: Center(
        child: RepaintBoundary(
          key: key,
          child: Builder(
            builder: (context) => _Plain(
              plain,
              ColoredBox(
                color: context.c.surface,
                child: Padding(
                  // Tidak di piksel bulat, seperti saat digulir.
                  padding: const EdgeInsets.fromLTRB(8.3, 8.6, 8, 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 8,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 8,
                        children: [
                          for (final (i, k) in icons.indexed)
                            PackIcon(
                              k,
                              color: 0xFF1C7ED6 + i * 0x203010,
                              size: 42,
                            ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 8,
                        children: [
                          for (final k in icons)
                            ArtIcon(
                              k,
                              color: context.c.brand,
                              line: k != 'home',
                              moving: moving,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    Future<(Uint8List, Uint8List)> shoot(WidgetTester t, double ratio) async {
      final box =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      return (await t.runAsync(() async {
        final img = await box.toImage(pixelRatio: ratio);
        final raw = await img.toByteData();
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        img.dispose();
        return (raw!.buffer.asUint8List(), png!.buffer.asUint8List());
      }))!;
    }

    for (final (pal, dark, ratio) in [
      ('lukisan', false, 1.0),
      ('jepang', false, 1.5),
      ('jawa', false, 1.0),
      ('jawa', true, 3.0),
    ]) {
      testWidgets('gambar tersimpan sama dengan aslinya: $pal $dark $ratio', (
        t,
      ) async {
        t.view.devicePixelRatio = ratio;
        t.view.physicalSize = Size(600 * ratio, 400 * ratio);
        addTearDown(t.view.reset);
        final icon = find.byType(PackIcon).first;
        await t.pumpWidget(page(pal, dark, plain: true));
        expect(icon, isNot(paints..drawImageRect()));
        final (before, png1) = await shoot(t, ratio);
        await t.pumpWidget(page(pal, dark));
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await t.pump();
        expect(icon, paints..drawImageRect());
        expect(find.byType(ArtIcon).first, paints..drawImageRect());
        final (after, png2) = await shoot(t, ratio);
        var sum = 0, far = 0;
        for (var i = 0; i < before.length; i++) {
          final d = (before[i] - after[i]).abs();
          sum += d;
          if (d > 96) far++;
        }
        final mean = sum / before.length, part = far / before.length;
        expect(mean, lessThan(2.5));
        expect(part, lessThan(.005), reason: 'rata-rata $mean');
        if (Platform.environment['SHOT_DIR'] case final dir?) {
          debugPrint('$pal $dark $ratio: rata-rata $mean, jauh $part');
          File('$dir/$pal-$dark-$ratio-a.png').writeAsBytesSync(png1);
          File('$dir/$pal-$dark-$ratio-b.png').writeAsBytesSync(png2);
        }
      });
    }

    testWidgets('warna yang sedang berubah tidak disimpan', (t) async {
      await t.pumpWidget(page('lukisan', false, moving: true));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await t.pump();
      expect(find.byType(ArtIcon).first, isNot(paints..drawImageRect()));
    });
  });

  group('kisi', () {
    Widget page(Map<String, int> log, Map<String, double> cards, {Key? key}) =>
        Directionality(
          textDirection: TextDirection.ltr,
          child: SingleChildScrollView(
            child: CardGrid(
              cols: 2,
              children: [
                for (final e in cards.entries) _Card(log, e.key, e.value),
              ],
            ),
          ),
        );

    testWidgets('hanya kartu yang berubah yang ditata ulang', (t) async {
      final log = <String, int>{};
      final cards = {'a': 300.0, 'b': 200.0, 'c': 80.0};
      await t.pumpWidget(page(log, cards));
      log.clear();
      // Halaman disusun ulang tanpa ada yang berubah.
      await t.pumpWidget(page(log, cards));
      expect(log, isEmpty);
      // Kartu di kolom kanan memanjang melewati batas rentang: hanya ia, dan
      // kartu yang rentangannya berganti, yang ditata.
      await t.pumpWidget(page(log, {...cards, 'c': 500.0}));
      expect(log['c'], greaterThan(0));
      expect(log['a'] ?? 0, lessThanOrEqualTo(1));
      expect(log['b'] ?? 0, lessThanOrEqualTo(1));
      final c = t.renderObjectList<_CardBox>(find.byType(_Card)).last;
      expect(c.size.height, 500);
      // Mengecil lagi: tingginya diukur ulang, bukan memakai yang lama.
      await t.pumpWidget(page(log, cards));
      expect(c.size.height, lessThanOrEqualTo(80 + 48));
      final grid = t.renderObject<RenderCardGrid>(find.byType(CardGrid));
      expect(grid.size.height, 300);
    });

    testWidgets('lebar jendela berganti: tinggi kartu diukur lagi', (t) async {
      addTearDown(t.view.reset);
      t.view.devicePixelRatio = 1;
      Future<double> at(double width) async {
        t.view.physicalSize = Size(width, 900);
        await t.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: SingleChildScrollView(
              child: CardGrid(
                cols: 2,
                children: [
                  for (var i = 0; i < 2; i++)
                    Text('kata ' * 60, style: const TextStyle(fontSize: 14)),
                ],
              ),
            ),
          ),
        );
        return t
            .renderObject<RenderCardGrid>(find.byType(CardGrid))
            .size
            .height;
      }

      final wide = await at(1200);
      final slim = await at(600);
      expect(slim, greaterThan(wide));
      expect(await at(1200), wide);
    });
  });

  test('bunga yang dicatat lebih awal tidak masuk jadwal lagi', () {
    DateTime d(int y, int m, int day) => DateTime(y, m, day);
    final i =
        Investment(
            id: 'x',
            name: 'SBR',
            kind: 'bond',
            due: d(2028, 1, 10),
            trades: [
              InvestTrade(
                id: 'b',
                kind: TradeKind.buy,
                at: d(2026, 1, 10),
                qty: 12000000,
                amount: 12000000,
              ),
            ],
          )
          ..rate = 6
          ..payEvery = 1;
    List<DateTime> plan() => [
      for (final e in investEvents([i], d(2026, 3, 6), d(2026, 5, 1)))
        if (e.kind == InvestEventKind.coupon) e.on,
    ];
    expect(plan(), [d(2026, 3, 10), d(2026, 4, 10)]);
    // Bunga tanggal 10 sudah ditawarkan sejak seminggu sebelumnya.
    expect(couponToRecord(i, d(2026, 3, 6))?.on, d(2026, 3, 10));
    i.trades.add(
      InvestTrade(
        id: 'c',
        kind: TradeKind.income,
        at: d(2026, 3, 6),
        qty: 0,
        amount: 60000,
      ),
    );
    expect(couponToRecord(i, d(2026, 3, 6)), isNull);
    expect(plan(), [d(2026, 4, 10)]);
  });
}
