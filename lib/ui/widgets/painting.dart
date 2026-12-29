import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';

/// Lukisan latar yang diam di belakang semua tab. Latar hitam pekat: tanpa
/// apa-apa.
class PaintedPage extends StatelessWidget {
  const PaintedPage({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final art = context.c.pageArt(wide: context.wide);
    if (art == null) return child;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: Image.asset(
              art,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              gaplessPlayback: true,
              excludeFromSemantics: true,
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Latar lukisan untuk layar penuh yang dibuka di atas tab, supaya tidak
/// terasa seperti aplikasi lain. Kerangka dan bilah atasnya jadi bening.
class PaintedScreen extends StatelessWidget {
  const PaintedScreen({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (c.pageArt(wide: context.wide) == null) return child;
    final t = Theme.of(context);
    return ColoredBox(
      color: c.bg,
      child: PaintedPage(
        child: Theme(
          data: t.copyWith(
            scaffoldBackgroundColor: Colors.transparent,
            appBarTheme: t.appBarTheme.copyWith(
              backgroundColor: Colors.transparent,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Gambar di balik bilah atas diredupkan: tulisan dan tombolnya
              // tidak beradu dengan awan atau bunga.
              Align(
                alignment: Alignment.topCenter,
                child: IgnorePointer(
                  child: Container(
                    height: MediaQuery.paddingOf(context).top + 96,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0, .6, 1],
                        colors: [
                          c.bg.withValues(alpha: .86),
                          c.bg.withValues(alpha: .78),
                          c.bg.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Lukisan di sampul kartu utama. [vivid]: pemandangan utuh di sisi kanan;
/// selain itu diredupkan karena teksnya selebar sampul.
class CoverArt extends StatelessWidget {
  const CoverArt(this.asset, {super.key, required this.vivid});
  final String asset;
  final bool vivid;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    // Bidang di balik tulisan sampul, sewarna sisi kiri lukisannya.
    final plate = c.dark ? c.look.plate.$2 : c.look.plate.$1;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          asset,
          fit: BoxFit.cover,
          alignment: Alignment.centerRight,
          gaplessPlayback: true,
          excludeFromSemantics: true,
        ),
        if (!vivid)
          ColoredBox(color: plate.withValues(alpha: c.dark ? .72 : .84))
        else if (c.dark)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  plate.withValues(alpha: .9),
                  plate.withValues(alpha: .7),
                  plate.withValues(alpha: 0),
                ],
                stops: const [0, .5, .78],
              ),
            ),
          ),
      ],
    );
  }
}

/// Hiasan pojok kotak angka, sesuai tema.
CustomPainter cornerPainter(AppColors c, Color color) => switch (c.look.style) {
  CardStyle.paper => HillsPainter(c.dark ? c.brand : color, line: c.dark),
  CardStyle.print => SeigaihaPainter(c.dark ? c.brand : color),
  CardStyle.batik => KawungCornerPainter(c.dark ? c.brand : color),
};

/// Sisik ombak seigaiha yang menumpuk di pojok kanan bawah.
class SeigaihaPainter extends CustomPainter {
  const SeigaihaPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const r = 13.0;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    // Baris atas digambar dulu; tiap sisik menutup yang di belakangnya, jadi
    // cukup menggambar setengah lingkaran atasnya.
    for (var row = 3; row >= 0; row--) {
      final y = size.height + 2 - row * r * .5;
      for (var i = 0; i < 6 - row; i++) {
        final x = size.width - i * r * 2 - (row.isOdd ? r : 0);
        final fade = (1 - i / 6) * (1 - row / 5);
        for (final k in const [1.0, .66, .32]) {
          final (from, sweep) = k == 1.0
              ? (math.pi, math.pi)
              : (math.pi * 1.08, math.pi * .84);
          canvas.drawArc(
            Rect.fromCircle(center: Offset(x, y), radius: r * k),
            from,
            sweep,
            false,
            pen..color = color.withValues(alpha: .34 * fade),
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(SeigaihaPainter o) => o.color != color;
}

/// Kelopak kawung yang memudar dari pojok kanan bawah.
class KawungCornerPainter extends CustomPainter {
  const KawungCornerPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const s = 12.0;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    for (var i = 0; i < 7; i++) {
      for (var j = 0; j < 5; j++) {
        final fade = 1 - (i / 7 + j / 5);
        if (fade <= 0) continue;
        canvas
          ..save()
          ..translate(size.width - (i + .5) * s, size.height - (j + .5) * s)
          ..rotate((i + j).isEven ? math.pi / 4 : -math.pi / 4)
          ..drawOval(
            Rect.fromCenter(center: Offset.zero, width: 14.5, height: 8),
            pen..color = color.withValues(alpha: .42 * fade),
          )
          ..restore();
      }
    }
  }

  @override
  bool shouldRepaint(KawungCornerPainter o) => o.color != color;
}

/// Bukit kertas (terang) atau garis emas (gelap) di pojok kotak angka.
class HillsPainter extends CustomPainter {
  const HillsPainter(this.color, {required this.line});
  final Color color;
  final bool line;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    for (var i = 0; i < 3; i++) {
      final y = h * (.62 + i * .13);
      final p = Path()
        ..moveTo(w * (.42 + i * .02), h)
        ..cubicTo(w * .6, h, w * .62, y, w * .74, y + 4)
        ..cubicTo(w * .84, y + 8, w * .88, y - 14, w, y - 16);
      if (line) {
        canvas.drawPath(
          p,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = color.withValues(alpha: .3),
        );
      } else {
        p
          ..lineTo(w, h)
          ..close();
        canvas.drawPath(
          p,
          Paint()..color = color.withValues(alpha: .14 + i * .06),
        );
      }
    }
  }

  @override
  bool shouldRepaint(HillsPainter o) => o.color != color || o.line != line;
}
