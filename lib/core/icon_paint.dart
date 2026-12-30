import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'icon_art.dart';
import 'theme.dart';

/// Paket ikon tema: gambar khasnya, warnanya, dan cara menggambarnya.
enum IconPack {
  /// Guntingan kertas berlapis: bayangan jatuh dan tepi potongan yang terang.
  /// Di mode gelap: kertas biru malam bergaris emas.
  kertas(kertasIcons, {
    'w': Color(0xFFFFF8EC),
    'g': Color(0xFFF4C463),
    'G': Color(0xFFDB9C3F),
    'O': Color(0xFFEE9F62),
    'r': Color(0xFFDE7463),
    'l': Color(0xFF63A98E),
    'k': Color(0xFF8FC5D2),
    'b': Color(0xFF9C6B4E),
    'p': Color(0xFFF2B7AE),
    'n': Color(0xFF1D4650),
    'h': Color(0x290F2A30),
  }),

  /// Cetak kayu ukiyo-e: bidang warna rata, garis tinta, dan gradasi bokashi
  /// di atas kertas washi.
  jepang(jepangIcons, {
    'w': Color(0xFFFBF3DF),
    'g': Color(0xFFE9B044),
    'G': Color(0xFFC98A2C),
    'O': Color(0xFFE38A4B),
    'r': Color(0xFFCF4630),
    'l': Color(0xFF6B9A6C),
    'k': Color(0xFF6797B8),
    'b': Color(0xFF94623F),
    'p': Color(0xFFF0AFA6),
    'n': Color(0xFF1B2740),
    'h': Color(0x261B2740),
  }),

  /// Batik tulis dan tatah sungging: warna soga dan nila, garis tinta, dan
  /// tepi krem seperti bekas malam canting.
  jawa(jawaIcons, {
    'w': Color(0xFFFDF2D6),
    'g': Color(0xFFE9B44C),
    'G': Color(0xFFBD7F2B),
    'O': Color(0xFFDC7F3C),
    'r': Color(0xFFB8371F),
    'l': Color(0xFF6D8B45),
    'k': Color(0xFF5F93A8),
    'b': Color(0xFF7A4524),
    'p': Color(0xFFEAB29A),
    'n': Color(0xFF24130B),
    'h': Color(0x2624130B),
  });

  const IconPack(this.art, this.colors);

  /// Gambar khas paket ini. Kunci lain memakai [appIcons].
  final Map<String, String> art;
  final Map<String, Color> colors;

  /// Paket tema yang sedang dipakai.
  static IconPack of(BuildContext context) =>
      Theme.of(context).extension<AppColors>()?.look.pack ?? kertas;
}

/// Satu lapisan ikon: bentuk terisi, atau garis bila [width] tidak nol.
class IconLayer {
  const IconLayer(this.slot, this.width, this.path);

  /// Kode warna, lihat COLORS di tool/gen_icon_art.py.
  final String slot;
  final double width;
  final Path path;
}

final _layers = <(String, IconPack), List<IconLayer>>{};

