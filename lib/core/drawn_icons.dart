import 'package:material_ui/material_ui.dart';

import 'ph.dart';

/// Ikon buatan sendiri untuk hal yang khas Indonesia dan tidak ada di Phosphor
/// (galon, elpiji 3 kg, token listrik, ketupat, dan lain-lain).
///
/// Digambar pada bidang 256 x 256 dengan aturan yang sama dengan Phosphor
/// supaya serasi saat berdampingan: garis setebal 16, ujung dan sudut bulat,
/// isi di belakang garis sebagai lapisan duotone, ruang tepi minimal 24.
class DrawnIcon extends Duo {
  const DrawnIcon(this.draw)
    : super(
        // Cadangan (tiga titik) bila ada yang membaca glyph langsung. Harus ada
        // di font subset, kalau tidak build rilis gagal.
        const IconData(0xe205, fontFamily: 'PhosphorDuotone'),
        const IconData(0xe204, fontFamily: 'PhosphorDuotone'),
      );

  /// Mengisi [fill] (lapisan belakang) dan [line] (garis depan).
  final void Function(Path fill, Path line) draw;
}

class DrawnIconPainter extends CustomPainter {
  const DrawnIconPainter(this.icon, this.color, this.fillColor);
  final DrawnIcon icon;
  final Color color, fillColor;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Path(), line = Path();
    icon.draw(fill, line);
    canvas
      ..save()
      ..scale(size.width / 256, size.height / 256)
      ..drawPath(fill, Paint()..color = fillColor)
      ..drawPath(
        line,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 16
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(DrawnIconPainter old) =>
      old.icon != icon || old.color != color || old.fillColor != fillColor;
}

/// Daftar ikon buatan sendiri.
abstract final class Drawn {
  static const galon = DrawnIcon(_galon);
  static const elpiji = DrawnIcon(_elpiji);
  static const helm = DrawnIcon(_helm);
  static const token = DrawnIcon(_token);
  static const amplop = DrawnIcon(_amplop);
  static const ketupat = DrawnIcon(_ketupat);
  static const arisan = DrawnIcon(_arisan);
  static const asisten = DrawnIcon(_asisten);
}

void _seg(Path p, double x1, double y1, double x2, double y2) => p
  ..moveTo(x1, y1)
  ..lineTo(x2, y2);

RRect _box(double l, double t, double r, double b, double radius) =>
    RRect.fromLTRBR(l, t, r, b, Radius.circular(radius));

/// Galon air: leher bertutup, bahu melebar, dua gelang badan, isi air.
void _galon(Path fill, Path line) {
  final body = Path()
    ..moveTo(104, 56)
    ..lineTo(104, 72)
    ..cubicTo(80, 80, 60, 92, 60, 120)
    ..lineTo(60, 208)
    ..arcToPoint(
      const Offset(76, 224),
      radius: const Radius.circular(16),
      clockwise: false,
    )
    ..lineTo(180, 224)
    ..arcToPoint(
      const Offset(196, 208),
      radius: const Radius.circular(16),
      clockwise: false,
    )
    ..lineTo(196, 120)
    ..cubicTo(196, 92, 176, 80, 152, 72)
    ..lineTo(152, 56);
  fill.addPath(
    Path.combine(
      PathOperation.intersect,
      Path.from(body)..close(),
      Path()..addRect(const Rect.fromLTRB(0, 136, 256, 256)),
    ),
    Offset.zero,
  );
  line
    ..addPath(body, Offset.zero)
    ..addRRect(_box(96, 32, 160, 56, 8));
  _seg(line, 60, 136, 196, 136);
  _seg(line, 60, 180, 196, 180);
}

/// Elpiji 3 kg: tabung pendek membulat, pelindung katup, cincin kaki.
void _elpiji(Path fill, Path line) {
  final tank = _box(48, 88, 208, 208, 52);
  fill.addRRect(tank);
  line
    ..addRRect(tank)
    ..moveTo(84, 88)
    ..lineTo(84, 48)
    ..arcToPoint(const Offset(100, 32), radius: const Radius.circular(16))
    ..lineTo(156, 32)
    ..arcToPoint(const Offset(172, 48), radius: const Radius.circular(16))
    ..lineTo(172, 88);
  _seg(line, 128, 64, 128, 88);
  _seg(line, 48, 148, 208, 148);
  _seg(line, 88, 226, 168, 226);
}

/// Helm ojek: batok, kaca depan, garis strip.
void _helm(Path fill, Path line) {
  final shell = Path()
    ..moveTo(32, 176)
    ..lineTo(32, 136)
    ..arcToPoint(const Offset(224, 136), radius: const Radius.circular(96))
    ..lineTo(224, 192)
    ..arcToPoint(const Offset(208, 208), radius: const Radius.circular(16))
    ..lineTo(64, 208)
    ..arcToPoint(const Offset(32, 176), radius: const Radius.circular(32))
    ..close();
  final visor = Path()
    ..moveTo(220, 112)
    ..lineTo(136, 112)
    ..arcToPoint(
      const Offset(120, 128),
      radius: const Radius.circular(16),
      clockwise: false,
    )
    ..lineTo(120, 144)
    ..arcToPoint(
      const Offset(144, 168),
      radius: const Radius.circular(24),
      clockwise: false,
    )
    ..lineTo(224, 168);
  fill.addPath(
    Path.combine(PathOperation.difference, shell, Path.from(visor)..close()),
    Offset.zero,
  );
  line
    ..addPath(shell, Offset.zero)
    ..addPath(visor, Offset.zero);
}

/// Token listrik: meteran prabayar dengan layar dan kilat.
void _token(Path fill, Path line) {
  final box = _box(48, 32, 208, 224, 20);
  fill.addRRect(box);
  line
    ..addRRect(box)
    ..addRRect(_box(80, 64, 176, 104, 8))
    ..moveTo(138, 128)
    ..lineTo(108, 164)
    ..lineTo(148, 164)
    ..lineTo(118, 200);
}

/// Amplop kondangan: uang menyembul dari amplop terbuka.
void _amplop(Path fill, Path line) {
  final pocket = Path()
    ..moveTo(32, 112)
    ..lineTo(128, 168)
    ..lineTo(224, 112)
    ..lineTo(224, 208)
    ..arcToPoint(const Offset(208, 224), radius: const Radius.circular(16))
    ..lineTo(48, 224)
    ..arcToPoint(const Offset(32, 208), radius: const Radius.circular(16))
    ..close();
  fill.addPath(pocket, Offset.zero);
  line
    ..addPath(pocket, Offset.zero)
    ..moveTo(64, 130)
    ..lineTo(64, 48)
    ..arcToPoint(const Offset(80, 32), radius: const Radius.circular(16))
    ..lineTo(176, 32)
    ..arcToPoint(const Offset(192, 48), radius: const Radius.circular(16))
    ..lineTo(192, 130)
    ..addOval(Rect.fromCircle(center: const Offset(128, 88), radius: 24));
}

/// Ketupat: anyaman belah ketupat dengan gantungan dan juntaian janur.
void _ketupat(Path fill, Path line) {
  final d = Path()
    ..moveTo(128, 52)
    ..lineTo(212, 136)
    ..lineTo(128, 220)
    ..lineTo(44, 136)
    ..close();
  // Dua petak bersilang memberi kesan anyaman.
  fill
    ..addPolygon(const [
      Offset(128, 52),
      Offset(170, 94),
      Offset(128, 136),
      Offset(86, 94),
    ], true)
    ..addPolygon(const [
      Offset(128, 136),
      Offset(170, 178),
      Offset(128, 220),
      Offset(86, 178),
    ], true);
  line.addPath(d, Offset.zero);
  _seg(line, 86, 94, 170, 178);
  _seg(line, 170, 94, 86, 178);
  line
    ..moveTo(128, 52)
    ..cubicTo(96, 44, 100, 20, 128, 24)
    ..moveTo(128, 220)
    ..cubicTo(140, 236, 156, 236, 168, 228);
}

/// Arisan: koin di tengah, dua panah berputar tanda bergiliran.
void _arisan(Path fill, Path line) {
  const center = Offset(128, 128);
  final coin = Rect.fromCircle(center: center, radius: 40);
  final ring = Rect.fromCircle(center: center, radius: 92);
  fill.addOval(coin);
  line
    ..addOval(coin)
    ..addArc(ring, 3.45, 2.35)
    ..addArc(ring, .31, 2.35);
  _seg(line, 128, 118, 128, 138);
  // Kepala panah di ujung tiap busur.
  line
    ..moveTo(216, 48)
    ..lineTo(209, 84)
    ..lineTo(172, 80)
    ..moveTo(40, 208)
    ..lineTo(47, 172)
    ..lineTo(84, 176);
}

/// Asisten: balon percakapan berisi tiga batang grafik (menjawab soal uang).
void _asisten(Path fill, Path line) {
  final bubble = Path()
    ..moveTo(56, 40)
    ..lineTo(200, 40)
    ..arcToPoint(const Offset(224, 64), radius: const Radius.circular(24))
    ..lineTo(224, 168)
    ..arcToPoint(const Offset(200, 192), radius: const Radius.circular(24))
    ..lineTo(112, 192)
    ..lineTo(72, 226)
    ..lineTo(72, 192)
    ..lineTo(56, 192)
    ..arcToPoint(const Offset(32, 168), radius: const Radius.circular(24))
    ..lineTo(32, 64)
    ..arcToPoint(const Offset(56, 40), radius: const Radius.circular(24))
    ..close();
  fill.addPath(bubble, Offset.zero);
  line.addPath(bubble, Offset.zero);
  _seg(line, 88, 148, 88, 124);
  _seg(line, 128, 148, 128, 84);
  _seg(line, 168, 148, 168, 104);
}
