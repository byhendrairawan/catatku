import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'icon_art.dart';

/// Satu lapisan ikon: bentuk terisi, atau garis bila [width] tidak nol.
class IconLayer {
  const IconLayer(this.slot, this.width, this.path);

  /// Kode warna, lihat COLORS di tool/gen_icon_art.py.
  final String slot;
  final double width;
  final Path path;
}

final _layers = <String, List<IconLayer>>{};

/// Lapisan ikon [key]; kunci yang tidak dikenal memakai tiga titik.
List<IconLayer> iconLayers(String key) => _layers[key] ??= [
  for (final l in (appIcons[key] ?? appIcons['dots']!).split(';')) _layer(l),
];

IconLayer _layer(String src) {
  final bar = src.indexOf('|');
  final head = src.substring(0, bar).split('@');
  var path = parseSvgPath(src.substring(bar + 1));
  if (head.length > 1) {
    final [a, cx, cy] = head[1].split(',').map(double.parse).toList();
    path = path.transform(
      (Matrix4.translationValues(cx, cy, 0)
            ..rotateZ(a * math.pi / 180)
            ..multiply(Matrix4.translationValues(-cx, -cy, 0)))
          .storage,
    );
  }
  final w = head[0].substring(1);
  return IconLayer(head[0][0], w.isEmpty ? 0 : double.parse(w), path);
}

final _token = RegExp(r'[A-Za-z]|-?(?:\d+\.?\d*|\.\d+)');

/// Membaca jalur SVG (perintah M L H V C S Q T A Z, mutlak dan relatif).
@visibleForTesting
Path parseSvgPath(String d) {
  final t = [for (final m in _token.allMatches(d)) m[0]!];
  final p = Path();
  var i = 0, x = 0.0, y = 0.0, sx = 0.0, sy = 0.0, cmd = 'M';
  // Titik kendali terakhir, dicerminkan oleh S (kubik) dan T (kuadrat).
  var qx = 0.0, qy = 0.0, last = ' ';
  double n() => double.parse(t[i++]);
  while (i < t.length) {
    final c = t[i].codeUnitAt(0);
    if (c >= 65) cmd = t[i++];
    final rel = cmd.codeUnitAt(0) >= 97;
    double nx() => n() + (rel ? x : 0);
    double ny() => n() + (rel ? y : 0);
    switch (cmd.toUpperCase()) {
      case 'M':
        x = nx();
        y = ny();
        sx = x;
        sy = y;
        p.moveTo(x, y);
        // Pasangan angka berikutnya berarti garis.
        cmd = rel ? 'l' : 'L';
      case 'L':
        x = nx();
        y = ny();
        p.lineTo(x, y);
      case 'H':
        x = nx();
        p.lineTo(x, y);
      case 'V':
        y = ny();
        p.lineTo(x, y);
      case 'C':
        final a = nx(), b = ny();
        qx = nx();
        qy = ny();
        x = nx();
        y = ny();
        p.cubicTo(a, b, qx, qy, x, y);
      case 'S':
        final a = 'CS'.contains(last) ? 2 * x - qx : x;
        final b = 'CS'.contains(last) ? 2 * y - qy : y;
        qx = nx();
        qy = ny();
        x = nx();
        y = ny();
        p.cubicTo(a, b, qx, qy, x, y);
      case 'Q':
        qx = nx();
        qy = ny();
        x = nx();
        y = ny();
        p.quadraticBezierTo(qx, qy, x, y);
      case 'T':
        qx = 'QT'.contains(last) ? 2 * x - qx : x;
        qy = 'QT'.contains(last) ? 2 * y - qy : y;
        x = nx();
        y = ny();
        p.quadraticBezierTo(qx, qy, x, y);
      case 'A':
        final r = Radius.elliptical(n(), n());
        final turn = n(), large = n() != 0, sweep = n() != 0;
        x = nx();
        y = ny();
        p.arcToPoint(
          Offset(x, y),
          radius: r,
          rotation: turn,
          largeArc: large,
          clockwise: sweep,
        );
      case 'Z':
        p.close();
        x = sx;
        y = sy;
      default:
        throw FormatException('perintah jalur $cmd', d);
    }
    last = cmd.toUpperCase();
  }
  return p;
}

