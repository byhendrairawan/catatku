import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Pemandangan kecil di kartu dompet: langit sewarna banknya, matahari emas,
/// dan bukit berlapis. Bukit terdepan menjadi alas nama dan saldo.
class CardScenePainter extends CustomPainter {
  const CardScenePainter({
    required this.colors,
    required this.ground,
    required this.variant,
    required this.sun,
  });

  /// Warna kartu dari `moneyCardColors`: gelap lalu terang.
  final List<Color> colors;

  /// Tinggi alas dari tepi bawah. Seluruh teks bawah berada di dalamnya.
  final double ground;

  /// Pembeda bentuk bukit dan langit antar dompet.
  final int variant;

  /// Matahari disembunyikan bila tulisan jenis dompet perlu tempatnya.
  final bool sun;

  static const gold = Color(0xFFF2CB85);
  static const _cloud = Color(0xFFFFF6E6);

  /// Ruang di sisi kanan yang dipakai matahari beserta sinarnya.
  static const sunSpace = 57.0;

  /// Tinggi gelombang bukit terdepan di atas [ground].
  static const crest = 9.0;

  static Color groundOf(List<Color> colors) =>
      Color.lerp(colors.first, Colors.black, .12)!;

  /// Titik gelombang tiap bukit: (posisi mendatar, kedalaman), 0 sampai 1.
  static const _waves = [
    [(0.0, .55), (.28, .0), (.5, .6), (.72, 1.0), (1.0, .35)],
    [(0.0, .2), (.22, .9), (.5, .55), (.78, .05), (1.0, .6)],
    [(0.0, .7), (.3, .3), (.55, 1.0), (.8, .75), (1.0, .2)],
  ];

  static Path _hill(Size size, int wave, double top, double height) {
    final points = [
      for (final (x, y) in _waves[wave % 3])
        Offset(size.width * x, top + height * y),
    ];
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1], b = points[i];
      final mid = (a.dx + b.dx) / 2;
      path.cubicTo(mid, a.dy, mid, b.dy, b.dx, b.dy);
    }
    return path
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final [deep, sky] = colors;
    final front = groundOf(colors);
    final top = math.max(0.0, size.height - ground - crest);
    canvas.drawRect(Offset.zero & size, Paint()..color = sky);
    if (sun) _paintSky(canvas, size);
    canvas
      ..drawPath(
        _hill(size, variant, top - 21, 20),
        Paint()..color = Color.lerp(sky, const Color(0xFFFFE3BC), .26)!,
      )
      ..drawPath(
        _hill(size, variant + 1, top - 11, 16),
        Paint()..color = Color.lerp(sky, deep, .45)!,
      );
    final ink = Paint()..color = front;
    for (final (x, w) in const [(30.0, 13.0), (42.0, 9.0)]) {
      final base = Offset(size.width - x, top + crest);
      canvas.drawPath(
        Path()
          ..moveTo(base.dx, base.dy)
          ..relativeLineTo(w * .45, -w * 1.5)
          ..relativeLineTo(w * .45, w * 1.5)
          ..close(),
        ink,
      );
    }
    canvas.drawPath(_hill(size, variant + 2, top, crest), ink);
  }

  void _paintSky(Canvas canvas, Size size) {
    final c = Offset(size.width - 34, 33);
    canvas
      ..drawCircle(c, 23, Paint()..color = gold.withValues(alpha: .2))
      ..drawCircle(c, 15, Paint()..color = gold);
    if (variant.isOdd) {
      final p = Paint()..color = _cloud;
      canvas
        ..drawRRect(
          RRect.fromLTRBR(
            c.dx - 17,
            c.dy + 5,
            c.dx + 18,
            c.dy + 15,
            const Radius.circular(5),
          ),
          p,
        )
        ..drawCircle(c + const Offset(-6, 6), 6, p)
        ..drawCircle(c + const Offset(5, 4), 7.5, p);
    } else if (size.width >= 220) {
      final p = Paint()
        ..color = _cloud
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      for (final (x, y, r) in const [(-30.0, -7.0, 8.0), (-42.0, 5.0, 6.0)]) {
        canvas.drawPath(
          Path()
            ..moveTo(c.dx + x, c.dy + y)
            ..relativeQuadraticBezierTo(r * .6, -r * .6, r, 0)
            ..relativeQuadraticBezierTo(r * .4, -r * .6, r, 0),
          p,
        );
      }
    }
  }

  @override
  bool shouldRepaint(CardScenePainter old) =>
      old.colors.first != colors.first ||
      old.colors.last != colors.last ||
      old.ground != ground ||
      old.variant != variant ||
      old.sun != sun;
}
