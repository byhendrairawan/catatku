import 'dart:math' as math;

import 'package:animated_flip_counter/animated_flip_counter.dart';
import 'package:material_ui/material_ui.dart';

export '../../platform/sfx.dart' show Sfx;
export 'cover.dart' show KawungPainter, Motif, NotebookCover;
export 'mascot.dart' show Mascot, Mood;
export 'motion.dart';
export 'segmented.dart' show Segmented;
import '../../core/icons.dart';
import '../../core/look.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import 'cover.dart';
import 'feedback.dart';

/// Angka yang beranimasi halus saat berubah.
class AnimatedAmount extends StatelessWidget {
  const AnimatedAmount(
    this.value, {
    super.key,
    required this.format,
    this.style,
  });
  final int value;
  final String Function(int) format;
  final TextStyle? style;

  static final _parts = RegExp(
    r"^(\D*?)(\d{1,3}(?:([.,' \u00a0])\d{3})+|\d+)(\D*)$",
  );

  @override
  Widget build(BuildContext context) {
    final calm = MediaQuery.disableAnimationsOf(context);
    final text = format(value);
    final m = _parts.firstMatch(text);
    final digits = m?.group(2)?.replaceAll(RegExp(r'\D'), '');
    // Angka berputar ala odometer bila formatnya bilangan bulat biasa
    // (mis. "Rp1.250.000"); format lain (disembunyikan, desimal) memakai teks.
    if (m != null && digits != null && int.tryParse(digits) == value.abs()) {
      return Semantics(
        label: text,
        excludeSemantics: true,
        child: AnimatedFlipCounter(
          value: value.abs(),
          prefix: m.group(1),
          suffix: m.group(4),
          thousandSeparator: m.group(3),
          textStyle: style,
          duration: Duration(milliseconds: calm ? 0 : 650),
          curve: Curves.easeOutCubic,
        ),
      );
    }
    return Text(text, style: style, maxLines: 1);
  }
}

/// Kartu utama di atas setiap tab: sampul buku catatan dengan teks putih.
class HeroCard extends StatelessWidget {
  const HeroCard({
    super.key,
    required this.label,
    required this.amount,
    this.caption,
    this.stats = const [],
    this.top,
    this.amountColor,
    this.trend,
    this.trendLabel = '7 hari terakhir',
    this.progress,
    this.progressLabel = '',
    this.motif = Motif.kawung,
    this.compact = false,
    this.large = false,
  });
  final String label;
  final int amount;

  /// Angka utama sebesar mungkin; dipakai di mozaik Beranda.
  final bool large;

  /// Lebih pendek: [top] sebaris dengan label, rincian tanpa kotak.
  final bool compact;

  /// Motif batik sampul; tiap tab punya motifnya sendiri.
  final Motif motif;

  /// Grafik mini di sisi kanan angka utama (mis. pengeluaran 7 hari).
  final List<int>? trend;
  final String trendLabel;

  /// Batang terpakai di bawah angka utama, 0 sampai 1 (null = tidak ada).
  final double? progress;
  final String progressLabel;
  final Widget? caption;
  final List<HeroStat> stats;
  final Widget? top;
  final Color? amountColor;

