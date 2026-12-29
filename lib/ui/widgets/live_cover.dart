import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/repository.dart';
import '../../domain/game.dart';
import '../../domain/season.dart';
import 'painting.dart';

/// Suasana hari ini menurut pengaturan pengguna.
Season? seasonFor(Repository? r, [DateTime? now]) =>
    r == null || r.settings.extra['season_off'] == true
    ? null
    : seasonOf(now ?? DateTime.now(), birth: r.profile?.birth);

/// Seperti [seasonFor], tetapi tanpa membocorkan hari lahir pengguna.
Season? publicSeason(Repository? r, [DateTime? now]) =>
    r == null || r.settings.extra['season_off'] == true
    ? null
    : seasonOf(now ?? DateTime.now());

/// Hari yang pernah dicatat, untuk tumbuhnya lukisan.
int recordedDaysOf(Repository r) =>
    r.memo('recorded-days', () => recordedDays(r.allTxns, free: r.freeDays));

/// Lukisan sampul Beranda yang hidup: langitnya mengikuti jam, tanamannya
/// bertambah seiring hari mencatat, dan ada hiasan di hari raya.
class LiveCover extends StatefulWidget {
  const LiveCover({super.key, this.birthday = true});

  /// Boleh menampilkan hiasan ulang tahun pengguna. Tidak di layar kunci, yang
  /// bisa dilihat siapa saja.
  final bool birthday;

  /// Untuk uji dan gambar contoh.
  static DateTime Function() clock = DateTime.now;
  @override
  State<LiveCover> createState() => _LiveCoverState();
}

class _LiveCoverState extends State<LiveCover> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Aplikasi dibuka lagi: harinya mungkin sudah sore.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final r = AppScope.maybeRepo(context);
    final now = LiveCover.clock();
    final part = DayPart.of(now);
    return Stack(
      fit: StackFit.expand,
      children: [
        CoverArt(c.coverArtAt(part), vivid: true),
        CustomPaint(
          painter: GardenPainter(
            stage: r == null ? 0 : gardenStage(recordedDaysOf(r)),
            season: widget.birthday ? seasonFor(r, now) : publicSeason(r, now),
            dark: c.dark,
            style: c.look.style,
            night: c.dark || part == DayPart.night,
          ),
        ),
      ],
    );
  }
}

/// Tanaman dan hiasan di atas lukisan sampul. Digambar di koordinat lukisannya
/// (560 x 300, rata kanan) supaya selalu berdiri di tanahnya.
class GardenPainter extends CustomPainter {
  const GardenPainter({
    required this.stage,
    required this.season,
    required this.dark,
    required this.night,
    required this.style,
  });

  /// Cetak kayu dan batik: tanamannya bergaris tinta. Pohonnya pinus dan
  /// rumahnya beratap ilalang (cetak kayu), atau kelapa dan joglo (batik).
  final CardStyle style;
  final int stage;
  final Season? season;
  final bool dark, night;

  static const _w = 560.0, _h = 300.0;

  Color _tone(int light, int nightly) => Color(night ? nightly : light);

  @override
  void paint(Canvas canvas, Size size) {
    if (stage == 0 && season == null) return;
    final k = math.max(size.width / _w, size.height / _h);
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(size.width - _w * k, (size.height - _h * k) / 2)
      ..scale(k);
    // Tepi atas yang terlihat, di bawah jilid bukunya.
    final top = (_h - size.height / k) / 2 + 20 / k;
    _garden(canvas);
    switch (season) {
      case Season.ramadan:
        _lantern(canvas, 462, top, 26);
        _lantern(canvas, 498, top, 8);
        _lantern(canvas, 538, top, 34);
      case Season.lebaran:
        _ketupat(canvas, 460, top, 24);
        _ketupat(canvas, 500, top, 8);
        _ketupat(canvas, 540, top, 32);
      case Season.agustus:
        _bunting(canvas, top);
      case Season.birthday:
        _balloon(canvas, 470, top + 34, const Color(0xFFFF6B8A));
        _balloon(canvas, 500, top + 18, const Color(0xFFFFC94D));
        _balloon(canvas, 534, top + 36, const Color(0xFF6C8CFF));
      case null:
        break;
    }
    canvas.restore();
  }

