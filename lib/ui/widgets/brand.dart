import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

export '../../platform/sfx.dart' show Sfx;
export 'cover.dart' show KawungPainter, Motif, NotebookCover;
export 'mascot.dart' show Mascot, Mood;
export 'motion.dart';
export 'segmented.dart' show Segmented;

/// Logo Catatku: buku catatan putih berjilid dengan huruf "C" dan koin emas
/// di atas kotak zamrud. Geometri sama dengan assets/brand/logo.svg.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: const CustomPaint(painter: BrandPainter()),
  );
}

class BrandPainter extends CustomPainter {
  const BrandPainter({this.background = true});
  final bool background;
  static const green = Color(0xFF0F6B57);
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 1024;
    canvas.save();
    canvas.scale(k);
    const full = Rect.fromLTWH(0, 0, 1024, 1024);
    if (background) {
      final rr = RRect.fromRectAndRadius(full, const Radius.circular(232));
      canvas.drawRRect(
        rr,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFF0B3B33), green, Color(0xFF1FA37F)],
            stops: [0, .55, 1],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ).createShader(full),
      );
      canvas.save();
      canvas.clipRRect(rr);
      canvas.drawCircle(
        const Offset(900, 110),
        260,
        Paint()..color = Colors.white.withValues(alpha: .06),
      );
      canvas.restore();
    }
    canvas.translate(512, 540);
    canvas.rotate(-7 * math.pi / 180);
    canvas.translate(-512, -540);
    final page = RRect.fromRectAndRadius(
      const Rect.fromLTWH(262, 236, 500, 584),
      const Radius.circular(84),
    );
    if (size.width >= 28) {
      canvas.drawRRect(
        page.shift(const Offset(0, 22)),
        Paint()
          ..color = const Color(0x59021814)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26),
      );
    }
    canvas.drawRRect(page, Paint()..color = Colors.white);
    final ring = Paint()..color = green;
    for (final x in [356.0, 492.0, 628.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, 196, 40, 96),
          const Radius.circular(20),
        ),
        ring,
      );
    }
    final a = math.atan2(102, 110);
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(530, 550), radius: 150),
      -a,
      -(2 * math.pi - 2 * a),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 84
        ..strokeCap = StrokeCap.round
        ..color = green,
    );
    canvas.drawCircle(
      const Offset(628, 550),
      52,
      Paint()
        ..shader =
            const LinearGradient(
              colors: [Color(0xFFFFD66B), Color(0xFFE9A21F)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ).createShader(
              Rect.fromCircle(center: const Offset(628, 550), radius: 52),
            ),
    );
    canvas.drawCircle(
      const Offset(628, 550),
      30,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..color = const Color(0xE6FFF3C4),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant BrandPainter o) => o.background != background;
}
