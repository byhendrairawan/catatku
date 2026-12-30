import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

export '../../platform/sfx.dart' show Sfx;
export 'cover.dart' show KawungPainter, Motif, NotebookCover;
export 'mascot.dart' show Mascot, Mood;
export 'motion.dart';
export 'segmented.dart' show Segmented;

/// Logo Celengin: celengan putih berhuruf "C" yang sedang diisi koin emas, di
/// atas kotak zamrud. Geometri sama dengan assets/brand/logo.svg.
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

  /// Badan, telinga, moncong, dan kaki celengan.
  static final _body = Path()
    ..moveTo(474, 368)
    ..cubicTo(540, 368, 590, 380, 632, 402)
    ..cubicTo(660, 366, 700, 348, 734, 350)
    ..cubicTo(748, 351, 754, 364, 750, 378)
    ..lineTo(733, 446)
    ..cubicTo(758, 470, 776, 496, 788, 526)
    ..lineTo(818, 526)
    ..cubicTo(846, 526, 864, 544, 864, 572)
    ..lineTo(864, 640)
    ..cubicTo(864, 668, 846, 686, 818, 686)
    ..lineTo(776, 686)
    ..cubicTo(756, 716, 730, 740, 700, 758)
    ..lineTo(700, 806)
    ..cubicTo(700, 832, 684, 848, 658, 848)
    ..lineTo(612, 848)
    ..cubicTo(586, 848, 570, 832, 570, 806)
    ..lineTo(570, 796)
    ..lineTo(410, 796)
    ..lineTo(410, 806)
    ..cubicTo(410, 832, 394, 848, 368, 848)
    ..lineTo(322, 848)
    ..cubicTo(296, 848, 280, 832, 280, 806)
    ..lineTo(280, 744)
    ..cubicTo(236, 706, 210, 652, 210, 590)
    ..cubicTo(210, 464, 324, 368, 474, 368)
    ..close();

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
    canvas.translate(512, 512);
    canvas.scale(1.1);
    canvas.rotate(-5 * math.pi / 180);
    canvas.translate(-512, -530);
    // Koin yang sedang dimasukkan; separuhnya tertutup badan celengan.
    const coin = Offset(474, 300);
    canvas.drawCircle(
      coin,
      104,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFFD66B), Color(0xFFE9A21F)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromCircle(center: coin, radius: 104)),
    );
    canvas.drawCircle(
      coin,
      68,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16
        ..color = const Color(0xE6FFF3C4),
    );
    Paint line(double width, Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawPath(
      Path()
        ..moveTo(238, 560)
        ..cubicTo(176, 566, 150, 500, 196, 474),
      line(34, Colors.white),
    );
    if (size.width >= 28) {
      canvas.drawPath(
        _body.shift(const Offset(0, 22)),
        Paint()
          ..color = const Color(0x59021814)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26),
      );
    }
    canvas.drawPath(_body, Paint()..color = Colors.white);
    final ink = Paint()..color = green;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(360, 392, 228, 34),
        const Radius.circular(17),
      ),
      ink,
    );
    final a = math.atan2(58, 58);
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(454, 603), radius: 82),
      -a,
      -(2 * math.pi - 2 * a),
      false,
      line(46, green),
    );
    canvas.drawCircle(const Offset(680, 526), 26, ink);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(800, 580, 22, 52),
        const Radius.circular(11),
      ),
      ink,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant BrandPainter o) => o.background != background;
}
