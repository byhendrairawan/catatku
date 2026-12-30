import 'dart:math' as math;

import 'package:flutter/foundation.dart' show setEquals;
import 'package:material_ui/material_ui.dart';

import '../../core/scope.dart';
import '../../domain/outfit.dart';
import 'live_cover.dart' show seasonFor;

/// Suasana hati maskot.
enum Mood { happy, wave, sleep, celebrate, coin, think }

/// "Cipi", burung pipit zamrud maskot Celengin. Digambar dengan kode (tanpa
/// gambar), jadi tajam di semua ukuran dan ringan. Bergoyang pelan beberapa
/// kali lalu diam, supaya layar yang dibiarkan terbuka tidak terus digambar
/// ulang. Tidak bergerak bila pengguna mematikan animasi di sistem.
class Mascot extends StatefulWidget {
  const Mascot({super.key, this.mood = Mood.happy, this.size = 96, this.wear});
  final Mood mood;
  final double size;

  /// Bajunya; bawaannya yang dipilih pengguna.
  final Set<Wear>? wear;
  @override
  State<Mascot> createState() => _MascotState();
}

class _MascotState extends State<Mascot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: widget.mood == Mood.celebrate ? 900 : 2600,
    ),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(count: widget.mood == Mood.celebrate ? 10 : 4);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Set<Wear> _wear() {
    if (widget.wear case final w?) return w;
    final r = AppScope.maybeRepo(context);
    return r == null
        ? const {}
        : wearToday(r.settings.extra['cipi'], seasonFor(r));
  }

  @override
  Widget build(BuildContext context) {
    final wear = _wear();
    return Semantics(
      image: true,
      label: 'Cipi, maskot Celengin',
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => CustomPaint(
              painter: MascotPainter(widget.mood, _c.value, wear),
            ),
          ),
        ),
      ),
    );
  }
}

class MascotPainter extends CustomPainter {
  MascotPainter(this.mood, this.t, [this.wear = const {}]);
  final Mood mood;
  final Set<Wear> wear;
  final double t;

  static const _body = [Color(0xFF2BB58C), Color(0xFF0F6B57)];
  static const _belly = Color(0xFFFFF4D9);
  static const _ink = Color(0xFF13241F);
  static const _gold = Color(0xFFF5B83D);
  static const _cheek = Color(0xFFFF8FA3);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 100;
    canvas.save();
    canvas.scale(k);
    final wave = math.sin(t * math.pi * 2);
    final bob = mood == Mood.sleep
        ? wave * 1.2
        : mood == Mood.celebrate
        ? -wave.abs() * 5
        : wave * 2;

