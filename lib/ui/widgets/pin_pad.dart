import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/theme.dart';
import 'cover.dart' show CoinPainter;
import 'motion.dart';

/// Empat tanda isian dan tombol angka PIN, berbentuk sesuai tema.
class PinPad extends StatelessWidget {
  const PinPad({
    super.key,
    required this.value,
    required this.onChanged,
    this.onBiometric,
    this.enabled = true,
    this.keyHeight = 55,
    this.width = 280,
  });
  final String value;
  final ValueChanged<String> onChanged;

  /// Mengisi tempat kosong di kiri angka 0 dengan tombol sidik jari.
  final VoidCallback? onBiometric;

  /// Diredupkan selama harus menunggu.
  final bool enabled;
  final double keyHeight, width;

  /// Isian setelah angka [k] ditekan, atau dihapus satu bila null.
  static String next(String value, String? k) => k == null
      ? (value.isEmpty ? '' : value.substring(0, value.length - 1))
      : (value.length < 4 ? value + k : value);

  @override
  Widget build(BuildContext context) {
    Widget digit(String k) => _Key(
      height: keyHeight,
      onTap: () => onChanged(next(value, k)),
      child: Text(
        k,
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
      ),
    );
    final rows = [
      for (final r in const ['123', '456', '789'])
        [for (final k in r.split('')) digit(k)],
      [
        if (onBiometric != null)
          _Key(
            height: keyHeight,
            quiet: true,
            onTap: onBiometric!,
            child: const Icon(
              PhB.fingerprint,
              semanticLabel: 'Pakai sidik jari / wajah',
            ),
          )
        else
          const SizedBox.shrink(),
        digit('0'),
        _Key(
          height: keyHeight,
          quiet: true,
          onTap: () => onChanged(next(value, null)),
          child: const Icon(PhR.backspace, semanticLabel: 'Hapus'),
        ),
      ],
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: '${value.length} dari 4 angka terisi',
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 4; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: _PinMark(i < value.length),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AnimatedOpacity(
          opacity: enabled ? 1 : .45,
          duration: Motion.of(context, Motion.base),
          child: SizedBox(
            width: width,
            child: Column(
              spacing: 8,
              children: [
                for (final r in rows)
                  Row(
                    spacing: 8,
                    children: [for (final k in r) Expanded(child: k)],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({
    required this.height,
    required this.onTap,
    required this.child,
    this.quiet = false,
  });
  final double height;
  final VoidCallback onTap;
  final Widget child;

  /// Tombol bantu: tanpa bidang, supaya angkanya yang menonjol.
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final c = context.c, look = c.look;
    // Tepi putih di tema kertas tidak terlihat di atas kartu putih.
    final edge = look.style == CardStyle.paper && !c.dark
        ? c.line
        : look.edge(c);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: look.small,
        boxShadow: quiet ? null : look.shadow(c),
      ),
      child: Material(
        color: quiet ? Colors.transparent : (c.dark ? c.soft : c.surface),
        shape: RoundedRectangleBorder(
          borderRadius: look.small,
          side: quiet ? BorderSide.none : BorderSide(color: edge),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: height,
            child: Center(
              child: FittedBox(fit: BoxFit.scaleDown, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Satu tanda isian: koin (kertas), bunga sakura (cetak kayu), atau kelopak
/// kawung (batik). Muncul membesar saat angkanya diisi.
class _PinMark extends StatelessWidget {
  const _PinMark(this.on);
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final d = Motion.of(context, Motion.base);
    return SizedBox.square(
      dimension: 24,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(painter: PinMarkPainter(c, filled: false)),
          AnimatedScale(
            scale: on ? 1 : 0,
            duration: d,
            curve: on ? Curves.easeOutBack : Motion.exit,
            child: CustomPaint(
              painter: c.look.style == CardStyle.paper
                  ? const CoinPainter()
                  : PinMarkPainter(c, filled: true),
            ),
          ),
        ],
      ),
    );
  }
}

class PinMarkPainter extends CustomPainter {
  const PinMarkPainter(this.c, {required this.filled});
  final AppColors c;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final petals = switch (c.look.style) {
      CardStyle.paper => 0,
      CardStyle.print => 5,
      CardStyle.batik => 4,
    };
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.5
      ..color = filled ? c.brand : c.brand.withValues(alpha: .7);
    canvas
      ..save()
      ..translate(r, r);
    final shape = Path();
    if (petals == 0) {
      shape.addOval(Rect.fromCircle(center: Offset.zero, radius: r - 1.5));
    } else {
      final e = r - 1, w = petals == 5 ? .62 : .8;
      for (var i = 0; i < petals; i++) {
        final a =
            math.pi * 2 * i / petals -
            (petals == 5 ? math.pi / 2 : math.pi / 4);
        Offset at(double k, double turn) =>
            Offset(math.cos(a + turn), math.sin(a + turn)) * e * k;
        final p1 = at(.78, -w), p2 = at(1.12, -.24), p3 = at(1.12, .24);
        final p4 = at(.78, w);
        shape.moveTo(0, 0);
        if (petals == 5) {
          // Ujung kelopak sakura berlekuk.
          final tip = at(.82, 0);
          shape
            ..cubicTo(p1.dx, p1.dy, p2.dx, p2.dy, tip.dx, tip.dy)
            ..cubicTo(p3.dx, p3.dy, p4.dx, p4.dy, 0, 0);
        } else {
          final tip = at(1, 0);
          shape
            ..quadraticBezierTo(p1.dx, p1.dy, tip.dx, tip.dy)
            ..quadraticBezierTo(p4.dx, p4.dy, 0, 0);
        }
        shape.close();
      }
    }
    if (filled) {
      canvas
        ..drawPath(shape, Paint()..color = c.look.pick)
        ..drawPath(shape, pen..strokeWidth = 1)
        ..drawCircle(Offset.zero, r * .16, Paint()..color = c.look.onPick);
    } else {
      canvas.drawPath(shape, pen);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PinMarkPainter o) => o.c != c || o.filled != filled;
}
