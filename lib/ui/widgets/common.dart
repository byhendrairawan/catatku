import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';

Money moneyOf(BuildContext c) => Money(c.repo.settings);

void toast(BuildContext c, String msg) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

void haptic(BuildContext c) {
  if (c.repo.settings.haptics) HapticFeedback.selectionClick();
}

/// Lembar bawah di HP, dialog di layar lebar.
Future<T?> showPanel<T>(BuildContext c, Widget Function(BuildContext) builder, {double maxWidth = 640}) {
  if (c.wide) {
    return showDialog<T>(
      context: c,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: MediaQuery.sizeOf(ctx).height * .9), child: builder(ctx)),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: c,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom), child: ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .92), child: builder(ctx))),
  );
}

class PanelHeader extends StatelessWidget {
  const PanelHeader(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: Row(children: [
          Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
          ?trailing,
          IconButton(tooltip: 'Tutup', onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.close_rounded)),
        ]),
      );
}

/// Ikon berwarna (Fluent Emoji, lisensi MIT) di atas kotak pastel.
class IconTile extends StatelessWidget {
  const IconTile({super.key, required this.icon, required this.color, this.size = 42});
  final String icon;
  final int color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * .17),
        decoration: BoxDecoration(color: Color(color).withValues(alpha: .55), borderRadius: BorderRadius.circular(size * .32)),
        child: Image.asset(
          iconAsset(icon),
          width: size * .66,
          height: size * .66,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => Icon(iconOf(icon), color: Palette.iconInk, size: size * .52),
        ),
      );
}

/// Ikon emoji saja, tanpa kotak.
class Emoji extends StatelessWidget {
  const Emoji(this.icon, {super.key, this.size = 24});
  final String icon;
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset(iconAsset(icon), width: size, height: size, filterQuality: FilterQuality.medium, gaplessPlayback: true);
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, required this.child, this.trailing, this.padding = const EdgeInsets.all(16)});
  final String title;
  final Widget child;
  final Widget? trailing;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: padding.add(const EdgeInsets.all(2)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [Expanded(child: SectionTitle(title)), ?trailing]),
            const SizedBox(height: 12),
            child,
          ]),
        ),
      );
}

/// Judul bagian: huruf pertama berwarna aksen, gaya khas Catatku.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final st = const TextStyle(fontSize: 21, fontWeight: FontWeight.w900, height: 1.2);
    if (text.isEmpty) return const SizedBox.shrink();
    return Text.rich(TextSpan(children: [
      TextSpan(text: text.substring(0, 1), style: st.copyWith(color: context.c.expense)),
      TextSpan(text: text.substring(1), style: st),
    ]));
  }
}

/// Maskot hamster Catatku (digambar dengan kode, bukan aset pihak lain).
class Mascot extends StatelessWidget {
  const Mascot({super.key, this.size = 110});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _HamsterPainter()));
}

class _HamsterPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 120;
    canvas.scale(s);
    Paint f(int c) => Paint()..color = Color(c);
    canvas.drawOval(Rect.fromCenter(center: const Offset(60, 112), width: 80, height: 12), f(0x1F000000));
    for (final x in [34.0, 86.0]) {
      canvas.drawCircle(Offset(x, 34), 12, f(0xFFE59B52));
      canvas.drawCircle(Offset(x, 34), 6, f(0xFFF7B9B0));
    }
    canvas.drawOval(Rect.fromCenter(center: const Offset(60, 70), width: 88, height: 84), f(0xFFF2B66D));
    canvas.drawOval(Rect.fromCenter(center: const Offset(60, 84), width: 56, height: 48), f(0xFFFFF4E3));
    for (final x in [45.0, 75.0]) {
      canvas.drawCircle(Offset(x, 60), 5, f(0xFF17302A));
      canvas.drawCircle(Offset(x + 1.5, 58.5), 1.6, f(0xFFFFFFFF));
    }
    for (final x in [36.0, 84.0]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, 70), width: 14, height: 9), f(0xB3F59A8E));
    }
    final mouth = Path()
      ..moveTo(56, 66)
      ..quadraticBezierTo(60, 70, 64, 66);
    canvas.drawPath(mouth, Paint()..color = const Color(0xFF17302A)..style = PaintingStyle.stroke..strokeWidth = 2.4..strokeCap = StrokeCap.round);
    canvas.drawCircle(const Offset(60, 88), 14, f(0xFFFFC94D));
    canvas.drawCircle(const Offset(60, 88), 14, Paint()..color = const Color(0xFFD99A1E)..style = PaintingStyle.stroke..strokeWidth = 3);
    final tp = TextPainter(text: const TextSpan(text: 'Rp', style: TextStyle(color: Color(0xFFB07812), fontSize: 11, fontWeight: FontWeight.w900)), textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, Offset(60 - tp.width / 2, 88 - tp.height / 2));
    for (final x in [44.0, 76.0]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, 92), width: 14, height: 12), f(0xFFF2B66D));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.title, required this.subtitle});
  final String title, subtitle;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(children: [
          const Mascot(size: 120),
          const SizedBox(height: 8),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          Text(subtitle, textAlign: TextAlign.center, style: TextStyle(color: context.c.mute)),
        ]),
      );
}

class Slice {
  Slice(this.label, this.value, this.color, {this.icon = 'dots', this.id});
  final String label;
  final int value;
  final int color;
  final String icon;
  final String? id;
}