const _white = Color(0xFFFFFFFF);
const _accents = {
  'g': Color(0xFFFFC83D),
  'G': Color(0xFFE9A319),
  'O': Color(0xFFFF9A3C),
  'r': Color(0xFFFF6B5C),
  'l': Color(0xFF4CC48A),
  'k': Color(0xFF7FD0FF),
  'b': Color(0xFFA9643B),
  'p': Color(0xFFFFB0C0),
  'n': Color(0xFF2B3252),
};

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

/// Warna satu lapisan di atas kotak berwarna [tile]. Aksen yang nyaris sewarna
/// dengan kotaknya (hati merah di kotak oranye) dipucatkan supaya tidak hilang.
@visibleForTesting
Color iconSlotColor(String slot, Color tile) {
  if (slot == 'w') return _white;
  if (slot == 's') return Color.lerp(_white, tile, .3)!;
  if (slot == 'd') return Color.lerp(const Color(0xFF14163A), tile, .4)!;
  final c = _accents[slot]!;
  if (slot == 'n' || _contrast(c, tile) >= 1.7) return c;
  final gap =
      (HSLColor.fromColor(c).hue - HSLColor.fromColor(tile).hue).abs() % 360;
  if (math.min(gap, 360 - gap) > 36) return c;
  return Color.lerp(c, _white, slot == 'G' ? .45 : .62)!;
}

final _pictures = <(String, int, bool), ui.Picture>{};

/// Ikon digambar sekali per warna lalu dipakai ulang sebagai rekaman, jadi
/// daftar panjang tetap ringan saat digulir.
ui.Picture _pictureOf(String key, Color color, bool mono) {
  final id = (key, color.toARGB32(), mono);
  final hit = _pictures[id];
  if (hit != null) return hit;
  if (_pictures.length > 600) _pictures.clear();
  const box = Rect.fromLTWH(0, 0, 48, 48);
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec, box);
  // Satu warna: tiap lapisan menggantikan yang di bawahnya, dan bagian gelap
  // menjadi lubang. Warna pertama menjadi badan ikon yang pekat, sehingga bentuknya tetap terbaca di latar apa pun.
  if (mono) canvas.saveLayer(box, Paint());
  final main = iconLayers(key)
      .map((l) => l.slot)
      .firstWhere((s) => !'sdn'.contains(s), orElse: () => 'w');
  for (final l in iconLayers(key)) {
    final paint = Paint();
    if (mono) {
      paint
        ..blendMode = l.slot == 'd' || l.slot == 'n'
            ? BlendMode.clear
            : BlendMode.src
        ..color = l.slot == main
            ? color
            : color.withValues(alpha: color.a * (l.slot == 's' ? .6 : .42));
    } else if (l.slot == 'w' && l.width == 0) {
      // Putih menghangat sedikit ke bawah supaya bentuk besar tidak datar.
      paint.shader = LinearGradient(
        colors: [_white, Color.lerp(_white, color, .16)!],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(box);
    } else {
      paint.color = iconSlotColor(l.slot, color);
    }
    if (l.width > 0) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = l.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
    }
    canvas.drawPath(l.path, paint);
  }
  if (mono) canvas.restore();
  return _pictures[id] = rec.endRecording();
}

/// Ikon Catatku. Bawaannya satu warna; [ArtIcon.onTile] menggambarnya penuh
/// warna untuk diletakkan di atas kotak berwarna.
class ArtIcon extends StatelessWidget {
  const ArtIcon(this.icon, {super.key, this.size = 24, this.color})
    : tile = null;
  const ArtIcon.onTile(
    this.icon, {
    super.key,
    this.size = 24,
    required this.tile,
  }) : color = null;

  final String icon;
  final double size;
  final Color? color, tile;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _ArtPainter(
      icon,
      tile ?? color ?? IconTheme.of(context).color ?? const Color(0xFF000000),
      mono: tile == null,
    ),
  );
}

class _ArtPainter extends CustomPainter {
  const _ArtPainter(this.icon, this.color, {required this.mono});
  final String icon;
  final Color color;
  final bool mono;

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..save()
    ..scale(size.width / 48, size.height / 48)
    ..drawPicture(_pictureOf(icon, color, mono))
    ..restore();

  @override
  bool shouldRepaint(_ArtPainter o) =>
      o.icon != icon || o.color != color || o.mono != mono;
}
