import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Suasana hati maskot.
enum Mood { happy, wave, sleep, celebrate, coin, think }

/// "Cipi", burung pipit zamrud maskot Catatku. Digambar dengan kode (tanpa
/// gambar), jadi tajam di semua ukuran dan ringan. Bergoyang pelan beberapa
/// kali lalu diam, supaya layar yang dibiarkan terbuka tidak terus digambar
/// ulang. Tidak bergerak bila pengguna mematikan animasi di sistem.
class Mascot extends StatefulWidget {
  const Mascot({super.key, this.mood = Mood.happy, this.size = 96});
  final Mood mood;
  final double size;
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

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Cipi, maskot Catatku',
    child: SizedBox(
      width: widget.size,
      height: widget.size,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) =>
              CustomPaint(painter: MascotPainter(widget.mood, _c.value)),
        ),
      ),
    ),
  );
}

class MascotPainter extends CustomPainter {
  MascotPainter(this.mood, this.t);
  final Mood mood;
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
    canvas.drawPath(tuft, Paint()..color = _body[0]);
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
          fontWeight: FontWeight.w800,
          color: const Color(0xFF5B6475).withValues(alpha: 1 - p * .8),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, o.translate(0, -p * 6));
  }

  @override
  bool shouldRepaint(covariant MascotPainter o) => o.t != t || o.mood != mood;
}