    // bayangan
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(50, 93),
        width: 46 - bob.abs(),
        height: 6,
      ),
      Paint()..color = Colors.black.withValues(alpha: .10),
    );
    canvas.translate(0, bob);

    // kaki
    final leg = Paint()
      ..color = const Color(0xFFE8902A)
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final x in [43.0, 57.0]) {
      canvas.drawLine(Offset(x, 82), Offset(x, 89), leg);
      canvas.drawLine(Offset(x, 89), Offset(x - 3, 91), leg);
      canvas.drawLine(Offset(x, 89), Offset(x + 3, 91), leg);
    }

    // ekor
    final tail = Path()
      ..moveTo(78, 66)
      ..quadraticBezierTo(94, 60, 96, 50)
      ..quadraticBezierTo(90, 64, 80, 74)
      ..close();
    canvas.drawPath(tail, Paint()..color = _body[1]);

    // badan
    final bodyRect = Rect.fromCenter(
      center: const Offset(50, 57),
      width: 66,
      height: 62,
    );
    canvas.drawOval(
      bodyRect,
      Paint()
        ..shader = const LinearGradient(
          colors: _body,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(bodyRect),
    );
    // jambul
    final tuft = Path()
      ..moveTo(44, 29)
      ..quadraticBezierTo(44, 16, 54, 14)
      ..quadraticBezierTo(49, 20, 52, 28)
      ..quadraticBezierTo(56, 19, 63, 19)
      ..quadraticBezierTo(57, 24, 57, 30)
      ..close();
    // Jambulnya masuk ke dalam topi.
    if (!wear.any((w) => w.slot == Slot.head) ||
        wear.contains(Wear.flower) ||
        wear.contains(Wear.headband)) {
      canvas.drawPath(tuft, Paint()..color = _body[0]);
    }
    // perut
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 67), width: 40, height: 34),
      Paint()..color = _belly,
    );
    // kilau
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(38, 36), width: 16, height: 9),
      Paint()..color = Colors.white.withValues(alpha: .22),
    );

    // sayap
    final wingPaint = Paint()..color = const Color(0xFF0C5A49);
    void wing(double cx, double angle) {
      canvas.save();
      canvas.translate(cx, 62);
      canvas.rotate(angle);
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(0, 6), width: 15, height: 26),
        wingPaint,
      );
      canvas.restore();
    }

    final flap = mood == Mood.celebrate ? wave.abs() : 0.0;
    wing(19, .35 + flap * .8);
    if (mood == Mood.wave) {
      wing(81, -2.3 + wave * .35);
    } else {
      wing(81, -.35 - flap * .8);
    }

    // mata
    final eye = Paint()..color = _ink;
    final happyArc = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;
    // kedip sesekali
    final blink = mood != Mood.sleep && t > .93;
    for (final x in [40.0, 60.0]) {
      if (mood == Mood.sleep || blink) {
        canvas.drawArc(
          Rect.fromCenter(center: Offset(x, 47), width: 9, height: 6),
          0,
          math.pi,
          false,
          happyArc,
        );
      } else if (mood == Mood.celebrate || mood == Mood.happy) {
        canvas.drawArc(
          Rect.fromCenter(center: Offset(x, 49), width: 9, height: 8),
          math.pi,
          math.pi,
          false,
          happyArc,
        );
      } else {
        final dy = mood == Mood.think ? -1.5 : 0.0;
        canvas.drawCircle(Offset(x, 47 + dy), 4.4, eye);
        canvas.drawCircle(
          Offset(x + 1.4, 45.4 + dy),
          1.5,
          Paint()..color = Colors.white,
        );
      }
    }
    // pipi
    for (final x in [32.0, 68.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, 55), width: 8, height: 5),
        Paint()..color = _cheek.withValues(alpha: .55),
      );
    }
    // paruh
    final beak = Path()
      ..moveTo(45, 53)
      ..quadraticBezierTo(50, 50, 55, 53)
      ..quadraticBezierTo(51, 60, 50, 60)
      ..quadraticBezierTo(49, 60, 45, 53)
      ..close();
    canvas.drawPath(beak, Paint()..color = _gold);
    for (final w in wear) {
      _dress(canvas, w);
    }

    canvas.restore();

    // aksesori (tidak ikut bergoyang)
    canvas.save();
    canvas.scale(k);
    switch (mood) {
      case Mood.sleep:
        _z(canvas, const Offset(74, 26), 9, (t * 2) % 1);
        _z(canvas, const Offset(84, 14), 7, (t * 2 + .5) % 1);
      case Mood.coin:
        _coin(canvas, Offset(80, 30 + bob * .6), 10);
      case Mood.think:
        _coin(canvas, const Offset(82, 20), 7);
        for (final (i, o) in [
          const Offset(72, 34),
          const Offset(76, 28),
        ].indexed) {
          canvas.drawCircle(
            o,
            1.6 + i * .6,
            Paint()..color = _gold.withValues(alpha: .7),
          );
        }
      case Mood.celebrate:
        final rnd = math.Random(7);
        for (var i = 0; i < 9; i++) {
          final a = rnd.nextDouble() * math.pi * 2;
          final r = 40 + rnd.nextDouble() * 8 + wave.abs() * 3;
          final o = Offset(50 + math.cos(a) * r, 46 + math.sin(a) * r * .8);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: o, width: 5, height: 3),
              const Radius.circular(1.5),
            ),
            Paint()
              ..color = [
                _gold,
                _cheek,
                const Color(0xFF4DABF7),
                const Color(0xFF2BB58C),
              ][i % 4],
          );
        }
      case Mood.happy:
      case Mood.wave:
        break;
    }
    canvas.restore();
  }

  /// Baju ikut bergoyang bersama badannya.
  void _dress(Canvas canvas, Wear w) {
    Paint fill(int c) => Paint()..color = Color(c);
    Paint line(int c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = w
      ..color = Color(c);
    Path poly(List<double> p) => Path()
      ..addPolygon([
        for (var i = 0; i < p.length; i += 2) Offset(p[i], p[i + 1]),
      ], true);

    switch (w) {
      case Wear.caping:
        final hat = Path()
          ..moveTo(16, 37)
          ..quadraticBezierTo(38, 26, 50, 9)
          ..quadraticBezierTo(62, 26, 84, 37)
          ..quadraticBezierTo(50, 45, 16, 37)
          ..close();
        canvas
          ..drawPath(hat, fill(0xFFE3B565))
          ..drawPath(
            Path()
              ..moveTo(26, 34)
              ..quadraticBezierTo(50, 40, 74, 34)
              ..moveTo(36, 26)
              ..quadraticBezierTo(50, 30, 64, 26)
              ..moveTo(43, 18)
              ..quadraticBezierTo(50, 20, 57, 18),
            line(0xFFB9853B, 1.3),
          );
      case Wear.flower:
        for (var i = 0; i < 5; i++) {
          final a = i * math.pi * 2 / 5 - math.pi / 2;
          canvas.drawCircle(
            const Offset(70, 34) + Offset(math.cos(a), math.sin(a)) * 5.6,
            4.6,
            fill(0xFFFF7C9C),
          );
        }
        canvas.drawCircle(const Offset(70, 34), 3.6, fill(0xFFFFD15C));
      case Wear.blangkon:
        canvas
          ..drawPath(
            Path()
              ..moveTo(23, 40)
              ..quadraticBezierTo(24, 16, 50, 15)
              ..quadraticBezierTo(76, 16, 77, 40)
              ..quadraticBezierTo(50, 26, 23, 40)
              ..close(),
            fill(0xFF6B3F28),
          )
          ..drawPath(
            Path()
              ..moveTo(23, 40)
              ..quadraticBezierTo(50, 26, 77, 40)
              ..quadraticBezierTo(50, 32, 23, 40)
              ..close(),
            fill(0xFFE0B060),
          );
        for (final o in const [
          Offset(36, 25),
          Offset(50, 21),
          Offset(64, 25),
        ]) {
          canvas
            ..drawPath(
              poly([
                o.dx,
                o.dy - 3.4,
                o.dx + 3,
                o.dy,
                o.dx,
                o.dy + 3.4,
                o.dx - 3,
                o.dy,
              ]),
              fill(0xFFE0B060),
            )
            ..drawCircle(o, 1, fill(0xFF6B3F28));
        }
      case Wear.crown:
        canvas
          ..drawPath(
            poly([31, 33, 28, 13, 40, 22, 50, 8, 60, 22, 72, 13, 69, 33]),
            fill(0xFFF5B83D),
          )
          ..drawRect(const Rect.fromLTRB(31, 28, 69, 33), fill(0xFFD9932A))
          ..drawCircle(const Offset(50, 24), 3, fill(0xFFE64980))
          ..drawCircle(const Offset(28, 13), 2.2, fill(0xFFFFE08A))
          ..drawCircle(const Offset(50, 8), 2.2, fill(0xFFFFE08A))
          ..drawCircle(const Offset(72, 13), 2.2, fill(0xFFFFE08A));
      case Wear.party:
        canvas
          ..drawPath(poly([34, 32, 52, 4, 66, 32]), fill(0xFF6C8CFF))
          ..drawPath(
            poly([39, 24.5, 43.5, 17.5, 62, 24, 64, 28]),
            fill(0xFFFFC94D),
          )
          ..drawCircle(const Offset(52, 5), 3.8, fill(0xFFFF6B8A));
      case Wear.headband:
        final band = Path()
          ..moveTo(21, 41)
          ..quadraticBezierTo(50, 25, 79, 41);
        canvas
          ..drawPath(band, line(0xFFD9322E, 4))
          ..drawPath(band.shift(const Offset(0, 3.6)), line(0xFFFFFFFF, 3.6));
      case Wear.glasses:
        for (final x in const [40.0, 60.0]) {
          canvas
            ..drawCircle(Offset(x, 47), 8.4, fill(0x33FFFFFF))
            ..drawCircle(Offset(x, 47), 8.4, line(0xFF7A4A2B, 2.2));
        }
        canvas
          ..drawLine(
            const Offset(48.4, 46),
            const Offset(51.6, 46),
            line(0xFF7A4A2B, 2.2),
          )
          ..drawLine(
            const Offset(31.6, 46),
            const Offset(22, 43),
            line(0xFF7A4A2B, 2),
          )
          ..drawLine(
            const Offset(68.4, 46),
            const Offset(78, 43),
            line(0xFF7A4A2B, 2),
          );
      case Wear.shades:
        for (final x in const [40.0, 60.0]) {
          canvas
            ..drawRRect(
              RRect.fromRectAndCorners(
                Rect.fromCenter(center: Offset(x, 47), width: 17, height: 12),
                topLeft: const Radius.circular(2),
                topRight: const Radius.circular(2),
                bottomLeft: const Radius.circular(7),
                bottomRight: const Radius.circular(7),
              ),
              fill(0xFF1B2430),
            )
            ..drawLine(
              Offset(x - 5, 44),
              Offset(x - 1, 44),
              line(0x99FFFFFF, 1.6),
            );
        }
        canvas.drawLine(
          const Offset(22, 42.5),
          const Offset(78, 42.5),
          line(0xFF1B2430, 2.4),
        );
      case Wear.scarf:
        canvas
          ..drawPath(
            Path()
              ..moveTo(19, 61)
              ..quadraticBezierTo(50, 77, 81, 61)
              ..lineTo(80, 69)
              ..quadraticBezierTo(50, 86, 20, 69)
              ..close(),
            fill(0xFFE8503A),
          )
          ..drawPath(poly([60, 72, 71, 69, 74, 87, 63, 89]), fill(0xFFC93D2B))
          ..drawLine(
            const Offset(63.4, 84),
            const Offset(73, 82.4),
            line(0xFFFFE3C2, 2),
          )
          ..drawPath(
            Path()
              ..moveTo(21, 65)
              ..quadraticBezierTo(50, 81, 79, 65),
            line(0xFFFFE3C2, 1.8),
          );
      case Wear.bow:
        canvas
          ..drawPath(
            Path()
              ..moveTo(50, 68)
              ..quadraticBezierTo(40, 59, 34, 62)
              ..quadraticBezierTo(33, 68, 34, 74)
              ..quadraticBezierTo(40, 77, 50, 68)
              ..quadraticBezierTo(60, 59, 66, 62)
              ..quadraticBezierTo(67, 68, 66, 74)
              ..quadraticBezierTo(60, 77, 50, 68)
              ..close(),
            fill(0xFF5B5BD6),
          )
          ..drawCircle(const Offset(50, 68), 3.4, fill(0xFF3F3FA8));
      case Wear.medal:
        canvas
          ..drawPath(
            Path()
              ..moveTo(27, 58)
              ..quadraticBezierTo(38, 70, 50, 73)
              ..quadraticBezierTo(62, 70, 73, 58),
            line(0xFF1C7ED6, 3.2),
          )
          ..drawCircle(const Offset(50, 77), 6.6, fill(0xFFF5B83D))
          ..drawCircle(const Offset(50, 77), 4, line(0xFFFFF0BF, 1.4));
    }
  }

  void _coin(Canvas canvas, Offset c, double r) {
    canvas.drawCircle(c, r, Paint()..color = _gold);
    canvas.drawCircle(
      c,
      r * .62,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .18
        ..color = const Color(0xFFFFF0BF),
    );
  }

  void _z(Canvas canvas, Offset o, double s, double p) {
    final tp = TextPainter(
      text: TextSpan(
        text: 'z',
        style: TextStyle(
          fontSize: s,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF5B6475).withValues(alpha: 1 - p * .8),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, o.translate(0, -p * 6));
  }

  @override
  bool shouldRepaint(covariant MascotPainter o) =>
      o.t != t || o.mood != mood || !setEquals(o.wear, wear);
}