/// Lapisan ikon [key]; kunci yang tidak dikenal memakai tiga titik.
List<IconLayer> iconLayers(String key, [IconPack pack = IconPack.kertas]) =>
    _layers[(key, pack)] ??= [
      for (final l
          in (pack.art[key] ?? appIcons[key] ?? appIcons['dots']!).split(';'))
        _layer(l),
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
const _box = Rect.fromLTWH(0, 0, 48, 48);

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

/// Warna satu lapisan di atas kotak berwarna [tile]. Aksen yang nyaris sewarna
/// dengan kotaknya (hati merah di kotak oranye) dipucatkan supaya tidak hilang.
/// Paket cetak kayu dan batik tidak perlu itu: garis tepinya sudah memisahkan.
@visibleForTesting
Color iconSlotColor(
  String slot,
  Color tile, [
  IconPack pack = IconPack.kertas,
]) {
  final white = pack.colors['w']!;
  if (slot == 's') return Color.lerp(white, tile, .3)!;
  if (slot == 'd') return Color.lerp(pack.colors['n'], tile, .35)!;
  final c = pack.colors[slot]!;
  if (pack != IconPack.kertas ||
      'wnh'.contains(slot) ||
      _contrast(c, tile) >= 1.7) {
    return c;
  }
  final gap =
      (HSLColor.fromColor(c).hue - HSLColor.fromColor(tile).hue).abs() % 360;
  if (math.min(gap, 360 - gap) > 50) return c;
  return Color.lerp(c, white, slot == 'G' ? .45 : .62)!;
}

/// Warna kotak ikon untuk warna tersimpan: rona permatanya diredam menjadi
/// warna kertas (paket kertas) atau tinta cetak (paket Jepang).
@visibleForTesting
Color iconTileColor(int stored, IconPack pack, {required bool dark}) {
  final h = HSLColor.fromColor(jewelOf(stored));
  final flat = h.withSaturation(math.min(h.saturation, .58));
  return switch ((pack, dark)) {
    (IconPack.kertas, false) => flat.withLightness(.5).toColor(),
    (IconPack.kertas, true) => Color.lerp(
      const Color(0xFF131C2D),
      flat.withLightness(.5).toColor(),
      .46,
    )!,
    // Tinta mineral: nila, terakota, lumut. Tidak ada warna neon.
    (IconPack.jepang, _) => Color.lerp(
      h.withSaturation(math.min(h.saturation, .44)).withLightness(.5).toColor(),
      const Color(0xFF6B5A3C),
      dark ? .3 : .14,
    )!,
    // Pewarna alam: nila, soga, mengkudu, tingi.
    (IconPack.jawa, _) => Color.lerp(
      h
          .withSaturation(math.min(h.saturation, .5))
          .withLightness(dark ? .28 : .36)
          .toColor(),
      const Color(0xFF4A2412),
      dark ? .3 : .16,
    )!,
  };
}

/// Cara menggambar satu ikon.
enum _Mode {
  /// Satu warna, badannya terisi.
  solid,

  /// Satu warna, garis luarnya saja.
  line,

  /// Penuh warna di atas kotaknya.
  tile,
}

typedef _Key = (String, Color, _Mode, IconPack, bool, double);
final _pictures = <_Key, ui.Picture>{};

/// Ikon digambar sekali per warna lalu dipakai ulang sebagai rekaman, jadi
/// daftar panjang tetap ringan saat digulir.
ui.Picture _pictureOf(_Key id) {
  final hit = _pictures[id];
  if (hit != null) return hit;
  if (_pictures.length > 600) _pictures.clear();
  final (key, color, mode, pack, dark, corner) = id;
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec, _box);
  final layers = iconLayers(key, pack);
  switch (mode) {
    case _Mode.solid:
      _solid(canvas, layers, color);
    case _Mode.line:
      _line(canvas, layers, color);
    case _Mode.tile:
      final frame = _frame(pack, 48 * corner, 0);
      canvas
        ..save()
        ..clipPath(frame);
      switch (pack) {
        case IconPack.kertas:
          _paperTile(canvas, color, dark: dark);
        case IconPack.jepang:
          _printTile(canvas, color, dark: dark);
        case IconPack.jawa:
          _batikTile(canvas, color, dark: dark);
      }
      const k = .72;
      canvas
        ..save()
        ..translate(24 - 24 * k, 24 - 24 * k)
        ..scale(k);
      switch (pack) {
        case IconPack.kertas:
          _paperIcon(canvas, layers, color, dark: dark);
        case IconPack.jepang:
          _printIcon(canvas, layers, color);
        case IconPack.jawa:
          _batikIcon(canvas, layers, color);
      }
      canvas
        ..restore()
        ..restore();
      final (edge, w) = switch ((pack, dark)) {
        (IconPack.kertas, false) => (const Color(0x59FFFFFF), 1.2),
        (IconPack.kertas, true) => (const Color(0x8CD9A860), 1.2),
        (IconPack.jepang, false) => (const Color(0xD91B2740), 1.8),
        (IconPack.jepang, true) => (const Color(0x73E9DCC6), 1.8),
        (IconPack.jawa, false) => (const Color(0xFFB98236), 1.8),
        (IconPack.jawa, true) => (const Color(0xB3D9A349), 1.6),
      };
      canvas.drawPath(_frame(pack, 48 * corner, w / 2), _pen(w)..color = edge);
  }
  return _pictures[id] = rec.endRecording();
}

/// Bentuk kotak ikon, dikecilkan [inset]. Paket batik bersudut takik seperti
/// bingkai ukiran Jawa.
Path _frame(IconPack pack, double corner, double inset) {
  final r = _box.deflate(inset);
  if (pack != IconPack.jawa) {
    return Path()..addRRect(
      RRect.fromRectAndRadius(r, Radius.circular(math.max(0, corner - inset))),
    );
  }
  final q = Radius.circular(corner);
  return Path()
    ..moveTo(r.left + corner, r.top)
    ..lineTo(r.right - corner, r.top)
    ..arcToPoint(Offset(r.right, r.top + corner), radius: q, clockwise: false)
    ..lineTo(r.right, r.bottom - corner)
    ..arcToPoint(
      Offset(r.right - corner, r.bottom),
      radius: q,
      clockwise: false,
    )
    ..lineTo(r.left + corner, r.bottom)
    ..arcToPoint(Offset(r.left, r.bottom - corner), radius: q, clockwise: false)
    ..lineTo(r.left, r.top + corner)
    ..arcToPoint(Offset(r.left + corner, r.top), radius: q, clockwise: false)
    ..close();
}

