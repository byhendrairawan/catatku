import 'dart:math' as math;

import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import 'common.dart' show sfx, Sfx;
import 'mascot.dart';

bool _calm(BuildContext c) => MediaQuery.disableAnimationsOf(c);

/// Centang beranimasi singkat di tengah layar setelah transaksi tersimpan.
void showSavedCheck(BuildContext context) {
  if (_calm(context)) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final color = context.c.brand;
  final on = context.c.onBrand;
  late OverlayEntry e;
  e = OverlayEntry(
    builder: (_) => IgnorePointer(
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 950),
          onEnd: () => e.remove(),
          builder: (_, t, _) {
            final appear = Curves.easeOutBack.transform(
              (t / .35).clamp(0, 1).toDouble(),
            );
            final fade = t < .75 ? 1.0 : 1 - (t - .75) / .25;
            return Opacity(
              opacity: fade.clamp(0, 1).toDouble(),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 240,
                    height: 240,
                    child: Lottie.asset(
                      'assets/lottie/sparkle.json',
                      repeat: false,
                    ),
                  ),
                  Transform.scale(
                    scale: .6 + appear * .4,
                    child: Container(
                      width: 92,
                      height: 92,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: color.withValues(alpha: .35),
                            blurRadius: 30,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: CustomPaint(
                        painter: _CheckPainter(
                          ((t - .2) / .35).clamp(0, 1).toDouble(),
                          on,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
  overlay.insert(e);
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.p, this.color);
  final double p;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final path = Path()
      ..moveTo(s * .29, s * .52)
      ..lineTo(s * .44, s * .66)
      ..lineTo(s * .72, s * .37);
    final m = path.computeMetrics().first;
    canvas.drawPath(
      m.extractPath(0, m.length * Curves.easeOut.transform(p)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * .09
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _CheckPainter o) => o.p != p;
}

/// Lebih dari 0 selama layar yang tidak boleh diganggu terbuka (kasir saat
/// melayani pembeli). Perayaan ditunda sampai perubahan data berikutnya.
int holdCelebrations = 0;

/// Hujan confetti + maskot bersorak, misalnya saat target tabungan tercapai.
/// Ketuk di mana saja untuk menutup.
void showCelebration(BuildContext context, String title, {String? subtitle}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final calm = _calm(context);
  final c = context.c;
  sfx(context, Sfx.cheer);
  late OverlayEntry e;
  var gone = false;
  void close() {
    if (gone) return;
    gone = true;
    e.remove();
  }

  e = OverlayEntry(
    builder: (_) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: close,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: calm ? 2600 : 3200),
        onEnd: close,
        builder: (_, t, _) {
          final fade = t < .85 ? 1.0 : 1 - (t - .85) / .15;
          return Opacity(
            opacity: fade.clamp(0, 1).toDouble(),
            child: Stack(
              children: [
                Positioned.fill(
                  child: ColoredBox(
                    color: Colors.black.withValues(
                      alpha: .35 * (t / .1).clamp(0, 1),
                    ),
                  ),
                ),
                if (!calm)
                  Positioned.fill(
                    child: CustomPaint(painter: _ConfettiPainter(t)),
                  ),
                if (!calm)
                  Positioned.fill(
                    child: Lottie.asset(
                      'assets/lottie/coins.json',
                      repeat: false,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                    ),
                  ),
                Center(
                  child: Transform.scale(
                    scale:
                        .8 +
                        .2 *
                            Curves.easeOutBack.transform(
                              (t / .2).clamp(0, 1).toDouble(),
                            ),
                    child: Material(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(28),
                      elevation: 12,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(28, 22, 28, 24),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 300),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Mascot(mood: Mood.celebrate, size: 120),
                              const SizedBox(height: 6),
                              Text(
                                title,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: c.ink,
                                ),
                              ),
                              if (subtitle != null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  subtitle,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: c.mute,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
  overlay.insert(e);
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t);
  final double t;
  static const _colors = [
    Color(0xFFF5B83D),
    Color(0xFF2BB58C),
    Color(0xFFFF6B8A),
    Color(0xFF4DABF7),
    Color(0xFF9775FA),
    Color(0xFFFF922B),
  ];
  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(42);
    for (var i = 0; i < 90; i++) {
      final x0 = rnd.nextDouble() * size.width;
      final delay = rnd.nextDouble() * .35;
      final speed = .7 + rnd.nextDouble() * .6;
      final p = ((t - delay) / (1 - delay)).clamp(0, 1).toDouble();
      if (p <= 0) continue;
      final y = -20 + p * speed * (size.height + 60);
      final x = x0 + math.sin(p * 9 + i) * 24;
      final rot = p * 12 + i;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(rot);
      final paint = Paint()..color = _colors[i % _colors.length];
      if (i % 3 == 0) {
        canvas.drawCircle(Offset.zero, 3.6, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: 9,
              height: 5 * (.4 + .6 * math.cos(rot).abs()),
            ),
            const Radius.circular(1.5),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter o) => o.t != t;
}