  // ------------------------------------------------------------ tanaman

  bool get _print => style != CardStyle.paper;
  bool get _jawa => style == CardStyle.batik;

  /// Di lukisan malam bertema kertas tanahnya mulai lebih ke kiri.
  bool get _far => dark && !_print;
  double get _x0 => _far ? 398 : 466;
  double _ground(double x) =>
      _far ? 230 + (x - 398) * .14 : 206 + (x - 466) * .1;

  void _garden(Canvas canvas) {
    // Yang jauh digambar dulu.
    if (!_jawa) {
      if (stage >= 7) _house(canvas, _x0 + 58);
      if (stage >= 5) _tree(canvas, _x0 + 20, stage >= 6 ? 62 : 38);
    } else if (stage >= 5) {
      // Di tepi, supaya gunungannya tidak tertutup.
      _tree(canvas, _x0 - 7, stage >= 6 ? 54 : 36);
    }
    if (stage >= 4) {
      _bush(canvas, _x0 + 38, 11);
      _bush(canvas, _x0 + 84, 9);
    }
    if (stage >= 2) {
      for (final d in const [2.0, 12.0, 30.0, 48.0, 66.0, 78.0, 90.0]) {
        _grass(canvas, _x0 + d);
      }
    }
    if (stage == 1) _sprout(canvas, _x0 + 24);
    const colors = [0xFFFF7C93, 0xFFFFC24D, 0xFFFFFFFF, 0xFF9B86F0];
    final flowers = switch (stage) {
      < 2 => const <double>[],
      2 => const [22.0, 52.0],
      3 => const [10.0, 28.0, 46.0, 64.0, 82.0],
      _ => const [4.0, 30.0, 47.0, 60.0, 74.0, 92.0],
    };
    for (final (i, d) in flowers.indexed) {
      _flower(canvas, _x0 + d, 13 + (i % 3) * 3, Color(colors[i % 4]));
    }
    if (_jawa && stage >= 7) {
      // Joglo berdiri di lereng depan, di bawah gunungan.
      canvas
        ..save()
        ..translate(524, 254)
        ..scale(.8)
        ..translate(-524, -_ground(524));
      _house(canvas, 524);
      canvas.restore();
    }
    if (stage >= 8) {
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.8
        ..color = _tone(0xFF24474C, 0xFFF3CE8E);
      for (final (x, y, s) in const [
        (52.0, -96.0, 6.0),
        (68.0, -106.0, 5.0),
        (36.0, -108.0, 4.0),
      ]) {
        final o = Offset(_x0 + x, _ground(_x0) + y);
        canvas.drawPath(
          Path()
            ..moveTo(o.dx - s, o.dy - s * .5)
            ..quadraticBezierTo(o.dx - s * .4, o.dy - s * .8, o.dx, o.dy)
            ..quadraticBezierTo(
              o.dx + s * .4,
              o.dy - s * .8,
              o.dx + s,
              o.dy - s * .5,
            ),
          p,
        );
      }
    }
  }

  Paint _stem(double w) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = w
    ..color = _tone(0xFF2F7D5B, 0xFF4F9C86);