Paint _pen(double w) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

Paint _brush(IconLayer l) => l.width > 0 ? _pen(l.width) : Paint();

/// Satu warna: tiap lapisan menggantikan yang di bawahnya, dan bagian gelap
/// menjadi lubang. Warna pertama menjadi badan ikon yang pekat, sehingga
/// bentuknya tetap terbaca di latar apa pun.
void _solid(Canvas canvas, List<IconLayer> layers, Color color) {
  canvas.saveLayer(_box, Paint());
  final main = layers
      .map((l) => l.slot)
      .firstWhere((s) => !'sdnh'.contains(s), orElse: () => 'w');
  final under = <Path>[];
  for (final l in layers) {
    final hole = 'dn'.contains(l.slot) && _covered(l, under);
    canvas.drawPath(
      l.path,
      _brush(l)
        ..blendMode = hole ? BlendMode.clear : BlendMode.src
        ..color = l.slot == main || (!hole && 'dn'.contains(l.slot))
            ? color
            : color.withValues(
                alpha: color.a * ('sh'.contains(l.slot) ? .6 : .42),
              ),
    );
    if (l.width == 0) under.add(l.path);
  }
  canvas.restore();
}

/// Bagian gelap yang berdiri sendiri (ujung kuas, atap) bukan lubang.
bool _covered(IconLayer l, List<Path> under) {
  final b = l.path.getBounds();
  var inside = 0, hit = 0;
  for (var i = 1; i < 8; i++) {
    for (var j = 1; j < 8; j++) {
      final p = b.topLeft + Offset(b.width * i / 8, b.height * j / 8);
      if (l.width == 0 && !l.path.contains(p)) continue;
      inside++;
      if (under.any((u) => u.contains(p))) hit++;
    }
  }
  return inside == 0 || hit > inside * .2;
}

/// Garis luar saja, seperti papan garis cetak kayu. Lapisan atas menghapus
/// garis di bawahnya.
void _line(Canvas canvas, List<IconLayer> layers, Color color) {
  canvas.saveLayer(_box, Paint());
  for (final l in layers) {
    if (l.slot == 'h') continue;
    if (l.width == 0) {
      canvas.drawPath(l.path, Paint()..blendMode = BlendMode.clear);
    }
    canvas.drawPath(
      l.path,
      _pen(l.width == 0 ? 2.6 : math.min(l.width, 2.6))
        ..blendMode = BlendMode.src
        ..color = color,
    );
  }
  canvas.restore();
}

/// Kertas berwarna dengan dua bukit di kakinya, sama dengan latar temanya.
void _paperTile(Canvas canvas, Color tile, {required bool dark}) {
  canvas.drawRect(_box, Paint()..color = tile);
  const gold = Color(0xFFE6B871), deep = Color(0xFF12303A);
  for (final (i, d) in const [
    'M0 31Q9 24 19 29T36 28T48 25V48H0z',
    'M0 40Q12 35 24 39T48 36V48H0z',
  ].indexed) {
    final p = _hills[i] ??= parseSvgPath(d);
    canvas
      ..drawPath(
        p,
        Paint()..color = Color.lerp(tile, deep, dark ? .34 : .13 + i * .1)!,
      )
      ..drawPath(
        p,
        _pen(dark ? .8 : 1)
          ..color = dark
              ? gold.withValues(alpha: .5)
              : _white.withValues(alpha: .3),
      );
  }
}

final _hills = <int, Path>{};

/// Tiap lapisan seperti potongan kertas: bayangan di bawahnya dan tepi terang.
void _paperIcon(
  Canvas canvas,
  List<IconLayer> layers,
  Color tile, {
  required bool dark,
}) {
  final edge = dark ? const Color(0x99F0CB8B) : const Color(0x73FFFFFF);
  for (final l in layers) {
    if (l.slot != 'h') {
      for (final (d, a) in const [(2.6, .1), (1.3, .16)]) {
        canvas.drawPath(
          l.path.shift(Offset(d * .3, d)),
          _brush(l)
            ..color = const Color(0xFF0B2229)
                .withValues(alpha: dark ? a * 2 : a),
        );
      }
    }
    canvas.drawPath(l.path, _brush(l)..color = iconSlotColor(l.slot, tile));
    if (l.width == 0 && l.slot != 'h') {
      canvas.drawPath(l.path, _pen(.8)..color = edge);
    }
  }
}

