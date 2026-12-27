import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';

/// Emas untuk pilihan dan ikon di atas lukisan atau menu gelap.
const paintedGold = Color(0xFFF3CE8E);

/// Lukisan latar yang diam di belakang semua tab. Tema lain: tanpa apa-apa.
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

/// Lukisan di sampul kartu utama. [vivid]: pemandangan utuh di sisi kanan;
/// selain itu diredupkan karena teksnya selebar sampul.
class CoverArt extends StatelessWidget {
  const CoverArt(this.asset, {super.key, required this.vivid});
  final String asset;
  final bool vivid;
  @override
  Widget build(BuildContext context) {
    final dark = context.c.dark;
    const night = Color(0xFF0B111C);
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
          ColoredBox(
            color: dark
                ? night.withValues(alpha: .72)
                : const Color(0xFF1D5560).withValues(alpha: .84),
          )
        else if (dark)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  night.withValues(alpha: .9),
                  night.withValues(alpha: .7),
                  night.withValues(alpha: 0),
                ],
                stops: const [0, .5, .78],
              ),
            ),
          ),
      ],
    );
  }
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
