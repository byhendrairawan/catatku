import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

/// Kertas struk dengan tepi atas dan bawah bekas sobekan mesin. Dipakai di
/// struk bulanan dan detail transaksi.
class PaperPainter extends CustomPainter {
  const PaperPainter({
    this.color = const Color(0xFFFDFBF5),
    this.shadow = const Color(0x59000000),
    this.line,
  });
  final Color color, shadow;

  /// Garis tepi, untuk mode gelap yang tidak memakai bayangan.
  final Color? line;

  @override
  void paint(Canvas canvas, Size size) {
    final n = math.max(1, (size.width / 12).round());
    final w = size.width / n;
    const h = 6.0;
    final p = Path()..moveTo(0, h);
    for (var i = 0; i < n; i++) {
      p
        ..lineTo(w * (i + .5), 0)
        ..lineTo(w * (i + 1), h);
    }
    p.lineTo(size.width, size.height - h);
    for (var i = n; i > 0; i--) {
      p
        ..lineTo(w * (i - .5), size.height)
        ..lineTo(w * (i - 1), size.height - h);
    }
    p.close();
    if (line == null) {
      canvas.drawPath(
        p.shift(const Offset(0, 8)),
        Paint()
          ..color = shadow
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      );
    }
    canvas.drawPath(p, Paint()..color = color);
    if (line != null) {
      canvas.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = line!,
      );
    }
  }

  @override
  bool shouldRepaint(covariant PaperPainter o) =>
      o.color != color || o.shadow != shadow || o.line != line;
}

/// Garis putus-putus pemisah bagian struk.
class DashedRule extends StatelessWidget {
  const DashedRule({super.key, this.color, this.gap = 12});
  final Color? color;

  /// Jarak di atas dan di bawah garis.
  final double gap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: gap),
    child: CustomPaint(
      size: const Size(double.infinity, 1),
      painter: _Dashes(color ?? context.c.faint),
    ),
  );
}

class _Dashes extends CustomPainter {
  const _Dashes(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, 0), Offset(math.min(x + 4, size.width), 0), p);
    }
  }

  @override
  bool shouldRepaint(covariant _Dashes o) => o.color != color;
}