/// Lembar washi dengan bokashi: warna pekat di atas yang memudar ke bawah.
void _printTile(Canvas canvas, Color tile, {required bool dark}) {
  final paper = dark ? const Color(0xFF2B231D) : const Color(0xFFF8EDD5);
  canvas
    ..drawRect(_box, Paint()..color = paper)
    ..drawRect(
      _box,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, .3, 1],
          colors: [tile, tile, Color.lerp(paper, tile, .16)!],
        ).createShader(_box),
    );
}

/// Bidang warna rata dengan garis tinta yang menebal ke kanan bawah.
void _printIcon(Canvas canvas, List<IconLayer> layers, Color tile) {
  const ink = Color(0xFF1B2740);
  const swell = Offset(.7, .9);
  for (final l in layers) {
    if (l.slot != 'h') {
      final fill = l.width == 0;
      canvas
        ..drawPath(
          l.path.shift(swell),
          (fill ? _pen(1.6) : _pen(l.width + 2))..color = ink,
        )
        ..drawPath(l.path, (fill ? _pen(2) : _pen(l.width + 2))..color = ink);
    }
    canvas.drawPath(
      l.path,
      _brush(l)..color = iconSlotColor(l.slot, tile, IconPack.jepang),
    );
  }
}

/// Kain bermotif kawung samar.
void _batikTile(Canvas canvas, Color tile, {required bool dark}) {
  canvas.drawRect(_box, Paint()..color = tile);
  final pen = _pen(.9)
    ..color = const Color(0xFFF6D98F).withValues(alpha: dark ? .16 : .24);
  for (var x = 0; x < 4; x++) {
    for (var y = 0; y < 4; y++) {
      canvas
        ..save()
        ..translate(6.0 + x * 12, 6.0 + y * 12)
        ..rotate((x + y).isEven ? math.pi / 4 : -math.pi / 4)
        ..drawOval(
          Rect.fromCenter(center: Offset.zero, width: 14.5, height: 8),
          pen,
        )
        ..restore();
    }
  }
}

/// Bidang warna bergaris tinta, dikelilingi tepi krem bekas malam.
void _batikIcon(Canvas canvas, List<IconLayer> layers, Color tile) {
  for (final l in layers) {
    if (l.slot == 'h') continue;
    canvas.drawPath(
      l.path,
      _pen((l.width == 0 ? 0 : l.width) + 5)..color = const Color(0xFFFBE9BF),
    );
  }
  for (final l in layers) {
    if (l.slot != 'h') {
      canvas.drawPath(
        l.path,
        _pen(l.width == 0 ? 2 : l.width + 1.6)..color = const Color(0xFF24130B),
      );
    }
    canvas.drawPath(
      l.path,
      _brush(l)..color = iconSlotColor(l.slot, tile, IconPack.jawa),
    );
  }
}

/// Ikon Celengin dalam satu warna, dengan gambar dari paket ikon tema.
class ArtIcon extends StatelessWidget {
  const ArtIcon(
    this.icon, {
    super.key,
    this.size = 24,
    this.color,
    this.line = false,
    this.moving = false,
  });
  final String icon;
  final double size;
  final Color? color;

  /// Garis luarnya saja.
  final bool line;

  /// Warnanya sedang berubah tiap bingkai, jadi gambarnya tidak disimpan.
  final bool moving;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _ArtPainter((
      icon,
      color ?? IconTheme.of(context).color ?? const Color(0xFF000000),
      line ? _Mode.line : _Mode.solid,
      IconPack.of(context),
      false,
      0,
    ), width: moving ? 0 : size * MediaQuery.devicePixelRatioOf(context)),
  );
}

/// Ikon penuh warna di atas kotaknya, digambar menurut paket ikon tema.
class PackIcon extends StatelessWidget {
  const PackIcon(this.icon, {super.key, required this.color, this.size = 42});
  final String icon;

  /// Warna tersimpan (kategori, dompet, atau fitur).
  final int color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final pack = c.look.pack;
    return CustomPaint(
      size: Size.square(size),
      painter: _ArtPainter((
        icon,
        iconTileColor(color, pack, dark: c.dark),
        _Mode.tile,
        pack,
        c.dark,
        c.look.icon,
      ), width: size * MediaQuery.devicePixelRatioOf(context)),
    );
  }
}