  void _sprout(Canvas canvas, double x) {
    final y = _ground(x);
    canvas.drawLine(Offset(x, y), Offset(x, y - 14), _stem(2.4));
    final leaf = Paint()..color = _tone(0xFF57B98A, 0xFF6FC3A4);
    for (final s in const [-1.0, 1.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y - 12)
          ..quadraticBezierTo(x + s * 3, y - 24, x + s * 13, y - 21)
          ..quadraticBezierTo(x + s * 10, y - 11, x, y - 12),
        leaf,
      );
    }
  }

  void _grass(Canvas canvas, double x) {
    final y = _ground(x);
    for (final s in const [-1.0, 0.0, 1.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(x + s * 1.4, y + 1)
          ..quadraticBezierTo(
            x + s * 2,
            y - 5,
            x + s * 5,
            y - 8 - (1 - s.abs()) * 2,
          ),
        _stem(1.5),
      );
    }
  }

  void _flower(Canvas canvas, double x, double h, Color color) {
    final y = _ground(x);
    canvas.drawLine(Offset(x, y), Offset(x, y - h), _stem(1.5));
    final o = Offset(x, y - h);
    final p = Paint()
      ..color = night
          ? Color.lerp(color, const Color(0xFF3B3560), .22)!
          : color;
    for (var i = 0; i < 5; i++) {
      final a = i * math.pi * 2 / 5 - math.pi / 2;
      canvas.drawCircle(o + Offset(math.cos(a), math.sin(a)) * 3.1, 2.5, p);
    }
    if (_print) canvas.drawCircle(o, 5.4, Paint.from(_ink)..strokeWidth = .7);
    canvas.drawCircle(o, 1.9, Paint()..color = const Color(0xFFF2A53A));
  }

  void _bush(Canvas canvas, double x, double r) {
    final y = _ground(x);
    final p = Paint()..color = _tone(0xFF3E9A76, 0xFF2C6B68);
    if (_print) {
      for (final o in [
        Offset(x - r * .8, y - r * .5),
        Offset(x + r * .8, y - r * .5),
        Offset(x, y - r * .8),
      ]) {
        canvas.drawCircle(o, o.dx == x ? r : r * .7, _ink);
      }
    }
    canvas
      ..drawCircle(Offset(x - r * .8, y - r * .5), r * .7, p)
      ..drawCircle(Offset(x + r * .8, y - r * .5), r * .7, p)
      ..drawCircle(Offset(x, y - r * .8), r, p)
      ..drawCircle(
        Offset(x - r * .3, y - r * 1.1),
        r * .45,
        Paint()..color = const Color(0x2EFFFFFF),
      );
  }

  static final _ink = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = 1.2
    ..color = const Color(0xFF141B2C);

  /// Pinus matsu: batang meliuk dan daun yang bergumpal mendatar.
  void _pine(Canvas canvas, double x, double h) {
    final y = _ground(x), gold = stage >= 9;
    Offset at(double dx, double dy) => Offset(x + dx * h, y + dy * h);
    final bark = Path()
      ..moveTo(x - h * .06, y + 1)
      ..quadraticBezierTo(x - h * .16, y - h * .32, x, y - h * .5)
      ..quadraticBezierTo(x + h * .08, y - h * .62, x, y - h * .84)
      ..lineTo(x + h * .05, y - h * .84)
      ..quadraticBezierTo(x + h * .16, y - h * .6, x + h * .07, y - h * .46)
      ..quadraticBezierTo(x - h * .06, y - h * .3, x + h * .06, y + 1)
      ..close();
    canvas
      ..drawPath(bark, Paint()..color = _tone(0xFF7A5240, 0xFF5B4638))
      ..drawPath(bark, _ink);
    final leaf = Paint()
      ..color = gold
          ? _tone(0xFFE0A33A, 0xFFC08A35)
          : _tone(0xFF3C7A5A, 0xFF3A6152);
    for (final (o, w) in [
      (at(-.24, -.42), .24),
      (at(.27, -.5), .22),
      if (stage >= 6) (at(-.2, -.66), .2),
      if (stage >= 6) (at(.24, -.74), .19),
      (at(.02, -.86), .27),
    ]) {
      final r = w * h;
      final tuft = Path()..moveTo(o.dx - r, o.dy);
      for (var i = 0; i < 5; i++) {
        final a = math.pi * (1 - (i + .5) / 5), b = math.pi * (1 - (i + 1) / 5);
        tuft.quadraticBezierTo(
          o.dx + math.cos(a) * r * 1.25,
          o.dy - math.sin(a) * r * .85,
          o.dx + math.cos(b) * r,
          o.dy - math.sin(b) * r * .6,
        );
      }
      tuft
        ..quadraticBezierTo(o.dx, o.dy + r * .28, o.dx - r, o.dy)
        ..close();
      canvas
        ..drawPath(tuft, leaf)
        ..drawPath(tuft, _ink);
    }
  }

  /// Pohon kelapa; buahnya emas setelah lama mencatat.
  void _palm(Canvas canvas, double x, double h) {
    final y = _ground(x), top = Offset(x + h * .1, y - h * .8);
    final trunk = Path()
      ..moveTo(x - h * .07, y + 1)
      ..quadraticBezierTo(x - h * .02, y - h * .4, top.dx - h * .03, top.dy)
      ..lineTo(top.dx + h * .03, top.dy)
      ..quadraticBezierTo(x + h * .06, y - h * .4, x + h * .07, y + 1)
      ..close();
    canvas
      ..drawPath(trunk, Paint()..color = _tone(0xFF9A6A3C, 0xFF6B4526))
      ..drawPath(trunk, _ink);
    final leaf = Paint()..color = _tone(0xFF5F8A3C, 0xFF4F6B33);
    for (final (dx, dy) in [
      (-.52, .16),
      (.5, .18),
      if (stage >= 6) (-.5, -.1),
      if (stage >= 6) (.48, -.1),
      (-.26, -.3),
      (.26, -.3),
    ]) {
      final end = top + Offset(dx, dy) * h;
      final lift = Offset((top.dx + end.dx) / 2, math.min(top.dy, end.dy));
      final frond = Path()
        ..moveTo(top.dx, top.dy)
        ..quadraticBezierTo(lift.dx, lift.dy - h * .16, end.dx, end.dy)
        ..quadraticBezierTo(lift.dx, lift.dy + h * .06, top.dx, top.dy)
        ..close();
      canvas
        ..drawPath(frond, leaf)
        ..drawPath(frond, _ink);
    }
    final nut = Paint()
      ..color = stage >= 9 ? const Color(0xFFF1BE4F) : const Color(0xFFB5672C);
    for (final dx in const [-.06, .05]) {
      final o = top + Offset(dx * h, h * .05);
      canvas
        ..drawCircle(o, h * .05, nut)
        ..drawCircle(o, h * .05, _ink);
    }
  }

  /// Rumah joglo: atap bertingkat dan empat saka.
  void _joglo(Canvas canvas, double x) {
    final y = _ground(x) + 1;
    final wall = Rect.fromLTRB(x - 14, y - 16, x + 14, y);
    final roof = Path()
      ..moveTo(x - 8, y - 40)
      ..lineTo(x + 8, y - 40)
      ..lineTo(x + 13, y - 27)
      ..lineTo(x + 27, y - 15)
      ..lineTo(x - 27, y - 15)
      ..lineTo(x - 13, y - 27)
      ..close();
    canvas
      ..drawRect(wall, Paint()..color = _tone(0xFFF6E3B8, 0xFF5A3A20))
      ..drawRect(wall, _ink)
      ..drawRect(
        Rect.fromLTRB(x - 5, y - 12, x + 5, y),
        Paint()..color = _tone(0xFFB8371F, 0xFFFFC768),
      )
      ..drawPath(roof, Paint()..color = _tone(0xFF8A4A25, 0xFF6B3A1C))
      ..drawPath(roof, _ink)
      ..drawLine(Offset(x - 13, y - 27), Offset(x + 13, y - 27), _ink);
    for (final dx in const [-22.0, -9.0, 9.0, 22.0]) {
      canvas.drawLine(Offset(x + dx, y - 15), Offset(x + dx, y), _ink);
    }
  }

  /// Rumah desa beratap ilalang.
  void _minka(Canvas canvas, double x) {
    final y = _ground(x) + 1;
    final wall = Rect.fromLTRB(x - 15, y - 17, x + 15, y);
    final roof = Path()
      ..moveTo(x - 7, y - 40)
      ..lineTo(x + 7, y - 40)
      ..quadraticBezierTo(x + 13, y - 24, x + 25, y - 15)
      ..lineTo(x - 25, y - 15)
      ..quadraticBezierTo(x - 13, y - 24, x - 7, y - 40)
      ..close();
    canvas
      ..drawRect(wall, Paint()..color = _tone(0xFFFBF3DF, 0xFF4A3F36))
      ..drawRect(wall, _ink)
      ..drawRect(
        Rect.fromLTWH(x - 11, y - 12, 8, 7),
        Paint()..color = _tone(0xFFE9B044, 0xFFFFD27A),
      )
      ..drawRect(
        Rect.fromLTWH(x + 1, y - 12, 9, 12),
        Paint()..color = _tone(0xFFC23A26, 0xFF9C3524),
      )
      ..drawPath(roof, Paint()..color = _tone(0xFFB98A52, 0xFF7A5C40))
      ..drawPath(roof, _ink)
      ..drawLine(Offset(x - 9, y - 40), Offset(x + 9, y - 40), _ink);
  }

  void _tree(Canvas canvas, double x, double h) {
    if (_jawa) return _palm(canvas, x, h);
    if (_print) return _pine(canvas, x, h);
    final y = _ground(x);
    final trunk = Paint()..color = _tone(0xFF8A5A44, 0xFF5C4350);
    canvas.drawPath(
      Path()
        ..moveTo(x - h * .055, y + 1)
        ..lineTo(x - h * .03, y - h * .5)
        ..lineTo(x + h * .03, y - h * .5)
        ..lineTo(x + h * .055, y + 1)
        ..close(),
      trunk,
    );
    final gold = stage >= 9;
    final dark = Paint()
      ..color = gold
          ? _tone(0xFFE59A2F, 0xFFB9802F)
          : _tone(0xFF2F8A68, 0xFF24605C);
    final light = Paint()
      ..color = gold
          ? _tone(0xFFFFCB57, 0xFFE9B75C)
          : _tone(0xFF56B184, 0xFF3A8379);
    final o = Offset(x, y - h * .68);
    for (final (dx, dy, r) in const [
      (-.2, .06, .2),
      (.2, .06, .2),
      (0.0, -.08, .27),
    ]) {
      canvas.drawCircle(o + Offset(dx, dy) * h, r * h, dark);
    }
    for (final (dx, dy, r) in const [
      (-.18, .0, .13),
      (.13, .02, .12),
      (-.04, -.16, .15),
    ]) {
      canvas.drawCircle(o + Offset(dx, dy) * h, r * h, light);
    }
    if (stage < 6) return;
    final dot = Paint()
      ..color = gold ? const Color(0xFFFFF3C4) : const Color(0xFFFF9DB0);
    for (final (dx, dy) in const [
      (-.26, .02),
      (-.1, -.22),
      (.08, -.1),
      (.24, .0),
      (-.04, .06),
      (.12, .14),
      (-.18, .16),
    ]) {
      canvas.drawCircle(o + Offset(dx, dy) * h, 1.9, dot);
    }
  }

  void _house(Canvas canvas, double x) {
    if (_jawa) return _joglo(canvas, x);
    if (_print) return _minka(canvas, x);
    final y = _ground(x) + 1;
    canvas
      ..save()
      ..translate(x, y)
      ..scale(1.45)
      ..translate(-x, -y);
    canvas.drawRect(
      Rect.fromLTRB(x - 11, y - 17, x + 11, y),
      Paint()..color = _tone(0xFFFFF1DF, 0xFF4A4668),
    );
    canvas.drawPath(
      Path()
        ..moveTo(x - 16, y - 16)
        ..lineTo(x, y - 30)
        ..lineTo(x + 16, y - 16)
        ..close(),
      Paint()..color = _tone(0xFFD9634A, 0xFF8C4A55),
    );
    final lamp = Paint()..color = _tone(0xFF7FB8C4, 0xFFFFD27A);
    canvas
      ..drawRect(Rect.fromLTWH(x - 7.5, y - 13, 5, 5), lamp)
      ..drawRect(
        Rect.fromLTWH(x + 1.5, y - 12, 6, 12),
        Paint()..color = _tone(0xFFA8674A, 0xFF2E2A45),
      )
      ..restore();
  }

  // ------------------------------------------------------------ hiasan

  void _cord(Canvas canvas, double x, double from, double to) =>
      canvas.drawLine(
        Offset(x, from - 20),
        Offset(x, to),
        Paint()
          ..strokeWidth = 1.1
          ..color = _tone(0xFF9A6A33, 0xFFE6B871),
      );

  void _lantern(Canvas canvas, double x, double top, double drop) {
    final y = top + drop;
    _cord(canvas, x, top, y);
    canvas.drawCircle(
      Offset(x, y + 15),
      20,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x73FFD27A), Color(0x00FFD27A)],
        ).createShader(Rect.fromCircle(center: Offset(x, y + 15), radius: 20)),
    );
    final frame = Paint()..color = const Color(0xFF8E5A22);
    final body = Path()
      ..moveTo(x - 6, y + 6)
      ..lineTo(x - 9, y + 13)
      ..lineTo(x - 5, y + 25)
      ..lineTo(x + 5, y + 25)
      ..lineTo(x + 9, y + 13)
      ..lineTo(x + 6, y + 6)
      ..close();
    canvas
      ..drawPath(
        Path()
          ..moveTo(x - 7, y + 6)
          ..quadraticBezierTo(x - 5, y - 1, x, y - 3)
          ..quadraticBezierTo(x + 5, y - 1, x + 7, y + 6)
          ..close(),
        frame,
      )
      ..drawPath(body, Paint()..color = const Color(0xFFFFD56B))
      ..drawPath(
        body,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = frame.color,
      )
      ..drawLine(
        Offset(x, y + 6),
        Offset(x, y + 25),
        Paint()
          ..strokeWidth = 1.2
          ..color = frame.color,
      )
      ..drawRect(Rect.fromLTRB(x - 6, y + 25, x + 6, y + 28), frame);
  }

  void _ketupat(Canvas canvas, double x, double top, double drop) {
    final y = top + drop;
    _cord(canvas, x, top, y);
    canvas
      ..save()
      ..translate(x, y + 13)
      ..rotate(math.pi / 4);
    const s = 19.0;
    final box = Rect.fromCenter(center: Offset.zero, width: s, height: s);
    canvas.drawRect(box, Paint()..color = const Color(0xFF4F9E4A));
    final light = Paint()..color = const Color(0xFFC9E07A);
    for (var i = 0; i < 4; i++) {
      for (var j = 0; j < 4; j++) {
        if ((i + j).isEven) {
          canvas.drawRect(
            Rect.fromLTWH(-s / 2 + i * s / 4, -s / 2 + j * s / 4, s / 4, s / 4),
            light,
          );
        }
      }
    }
    canvas.restore();
    final tail = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2
      ..color = const Color(0xFF6FB454);
    for (final d in const [-1.0, 1.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y + 26)
          ..quadraticBezierTo(x + d * 2, y + 32, x + d * 6, y + 37),
        tail,
      );
    }
  }

  void _bunting(Canvas canvas, double top) {
    const red = Color(0xFFD9322E);
    for (final (y, from, sag) in [
      (top, 424.0, 26.0),
      (top + 26, 446.0, 22.0),
    ]) {
      Offset at(double t) =>
          Offset(from + (_w + 6 - from) * t, y + math.sin(t * math.pi) * sag);
      final cord = Path()..moveTo(at(0).dx, at(0).dy);
      for (var i = 1; i <= 16; i++) {
        cord.lineTo(at(i / 16).dx, at(i / 16).dy);
      }
      canvas.drawPath(
        cord,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..color = _tone(0xFF8A5A44, 0xFFE6B871),
      );
      for (var i = 0; i < 7; i++) {
        final a = at((i + .15) / 7), b = at((i + .85) / 7);
        final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
        final tip = mid + const Offset(0, 16);
        canvas
          ..drawPath(
            Path()..addPolygon([a, b, tip], true),
            Paint()..color = Colors.white,
          )
          // Merah di atas, putih di ujungnya.
          ..drawPath(
            Path()..addPolygon([
              a,
              b,
              Offset.lerp(b, tip, .5)!,
              Offset.lerp(a, tip, .5)!,
            ], true),
            Paint()..color = red,
          );
      }
    }
  }

  void _balloon(Canvas canvas, double x, double y, Color color) {
    canvas
      ..drawPath(
        Path()
          ..moveTo(x, y + 17)
          ..quadraticBezierTo(x - 6, y + 34, x + 2, y + 52),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..color = _tone(0x99604050, 0x99FFE9C8),
      )
      ..drawOval(
        Rect.fromCenter(center: Offset(x, y), width: 26, height: 32),
        Paint()..color = color,
      )
      ..drawPath(
        Path()..addPolygon([
          Offset(x, y + 14),
          Offset(x - 3.5, y + 19),
          Offset(x + 3.5, y + 19),
        ], true),
        Paint()..color = color,
      )
      ..drawOval(
        Rect.fromCenter(center: Offset(x - 5, y - 7), width: 6, height: 9),
        Paint()..color = const Color(0x73FFFFFF),
      );
  }

  @override
  bool shouldRepaint(GardenPainter o) =>
      o.stage != stage ||
      o.season != season ||
      o.dark != dark ||
      o.night != night ||
      o.style != style;
}
