import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';

/// Pemandangan kecil di kartu dompet, berlangit sewarna banknya dan mengikuti
/// gaya temanya: bukit kertas, cetak kayu (Fuji dan ombak), atau batik
/// (Merapi, gunungan, dan mega). Bagian terdepan menjadi alas nama dan saldo.
class CardScenePainter extends CustomPainter {
  const CardScenePainter({
    required this.colors,
    required this.ground,
    required this.variant,
    required this.sun,
    this.style = CardStyle.paper,
  });

  final CardStyle style;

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

  static Color groundOf(
    List<Color> colors, [
    CardStyle style = CardStyle.paper,
  ]) => switch (style) {
    CardStyle.paper => Color.lerp(colors.first, Colors.black, .12)!,
    CardStyle.print => Color.lerp(colors.first, _ink, .3)!,
    CardStyle.batik => Color.lerp(colors.first, _sogan, .34)!,
  };

  static const _ink = Color(0xFF14203A), _washi = Color(0xFFF6E9CF);
  static const _sogan = Color(0xFF2A140A), _prada = Color(0xFFEBC06A);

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
    switch (style) {
      case CardStyle.paper:
        _paper(canvas, size);
      case CardStyle.print:
        _print(canvas, size);
      case CardStyle.batik:
        _batik(canvas, size);
    }
  }

  static Paint _line(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  /// Langit bergradasi, gelap di atas dan terang di kaki langit.
  static void _wash(Canvas canvas, Size size, double end, List<Color> tones) =>
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: tones,
          ).createShader(Rect.fromLTWH(0, 0, size.width, end)),
      );

  // ------------------------------------------------------------ cetak kayu

  void _print(Canvas canvas, Size size) {
    final [deep, sky] = colors;
    final top = math.max(0.0, size.height - ground - crest);
    final base = top + crest;
    _wash(canvas, size, base, [sky, sky, Color.lerp(sky, _washi, .5)!]);
    final ink = _line(_ink, 1.3);
    final sunAt = Offset(size.width - 34, 31);
    if (sun) {
      canvas
        ..drawCircle(sunAt, 15, Paint()..color = _washi)
        ..drawCircle(sunAt, 15, ink);
    }
    if (variant.isEven) {
      _fuji(canvas, size.width * .56, base, deep, sky, ink);
      if (sun) _kasumi(canvas, sunAt + const Offset(-20, 9), 34);
    } else {
      // Pulau berpohon pinus di kaki langit.
      final isle = Path()
        ..moveTo(size.width * .42, base)
        ..quadraticBezierTo(
          size.width * .56,
          base - 17,
          size.width * .72,
          base - 9,
        )
        ..quadraticBezierTo(size.width * .84, base - 7, size.width * .9, base)
        ..close();
      canvas
        ..drawPath(isle, Paint()..color = Color.lerp(sky, deep, .7)!)
        ..drawPath(isle, ink);
      _pine(canvas, Offset(size.width * .6, base - 13), deep, ink);
      _kasumi(canvas, Offset(size.width * .22, base - 17), 44);
      if (sun && size.width >= 220) {
        _crane(canvas, sunAt + const Offset(-34, 2), ink);
      }
    }
    _sea(canvas, size, base, ink);
  }

  static void _fuji(
    Canvas canvas,
    double x,
    double base,
    Color deep,
    Color sky,
    Paint ink,
  ) {
    const h = 34.0;
    final y = base - h;
    final body = Path()
      ..moveTo(x - 62, base)
      ..quadraticBezierTo(x - 24, base - 8, x - 9, y)
      ..lineTo(x + 9, y)
      ..quadraticBezierTo(x + 24, base - 8, x + 62, base)
      ..close();
    final snow = Path()
      ..moveTo(x - 9, y)
      ..lineTo(x + 9, y)
      ..quadraticBezierTo(x + 13, y + 9, x + 19, y + 15)
      ..lineTo(x + 11, y + 12)
      ..lineTo(x + 6, y + 19)
      ..lineTo(x, y + 12)
      ..lineTo(x - 6, y + 18)
      ..lineTo(x - 11, y + 12)
      ..lineTo(x - 19, y + 15)
      ..quadraticBezierTo(x - 13, y + 9, x - 9, y)
      ..close();
    canvas
      ..drawPath(body, Paint()..color = Color.lerp(sky, deep, .6)!)
      ..drawPath(snow, Paint()..color = _washi)
      ..drawPath(body, ink);
  }

  /// Kabut mendatar berujung bulat.
  static void _kasumi(Canvas canvas, Offset o, double w) {
    final p = _line(_washi.withValues(alpha: .85), 4.5);
    canvas
      ..drawLine(o, o + Offset(w, 0), p)
      ..drawLine(o + Offset(w * .3, 5.5), o + Offset(w * 1.25, 5.5), p);
  }

  static void _pine(Canvas canvas, Offset o, Color deep, Paint ink) {
    canvas.drawPath(
      Path()
        ..moveTo(o.dx, o.dy + 4)
        ..quadraticBezierTo(o.dx - 5, o.dy - 8, o.dx + 3, o.dy - 19),
      _line(_ink, 2.2),
    );
    final leaf = Paint()
      ..color = Color.lerp(deep, const Color(0xFF3E7A5A), .6)!;
    for (final (x, y, w) in const [
      (-8.0, -9.0, 17.0),
      (9.0, -13.0, 16.0),
      (1.0, -21.0, 19.0),
    ]) {
      final pad = RRect.fromRectAndRadius(
        Rect.fromCenter(center: o + Offset(x, y), width: w, height: 7),
        const Radius.circular(4),
      );
      canvas
        ..drawRRect(pad, leaf)
        ..drawRRect(pad, ink);
    }
  }

  static void _crane(Canvas canvas, Offset o, Paint ink) {
    final wing = Path()
      ..moveTo(o.dx - 13, o.dy + 2)
      ..quadraticBezierTo(o.dx - 4, o.dy - 1, o.dx - 1, o.dy)
      ..lineTo(o.dx - 1, o.dy - 11)
      ..quadraticBezierTo(o.dx + 6, o.dy - 6, o.dx + 6, o.dy)
      ..lineTo(o.dx + 12, o.dy + 3)
      ..lineTo(o.dx + 3, o.dy + 4)
      ..close();
    canvas
      ..drawPath(wing, Paint()..color = _washi)
      ..drawPath(wing, ink)
      ..drawCircle(
        o + const Offset(-13, 2),
        1.6,
        Paint()..color = const Color(0xFFC8452F),
      );
  }

  /// Ombak seigaiha: baris teratasnya menjadi tepi, sisanya samar di alas.
  void _sea(Canvas canvas, Size size, double base, Paint ink) {
    final n = math.max(6, (size.width / 23).round());
    final r = size.width / n / 2;
    final fill = Paint()..color = groundOf(colors, style);
    canvas.drawRect(Rect.fromLTRB(0, base, size.width, size.height), fill);
    for (var i = 0; i < n; i++) {
      final o = Rect.fromCenter(
        center: Offset(r * (2 * i + 1), base + 1),
        width: r * 2,
        height: crest * 2,
      );
      canvas
        ..drawArc(o, math.pi, math.pi, true, fill)
        ..drawArc(o, math.pi, math.pi, false, _line(_washi, 1.5))
        ..drawArc(
          o.deflate(4),
          math.pi,
          math.pi,
          false,
          _line(_washi.withValues(alpha: .55), 1.1),
        );
    }
    final faint = _line(_washi.withValues(alpha: .07), 1);
    for (var row = 1; base + row * r * .9 < size.height + r; row++) {
      for (var i = -1; i <= n; i++) {
        final o = Offset(
          r * (2 * i + 1 + (row.isOdd ? 1 : 0)),
          base + r * .6 + row * r * .9,
        );
        for (final k in const [1.0, .6]) {
          canvas.drawArc(
            Rect.fromCircle(center: o, radius: r * k),
            math.pi * 1.1,
            math.pi * .8,
            false,
            faint,
          );
        }
      }
    }
  }

  // ----------------------------------------------------------------- batik

  void _batik(Canvas canvas, Size size) {
    final [deep, sky] = colors;
    final top = math.max(0.0, size.height - ground - crest);
    final base = top + crest;
    final upper = Color.lerp(sky, _sogan, .16)!;
    _wash(canvas, size, base, [upper, sky, Color.lerp(sky, _prada, .42)!]);
    final ink = _line(_sogan, 1.2);
    final sunAt = Offset(size.width - 34, 31);
    if (sun) {
      canvas
        ..drawCircle(sunAt, 21, Paint()..color = _prada.withValues(alpha: .25))
        ..drawCircle(sunAt, 15, Paint()..color = _prada);
    }
    _merapi(canvas, size.width * (variant.isEven ? .52 : .6), base, deep, sky);
    if (variant.isEven) {
      if (sun) _gunungan(canvas, Offset(size.width - 34, base), base - 17, ink);
    } else {
      if (sun) _mega(canvas, sunAt + const Offset(0, 9));
      _mega(canvas, Offset(size.width * .2, base - 12));
    }
    _hem(canvas, size, base);
  }

  /// Gunung berasap dengan lereng cekung.
  static void _merapi(
    Canvas canvas,
    double x,
    double base,
    Color deep,
    Color sky,
  ) {
    final y = base - 25;
    final body = Path()
      ..moveTo(x - 58, base)
      ..quadraticBezierTo(x - 20, base - 7, x - 6, y)
      ..lineTo(x - 1, y + 2.5)
      ..lineTo(x + 6, y + 1)
      ..quadraticBezierTo(x + 20, base - 7, x + 58, base)
      ..close();
    canvas
      ..drawPath(body, Paint()..color = Color.lerp(sky, deep, .65)!)
      ..drawPath(body, _line(_sogan, 1.2));
    final slope = _line(_prada.withValues(alpha: .4), .9);
    for (final dx in const [-24.0, -9.0, 9.0, 24.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(x + dx * .2, y + 7)
          ..quadraticBezierTo(x + dx * .4, base - 10, x + dx, base - 2),
        slope,
      );
    }
    final puff = Paint()..color = const Color(0xFFFBE9C6);
    for (final (dx, dy, r) in const [
      (1.0, -2.0, 2.4),
      (4.0, -6.0, 3.4),
      (9.0, -9.0, 4.2),
    ]) {
      canvas.drawCircle(Offset(x + dx, y + dy), r, puff);
    }
  }

  /// Gunungan wayang: daun lancip dengan pohon hayat di dalamnya.
  static void _gunungan(Canvas canvas, Offset foot, double h, Paint ink) {
    Path leaf(double k) {
      final w = h * .36 * k, t = h * k, y = foot.dy - h * (1 - k) * .3;
      return Path()
        ..moveTo(foot.dx, y - t)
        ..cubicTo(
          foot.dx + w * .3,
          y - t * .72,
          foot.dx + w * 1.15,
          y - t * .55,
          foot.dx + w,
          y - t * .26,
        )
        ..quadraticBezierTo(foot.dx + w * .9, y - t * .06, foot.dx + w * .6, y)
        ..lineTo(foot.dx - w * .6, y)
        ..quadraticBezierTo(
          foot.dx - w * .9,
          y - t * .06,
          foot.dx - w,
          y - t * .26,
        )
        ..cubicTo(
          foot.dx - w * 1.15,
          y - t * .55,
          foot.dx - w * .3,
          y - t * .72,
          foot.dx,
          y - t,
        )
        ..close();
    }

    final outer = leaf(1), inner = leaf(.8);
    canvas
      ..drawPath(outer, Paint()..color = const Color(0xFF7A2A18))
      ..drawPath(inner, Paint()..color = const Color(0xFFF1CD7E))
      ..drawPath(outer, ink)
      ..drawPath(inner, _line(_sogan, .8))
      ..drawLine(
        Offset(foot.dx, foot.dy - h * .1),
        Offset(foot.dx, foot.dy - h * .68),
        _line(_sogan, 1.4),
      );
    final green = Paint()..color = const Color(0xFF3F6B45);
    for (final (dx, dy, r) in const [
      (-.13, .32, .075),
      (.13, .32, .075),
      (-.09, .46, .062),
      (.09, .46, .062),
      (0.0, .6, .055),
    ]) {
      canvas.drawCircle(
        Offset(foot.dx + dx * h, foot.dy - dy * h),
        r * h,
        green,
      );
    }
    canvas.drawCircle(
      Offset(foot.dx, foot.dy - h * .2),
      h * .06,
      Paint()..color = const Color(0xFFB8371F),
    );
  }

  /// Awan mega mendung berlapis.
  static void _mega(Canvas canvas, Offset o) {
    Path cloud(double k) => Path()
      ..moveTo(o.dx - 20 * k, o.dy + 5 * k)
      ..cubicTo(
        o.dx - 24 * k,
        o.dy - 3 * k,
        o.dx - 13 * k,
        o.dy - 7 * k,
        o.dx - 9 * k,
        o.dy - 3 * k,
      )
      ..cubicTo(
        o.dx - 6 * k,
        o.dy - 13 * k,
        o.dx + 8 * k,
        o.dy - 12 * k,
        o.dx + 8 * k,
        o.dy - 3 * k,
      )
      ..cubicTo(
        o.dx + 14 * k,
        o.dy - 7 * k,
        o.dx + 24 * k,
        o.dy - 2 * k,
        o.dx + 20 * k,
        o.dy + 5 * k,
      )
      ..close();
    canvas
      ..drawPath(cloud(1), Paint()..color = const Color(0xFFFBE9C6))
      ..drawPath(cloud(.72), Paint()..color = const Color(0xFFEFC98A))
      ..drawPath(cloud(.44), Paint()..color = const Color(0xFFD99A55));
  }

  /// Pinggiran tumpal, lalu kawung samar di alasnya.
  void _hem(Canvas canvas, Size size, double base) {
    final fill = Paint()..color = groundOf(colors, style);
    canvas.drawRect(Rect.fromLTRB(0, base, size.width, size.height), fill);
    final n = math.max(8, (size.width / 13).round());
    final w = size.width / n;
    final teeth = Path();
    for (var i = 0; i < n; i++) {
      teeth
        ..moveTo(w * i, base)
        ..lineTo(w * (i + .5), base - crest)
        ..lineTo(w * (i + 1), base)
        ..close();
    }
    final faint = _line(_prada.withValues(alpha: .1), 1);
    canvas
      ..drawPath(teeth, fill)
      ..drawPath(teeth, _line(_prada, 1))
      ..drawLine(Offset(0, base), Offset(size.width, base), _line(_prada, 1.4))
      ..save()
      ..clipRect(Rect.fromLTRB(0, base + 1, size.width, size.height));
    const s = 15.0;
    for (var y = 0; base + y * s < size.height; y++) {
      for (var x = 0; x * s < size.width; x++) {
        canvas
          ..save()
          ..translate((x + .5) * s, base + (y + .5) * s)
          ..rotate((x + y).isEven ? math.pi / 4 : -math.pi / 4)
          ..drawOval(
            Rect.fromCenter(center: Offset.zero, width: 18, height: 10),
            faint,
          )
          ..restore();
      }
    }
    canvas.restore();
  }

  // ----------------------------------------------------------- bukit kertas

  void _paper(Canvas canvas, Size size) {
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
      old.style != style ||
      old.sun != sun;
}