class _ArtPainter extends CustomPainter {
  _ArtPainter(this.id, {this.width = 0}) : super(repaint: _stamps);
  final _Key id;

  /// Lebar ikon dalam piksel layar; 0 berarti selalu digambar dari jalurnya.
  /// Tetap sama selama ikonnya hanya mengecil sebentar karena animasi.
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final stamp = width == 0 ? null : _stamps.of(id, width);
    if (stamp != null) {
      final (image, side) = stamp;
      // Gambarnya lebih lebar dari ikonnya, lihat [_Stamps.margin].
      final k = size.width / side;
      final edge = -_Stamps.margin * size.width / 48;
      canvas.drawImageRect(
        image,
        Offset.zero & Size.square(image.width.toDouble()),
        Offset(edge, edge) & Size.square(image.width * k),
        _smooth,
      );
      return;
    }
    canvas
      ..save()
      ..scale(size.width / 48, size.height / 48)
      ..drawPicture(_pictureOf(id))
      ..restore();
  }

  static final _smooth = Paint()..filterQuality = FilterQuality.medium;

  @override
  bool shouldRepaint(_ArtPainter o) => o.id != id || o.width != width;
}

/// Ikon yang sudah jadi gambar. Satu ikon berisi puluhan jalur yang dihitung
/// ulang di setiap bingkai saat layar digulir; gambarnya cukup ditempel. Selama
/// gambarnya belum siap (atau gagal dibuat), ikonnya digambar dari jalurnya,
/// jadi tidak pernah ada ikon yang kosong.
class _Stamps extends ChangeNotifier {
  /// Batas memori semua gambar ikon.
  static const _most = 12 << 20;

  /// Ruang di sekeliling bidang 48: tepi krem ikon batik sedikit keluar dari
  /// bidangnya dan tidak boleh terpotong.
  static const margin = 4.0;

  static int _full(int side) => (side * (48 + 2 * margin) / 48).ceil();

  /// Gambar dan kapan terakhir dipakai, yang paling lama di depan.
  final _ready = <(_Key, int), (ui.Image, Duration)>{};
  final _clock = Stopwatch()..start();
  final _making = <(_Key, int)>{};
  var _bytes = 0;
  var _told = false;

  /// Gambar [id] selebar [width] piksel layar bila sudah siap, dan berapa
  /// piksel lebar ikonnya di gambar itu.
  (ui.Image, int)? of(_Key id, double width) {
    // Layar biasa: digambar dua kali lebih besar lalu dirapatkan, supaya
    // tepinya tetap halus walau letaknya bukan di piksel bulat.
    final side = width.ceil() * (width > 72 ? 1 : 2);
    if (side <= 0 || side > 512) return null;
    final key = (id, side);
    final hit = _ready.remove(key);
    // Yang baru dipakai pindah ke belakang; yang terdepan dibuang lebih dulu.
    if (hit != null) {
      _ready[key] = (hit.$1, _clock.elapsed);
      return (hit.$1, side);
    }
    if (_making.add(key)) unawaited(_make(key));
    return null;
  }

  Future<void> _make((_Key, int) key) async {
    final (id, side) = key;
    final rec = ui.PictureRecorder();
    Canvas(rec)
      ..scale(side / 48)
      ..translate(margin, margin)
      ..drawPicture(_pictureOf(id));
    final pic = rec.endRecording();
    final full = _full(side);
    try {
      final image = await pic.toImage(full, full);
      _making.remove(key);
      final size = full * full * 4;
      while (_bytes + size > _most) {
        final MapEntry(key: old, value: (picture, used)) = _ready.entries.first;
        // Semuanya sedang tampil: yang ini tetap digambar dari jalurnya,
        // supaya gambar tidak saling menggusur tanpa henti.
        if (_clock.elapsed - used < const Duration(seconds: 2)) {
          image.dispose();
          return;
        }
        _ready.remove(old);
        _bytes -= picture.width * picture.width * 4;
        picture.dispose();
      }
      _ready[key] = (image, _clock.elapsed);
      _bytes += size;
      _tell();
    } catch (_) {
      // Dibiarkan tercatat di [_making]: ikon ini tetap digambar dari jalurnya.
    } finally {
      pic.dispose();
    }
  }

  /// Ikon yang selesai berdekatan diberitahukan sekaligus.
  void _tell() {
    if (_told) return;
    _told = true;
    scheduleMicrotask(() {
      _told = false;
      notifyListeners();
    });
  }
}

final _stamps = _Stamps();