class Donut extends StatelessWidget {
  const Donut({super.key, required this.slices, this.size = 150});
  final List<Slice> slices;
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _DonutPainter(slices, context.c.soft, context.c.surface)),
      );
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.slices, this.empty, this.gap);
  final List<Slice> slices;
  final Color empty, gap;
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final stroke = r * .42;
    final rect = Rect.fromCircle(center: Offset(r, r), radius: r - stroke / 2);
    final total = slices.fold<int>(0, (s, x) => s + x.value);
    final p = Paint()..style = PaintingStyle.stroke..strokeWidth = stroke;
    if (total == 0) {
      canvas.drawArc(rect, 0, math.pi * 2, false, p..color = empty);
      return;
    }
    var a = -math.pi / 2;
    for (final s in slices) {
      final sweep = s.value / total * math.pi * 2;
      canvas.drawArc(rect, a, sweep, false, p..color = Color(s.color));
      if (slices.length > 1) {
        canvas.drawArc(rect, a + sweep - .012, .012, false, Paint()..style = PaintingStyle.stroke..strokeWidth = stroke..color = gap);
      }
      a += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter o) => true;
}

class Legend extends StatelessWidget {
  const Legend({super.key, required this.slices, this.max = 5});
  final List<Slice> slices;
  final int max;
  @override
  Widget build(BuildContext context) {
    final total = slices.fold<int>(0, (s, x) => s + x.value);
    if (total == 0) return Text('Belum ada catatan di periode ini', style: TextStyle(color: context.c.mute));
    return Column(
      children: [
        for (final s in slices.take(max))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              Container(width: 12, height: 12, decoration: BoxDecoration(color: Color(s.color), borderRadius: BorderRadius.circular(4))),
              const SizedBox(width: 8),
              Expanded(child: Text(s.label, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
              Text('${(s.value / total * 100).toStringAsFixed(1)}%', style: const TextStyle(fontWeight: FontWeight.w800)),
            ]),
          ),
      ],
    );
  }
}

/// Grafik garis sederhana dengan area di bawahnya.
class LineChart extends StatelessWidget {
  const LineChart({super.key, required this.values, required this.labels, required this.color, this.height = 180, this.zeroBased = true, this.format});
  final List<int> values;
  final List<String> labels;
  final Color color;
  final double height;
  final bool zeroBased;
  final String Function(int)? format;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: CustomPaint(size: Size.infinite, painter: _LinePainter(values, labels, color, context.c.mute, context.c.line, zeroBased, format ?? (v) => '$v')),
      );
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.v, this.l, this.color, this.mute, this.line, this.zero, this.fmt);
  final List<int> v;
  final List<String> l;
  final Color color, mute, line;
  final bool zero;
  final String Function(int) fmt;
  @override
  void paint(Canvas canvas, Size size) {
    if (v.isEmpty) return;
    const ml = 8.0, mr = 8.0, mt = 22.0, mb = 22.0;
    final w = size.width - ml - mr, h = size.height - mt - mb;
    final mx = v.reduce(math.max).toDouble();
    final mn = zero ? 0.0 : v.reduce(math.min).toDouble();
    final span = (mx - mn) == 0 ? 1.0 : mx - mn;
    double x(int i) => ml + (v.length < 2 ? w / 2 : w * i / (v.length - 1));
    double y(int i) => mt + h * (1 - (v[i] - mn) / span);
    canvas.drawLine(Offset(ml, mt + h), Offset(ml + w, mt + h), Paint()..color = line);
    final path = Path()..moveTo(x(0), y(0));
    for (var i = 1; i < v.length; i++) {
      path.lineTo(x(i), y(i));
    }
    final area = Path.from(path)
      ..lineTo(x(v.length - 1), mt + h)
      ..lineTo(x(0), mt + h)
      ..close();
    canvas.drawPath(area, Paint()..color = color.withValues(alpha: .12));
    canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeJoin = StrokeJoin.round);
    final mi = v.indexOf(v.reduce(math.max));
    if (mx > 0) {
      canvas.drawCircle(Offset(x(mi), y(mi)), 4, Paint()..color = color);
      _text(canvas, fmt(v[mi]), Offset(x(mi).clamp(30, size.width - 30), y(mi) - 16), mute, center: true);
    }
    final step = (v.length / (size.width < 520 ? 4 : 7)).ceil().clamp(1, 999);
    for (var i = 0; i < l.length; i += step) {
      _text(canvas, l[i], Offset(x(i), size.height - 16), mute, center: true);
    }
  }

  void _text(Canvas c, String s, Offset o, Color col, {bool center = false}) {
    final tp = TextPainter(text: TextSpan(text: s, style: TextStyle(color: col, fontSize: 12, fontWeight: FontWeight.w800)), textDirection: TextDirection.ltr)..layout();
    tp.paint(c, Offset(center ? o.dx - tp.width / 2 : o.dx, o.dy));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class Histogram extends StatelessWidget {
  const Histogram({super.key, required this.values, required this.labels, required this.color});
  final List<int> values;
  final List<String> labels;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final mx = values.isEmpty ? 1 : math.max(1, values.reduce(math.max));
    final step = (labels.length / 6).ceil().clamp(1, 999);
    final m = moneyOf(context);
    return Column(children: [
      SizedBox(
        height: 140,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Tooltip(
                message: '${labels[i]}: ${m(values[i])}',
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  height: math.max(3, 140 * values[i] / mx),
                  decoration: BoxDecoration(color: values[i] == 0 ? context.c.soft : color, borderRadius: const BorderRadius.vertical(top: Radius.circular(4))),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 4),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (var i = 0; i < labels.length; i += step) Text(labels[i], style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: context.c.mute)),
      ]),
    ]);
  }
}

class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.value, required this.color});
  final double value;
  final Color color;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(value: value.clamp(0, 1), minHeight: 10, backgroundColor: context.c.soft, color: color),
      );
}

Color kindColor(BuildContext c, TxKind k) => switch (k) {
      TxKind.expense => c.c.expense,
      TxKind.income => c.c.income,
      TxKind.transfer => Theme.of(c).colorScheme.onSurface,
    };