  Widget get _label => Text(
    label,
    style: const TextStyle(
      color: Color(0xCCFFFFFF),
      fontWeight: FontWeight.w500,
      fontSize: 14,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final big = large || context.wide ? 40.0 : 32.0;
    // Beranda: pemandangan utuh di kanan, jadi angkanya berhenti sebelum itu.
    final vivid = large && stats.isEmpty && !isBigText(context);
    return NotebookCover(
      vivid: vivid,
      motif: motif,
      padding: compact
          ? const EdgeInsets.fromLTRB(20, 14, 20, 14)
          : EdgeInsets.all(context.wide ? 24 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (compact && isBigText(context)) ...[
            ?top,
            _label,
          ] else if (compact)
            // Pilihan buku paling lebar separuh, supaya label cukup sebaris.
            LayoutBuilder(
              builder: (context, box) => Row(
                children: [
                  Expanded(child: _label),
                  if (top != null) ...[
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: box.maxWidth / 2),
                      child: top,
                    ),
                  ],
                ],
              ),
            ),
          if (compact)
            const SizedBox(height: 4)
          else if (top != null) ...[
            top!,
            const SizedBox(height: 16),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!compact) ...[_label, const SizedBox(height: 6)],
                    _Clear(
                      on: vivid,

                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: AnimatedAmount(
                          amount,
                          format: (v) => m(v),
                          style: TextStyle(
                            color: amountColor ?? Colors.white,
                            fontSize: big,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.5,
                            height: 1.1,
                            fontFeatures: moneyFeatures,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (trend != null &&
                  trend!.length > 1 &&
                  trend!.any((v) => v != 0)) ...[
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Sparkline(
                      values: trend!,
                      width: context.wide ? 132 : 104,
                      height: compact ? 30 : 42,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      trendLabel,
                      style: const TextStyle(
                        color: Color(0xB3FFFFFF),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
          if (caption != null) ...[
            const SizedBox(height: 8),
            DefaultTextStyle.merge(
              style: const TextStyle(
                color: Color(0xD9FFFFFF),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
              child: _Clear(on: vivid, child: caption!),
            ),
          ],
          if (progress != null) ...[
            SizedBox(height: compact ? 8 : 16),
            _HeroProgress(value: progress!, label: progressLabel, clear: vivid),
          ],
          if (stats.isNotEmpty) ...[
            SizedBox(height: compact ? 10 : 16),
            // Huruf besar: angka bertumpuk, tidak dikecilkan.
            Flex(
              direction: isBigText(context) ? Axis.vertical : Axis.horizontal,
              children: [
                for (final (i, s) in stats.indexed) ...[
                  if (i > 0) const SizedBox(width: 10, height: 8),
                  if (isBigText(context)) s else Expanded(child: s),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Menahan teks supaya tidak menimpa pemandangan di sisi kanan sampul.
class _Clear extends StatelessWidget {
  const _Clear({required this.on, required this.child, this.share = .64});
  final bool on;
  final double share;
  final Widget child;
  @override
  Widget build(BuildContext context) => !on
      ? child
      : FractionallySizedBox(
          widthFactor: share,
          alignment: Alignment.centerLeft,
          child: Align(
            alignment: Alignment.centerLeft,
            heightFactor: 1,
            child: child,
          ),
        );
}

class _HeroProgress extends StatelessWidget {
  const _HeroProgress({
    required this.value,
    required this.label,
    this.clear = false,
  });
  final bool clear;
  final double value;
  final String label;
  static const _coin = 24.0;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // Tinggi tetap di luar LayoutBuilder supaya sampul bisa disejajarkan
      // dengan kotak lain (IntrinsicHeight).
      SizedBox(
        height: _coin,
        child: LayoutBuilder(
          builder: (context, box) => TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) {
              const coin = _coin;
              final x = (box.maxWidth - coin) * v;
              return Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .18),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  Container(
                    width: x + coin / 2,
                    height: 8,
                    decoration: BoxDecoration(
                      // Hampir habis atau lewat: jingga, tetap terbaca di
                      // atas semua tema.
                      color: value > .9
                          ? const Color(0xFFFF9F5A)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  // Koin dari logo menggelinding sampai bagian yang terpakai.
                  Positioned(
                    left: x,
                    child: Transform.rotate(
                      angle: x / (coin / 2),
                      child: CustomPaint(
                        size: const Size.square(coin),
                        painter: CoinPainter(rim: context.c.hero[1]),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
      const SizedBox(height: 6),
      _Clear(
        on: clear,
        share: .82,
        child: Text(
          label,
          style: const TextStyle(
            color: Color(0xCCFFFFFF),
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    ],
  );
}

/// Grafik garis mini putih untuk kartu bergradasi; titik terakhir disorot.
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    this.width = 104,
    this.height = 42,
    this.color = Colors.white,
  });
  final List<int> values;
  final double width, height;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    return Semantics(
      label: 'Grafik tren: ${values.map(m.short).join(', ')}',
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        height: height,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: Motion.of(context, const Duration(milliseconds: 1000)),
          curve: Curves.easeOutCubic,
          builder: (_, t, _) => MorphSeries(
            values: values,
            builder: (_, v) => CustomPaint(painter: _SparkPainter(v, color, t)),
          ),
        ),
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.v, this.color, this.t);
  final List<int> v;
  final Color color;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) return;
    final mx = math.max(1, v.reduce(math.max)).toDouble();
    const pad = 5.0;
    final h = size.height - pad * 2;
    Offset pt(int i) => Offset(
      pad + (size.width - pad * 2) * i / (v.length - 1),
      pad + h * (1 - v[i] / mx * t),
    );
    final path = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < v.length; i++) {
      final a = pt(i - 1), b = pt(i);
      final cx = (a.dx + b.dx) / 2;
      path.cubicTo(cx, a.dy, cx, b.dy, b.dx, b.dy);
    }
    final area = Path.from(path)
      ..lineTo(pt(v.length - 1).dx, size.height)
      ..lineTo(pt(0).dx, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: .28), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final last = pt(v.length - 1);
    canvas.drawCircle(last, 5.5, Paint()..color = color.withValues(alpha: .3));
    canvas.drawCircle(last, 3.2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SparkPainter o) =>
      o.t != t || o.v != v || o.color != color;
}

class HeroStat extends StatelessWidget {
  const HeroStat({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.plain = false,
  });
  final String label, value;

  /// Tanpa kotak, untuk sampul ringkas.
  final bool plain;

  /// Kunci ikon.
  final String? icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: plain
        ? EdgeInsets.zero
        : const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: plain
        ? null
        : BoxDecoration(
            color: Colors.white.withValues(alpha: .10),
            borderRadius: context.look.small,
            border: Border.all(color: Colors.white.withValues(alpha: .10)),
          ),
    child: Row(
      children: [
        if (icon != null) ...[
          ArtIcon(icon!, size: 25, color: context.look.glint),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xB3FFFFFF),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    fontFeatures: moneyFeatures,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Tombol kaca kecil untuk dipakai di dalam HeroCard.
class GlassButton extends StatelessWidget {
  const GlassButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.trailing,
  });
  final String label;
  final IconData? icon;
  final IconData? trailing;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    // Di atas pemandangan butuh alas yang pekat.
    color: context.c.hero[1].withValues(alpha: .9),
    shape: StadiumBorder(
      side: BorderSide(color: Colors.white.withValues(alpha: .14)),
    ),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Container(
        // Area sentuh minimal 48 px (pedoman aksesibilitas Android).
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: Colors.white),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 4),
              Icon(trailing, size: 14, color: Colors.white),
            ],
          ],
        ),
      ),
    ),
  );
}
