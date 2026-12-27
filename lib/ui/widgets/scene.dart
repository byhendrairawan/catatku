import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/theme.dart';

/// Gambar khas tema di latar halaman. Diam dan samar: isi halaman tetap
/// yang utama.
class SceneBackdrop extends StatelessWidget {
  const SceneBackdrop({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    // Lukisan dipasang sekali di belakang semua tab (PaintedPage).
    if (c.look.scene == Scene.none || c.look.painted) return child;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: ScenePainter(
                c.look.scene,
                c.brand.withValues(alpha: c.dark ? .16 : .13),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Menggambar [scene] dengan satu warna. Di sampul ([cover]) gambarnya
/// menempati sisi kanan dan bawah; di halaman ia mengisi seluruh latar.
class ScenePainter extends CustomPainter {
  const ScenePainter(this.scene, this.color, {this.cover = false});
  final Scene scene;
  final Color color;
  final bool cover;

  Paint get _fill => Paint()..color = color;
  Paint _line(double w) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = w;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    switch (scene) {
      case Scene.none || Scene.painting:
        break;
      case Scene.paper:
        _paper(canvas, size);
      case Scene.waves:
        _waves(canvas, size);
      case Scene.night:
        _night(canvas, size);
      case Scene.sun:
        _sun(canvas, size);
      case Scene.petals:
        _petals(canvas, size);
      case Scene.bubbles:
        _bubbles(canvas, size);
    }
    canvas.restore();
  }

  /// Halaman bergaris dengan garis tepi ganda; di sampul: punggung buku.
  void _paper(Canvas canvas, Size size) {
    if (cover) {
      canvas
        ..drawRect(Rect.fromLTWH(0, 0, 10, size.height), _fill)
        ..drawRect(Rect.fromLTWH(12, 0, 1.5, size.height), _fill);
      return;
    }
    for (var y = 26.0; y < size.height; y += 26) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), _line(1));
    }
    for (final x in [8.0, 11.0]) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), _line(1));
    }
  }

  /// Ombak bersusun yang makin rapat ke bawah.
  void _waves(Canvas canvas, Size size) {
    final rows = cover ? 3 : (size.height / 120).ceil();
    for (var i = 0; i < rows; i++) {
      final top = cover ? size.height * (.5 + i * .18) : 34.0 + i * 120;
      final len = cover ? 150.0 : 110.0;
      final amp = cover ? 11.0 : 9.0;
      final p = Path()..moveTo(0, top);
      for (var x = -(i.isOdd ? len / 2 : 0.0); x < size.width; x += len) {
        p
          ..lineTo(math.max(0, x), top)
          ..cubicTo(
            x + len * .3,
            top - amp,
            x + len * .7,
            top + amp,
            x + len,
            top,
          );
      }
      if (cover) {
        p
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close();
        canvas.drawPath(p, _fill);
      } else {
        for (final d in [0.0, 9.0, 18.0]) {
          canvas.drawPath(p.shift(Offset(0, d)), _line(2));
        }
      }
    }
  }

  /// Bintang yang letaknya tetap, bulan sabit, dan satu rasi.
  void _night(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    final n = (size.width * size.height / (cover ? 2600 : 5200)).round();
    for (var i = 0; i < math.min(n, 400); i++) {
      final o = Offset(
        rnd.nextDouble() * size.width,
        rnd.nextDouble() * size.height,
      );
      final big = i % 7 == 0;
      if (big) {
        _star(canvas, o, cover ? 4 : 6);
      } else {
        canvas.drawCircle(o, .8 + rnd.nextDouble(), _fill);
      }
    }
    if (cover) return;
    final r = 30.0, o = Offset(size.width * .62, 30);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: o, radius: r)),
        Path()..addOval(
          Rect.fromCircle(center: o + const Offset(13, -8), radius: r * .86),
        ),
      ),
      _fill,
    );
  }

  void _star(Canvas canvas, Offset o, double r) {
    final p = Path()..moveTo(o.dx, o.dy - r);
    for (var i = 1; i <= 4; i++) {
      final a = -math.pi / 2 + i * math.pi / 2;
      p.quadraticBezierTo(
        o.dx,
        o.dy,
        o.dx + math.cos(a) * r,
        o.dy + math.sin(a) * r,
      );
    }
    canvas.drawPath(p, _fill);
  }

  /// Matahari terbenam yang dipotong garis-garis cakrawala.
  void _sun(Canvas canvas, Size size) {
    final r = cover ? size.height * .62 : math.min(size.width * .42, 230.0);
    final o = cover
        ? Offset(size.width - r * .75, size.height * .86)
        : Offset(size.width * .78, r * .72);
    final bands = Path();
    var y = o.dy - r, h = r * .5;
    while (y < o.dy + r) {
      bands.addRect(Rect.fromLTRB(o.dx - r, y, o.dx + r, y + h));
      y += h + r * .06;
      h = math.max(r * .05, h * .72);
    }
    canvas.drawPath(
      Path.combine(
        PathOperation.intersect,
        Path()..addOval(Rect.fromCircle(center: o, radius: r)),
        bands,
      ),
      _fill,
    );
    if (cover) return;
    for (var i = 0; i < size.height / 90; i++) {
      final y = o.dy + r + 40 + i * 90;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), _line(6));
    }
  }

  /// Bunga anggrek besar yang sebagian keluar dari bidang.
  void _petals(Canvas canvas, Size size) {
    if (cover) {
      _orchid(canvas, Offset(size.width - 46, size.height * .52), 118, .3);
      return;
    }
    for (var i = 0; i * 420 < size.height; i++) {
      final right = i.isEven;
      _orchid(
        canvas,
        Offset(right ? size.width - 40 : 30, 60 + i * 420),
        130,
        right ? .3 : -.5,
      );
    }
  }

  void _orchid(Canvas canvas, Offset o, double r, double turn) {
    canvas
      ..save()
      ..translate(o.dx, o.dy)
      ..rotate(turn);
    for (final (angle, long, wide) in [
      (0.0, 1.0, .30),
      (2.3, .92, .28),
      (-2.3, .92, .28),
      (1.2, .95, .46),
      (-1.2, .95, .46),
    ]) {
      canvas
        ..save()
        ..rotate(angle);
      final petal = Path()
        ..moveTo(0, 0)
        ..cubicTo(-r * wide, -r * long * .4, -r * wide, -r * long, 0, -r * long)
        ..cubicTo(r * wide, -r * long, r * wide, -r * long * .4, 0, 0);
      canvas
        ..drawPath(petal, _fill)
        ..drawPath(petal, _line(1.4))
        ..drawLine(Offset(0, -r * .2), Offset(0, -r * long * .78), _line(1.2))
        ..restore();
    }
    canvas
      ..drawCircle(Offset.zero, r * .12, _fill)
      ..restore();
  }

  /// Gelembung bundar dengan kilap kecil.
  void _bubbles(Canvas canvas, Size size) {
    final rnd = math.Random(11);
    final n = cover ? 11 : (size.width * size.height / 26000).round();
    for (var i = 0; i < math.min(n, 90); i++) {
      final x = rnd.nextDouble(), y = rnd.nextDouble();
      final r = 8 + math.pow(rnd.nextDouble(), 2) * (cover ? 40 : 46);
      final o = Offset(
        (cover ? .4 + x * .62 : x) * size.width,
        y * size.height,
      );
      canvas.drawCircle(o, r.toDouble(), _fill);
      canvas.drawArc(
        Rect.fromCircle(center: o, radius: r * .7),
        math.pi * 1.05,
        math.pi * .4,
        false,
        _line(2)..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant ScenePainter o) =>
      o.scene != scene || o.color != color || o.cover != cover;
}

/// Jilid buku di tepi atas sampul. Tingginya sama untuk semua jenis supaya
/// tata letak tidak bergeser saat tema diganti.
class BindingPainter extends CustomPainter {
  const BindingPainter(this.binding, this.accent);
  final Binding binding;

  /// Warna tema, untuk pita dan gulungan plastik.
  final Color accent;

  static const _y = 19.0;

  @override
  void paint(Canvas canvas, Size size) {
    switch (binding) {
      case Binding.spiral || Binding.gold:
        break;
      case Binding.stitch:
        _stitch(canvas, size);
      case Binding.rope:
        _rope(canvas, size);
      case Binding.rings:
        _rings(canvas, size);
      case Binding.tape:
        _tape(canvas, size);
      case Binding.ribbon:
        _ribbon(canvas, size);
      case Binding.coils:
        _coils(canvas, size);
    }
  }

  /// Benang yang dijahit menyilang.
  void _stitch(Canvas canvas, Size size) {
    final thread = Paint()
      ..color = const Color(0xFFF7E3BE)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    final hole = Paint()..color = const Color(0x66000000);
    final n = math.max(4, ((size.width - 48) / 26).round());
    final step = (size.width - 48) / n;
    for (var i = 0; i < n; i++) {
      final a = Offset(24 + step * i + 4, _y),
          b = Offset(24 + step * (i + 1) - 4, _y);
      canvas
        ..drawCircle(a, 2.4, hole)
        ..drawCircle(b, 2.4, hole)
        ..drawLine(a, b, thread);
    }
  }

  /// Tali tambang yang dipilin, melintas di antara dua lubang logam.
  void _rope(Canvas canvas, Size size) {
    const h = 9.0;
    final body = RRect.fromLTRBR(
      16,
      _y - h / 2,
      size.width - 16,
      _y + h / 2,
      const Radius.circular(h / 2),
    );
    final strand = Paint()
      ..color = const Color(0xFFA9793B)
      ..strokeWidth = 1.6;
    canvas
      ..drawRRect(
        body.shift(const Offset(0, 2)),
        Paint()..color = const Color(0x40000000),
      )
      ..drawRRect(body, Paint()..color = const Color(0xFFE9CB93))
      ..save()
      ..clipRRect(body);
    for (var x = 10.0; x < size.width; x += 7) {
      canvas.drawLine(Offset(x, _y + h / 2), Offset(x + 6, _y - h / 2), strand);
    }
    canvas.restore();
    for (final x in [20.0, size.width - 20]) {
      canvas
        ..drawCircle(Offset(x, _y), 8, Paint()..color = const Color(0xFFD9E2EC))
        ..drawCircle(
          Offset(x, _y),
          4.6,
          Paint()..color = const Color(0xFF243B53),
        );
    }
  }

  /// Tiga cincin binder besar berwarna perak.
  void _rings(Canvas canvas, Size size) {
    for (final at in [.18, .5, .82]) {
      final x = size.width * at;
      canvas.drawCircle(
        Offset(x, _y + 3),
        5.5,
        Paint()..color = const Color(0x80000000),
      );
      final r = Rect.fromCenter(center: Offset(x, 12), width: 16, height: 22);
      canvas.drawOval(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..shader = const LinearGradient(
            colors: [Color(0xFF8E86B5), Color(0xFFFFFFFF), Color(0xFF9A90C8)],
          ).createShader(r),
      );
    }
  }

  /// Dua potong selotip kertas bergaris di sudut.
  void _tape(Canvas canvas, Size size) {
    for (final (x, turn) in [(46.0, -.07), (size.width - 46, .06)]) {
      final r = Rect.fromCenter(center: Offset.zero, width: 74, height: 19);
      canvas
        ..save()
        ..translate(x, 10)
        ..rotate(turn)
        ..drawRect(r, Paint()..color = const Color(0xFFFFC65C))
        ..clipRect(r);
      final stripe = Paint()
        ..color = const Color(0xFFF08A3C)
        ..strokeWidth = 4;
      for (var i = -50.0; i < 50; i += 11) {
        canvas.drawLine(Offset(i, 12), Offset(i + 14, -12), stripe);
      }
      canvas.restore();
    }
  }

  /// Pita melintang dengan simpul di tengah.
  void _ribbon(Canvas canvas, Size size) {
    final light = Color.lerp(accent, Colors.white, .72)!;
    final deep = Color.lerp(accent, Colors.white, .45)!;
    final cx = size.width / 2;
    canvas.drawRect(
      // Kiri: menyusul lengkung sudut kelopak sampulnya.
      Rect.fromLTRB(13, _y - 3, size.width, _y + 3),
      Paint()..color = light,
    );
    for (final s in [-1.0, 1.0]) {
      canvas
        ..drawPath(
          Path()
            ..moveTo(cx, _y)
            ..cubicTo(
              cx + s * 12,
              _y - 18,
              cx + s * 32,
              _y - 20,
              cx + s * 30,
              _y - 3,
            )
            ..cubicTo(cx + s * 30, _y + 7, cx + s * 14, _y + 6, cx, _y),
          Paint()..color = light,
        )
        ..drawPath(
          Path()
            ..moveTo(cx, _y)
            ..cubicTo(
              cx + s * 10,
              _y - 9,
              cx + s * 22,
              _y - 12,
              cx + s * 22,
              _y - 4,
            )
            ..cubicTo(cx + s * 20, _y + 2, cx + s * 10, _y + 2, cx, _y),
          Paint()..color = deep,
        );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, _y - 1), width: 11, height: 13),
        const Radius.circular(4),
      ),
      Paint()..color = deep,
    );
  }

  /// Gulungan plastik tebal berwarna-warni.
  void _coils(Canvas canvas, Size size) {
    const colors = [Color(0xFFFFD25E), Color(0xFFFF9B85), Color(0xFFFFFFFF)];
    final n = math.max(3, ((size.width - 88) / 40).round());
    final step = (size.width - 88) / n;
    for (var i = 0; i <= n; i++) {
      final x = 44 + step * i;
      canvas
        ..drawCircle(
          Offset(x, _y + 2),
          7,
          Paint()..color = const Color(0x59000000),
        )
        ..drawRRect(
          RRect.fromLTRBR(x - 5, 0, x + 5, _y + 4, const Radius.circular(5)),
          Paint()..color = colors[i % colors.length],
        )
        ..drawRRect(
          RRect.fromLTRBR(x - 2.8, 3, x - .8, _y - 3, const Radius.circular(1)),
          Paint()..color = const Color(0x8CFFFFFF),
        );
    }
  }

  @override
  bool shouldRepaint(covariant BindingPainter o) =>
      o.binding != binding || o.accent != accent;
}
