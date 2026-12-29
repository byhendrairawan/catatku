import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

export '../../platform/sfx.dart' show Sfx;
export 'cover.dart' show KawungPainter, Motif, NotebookCover;
export 'mascot.dart' show Mascot, Mood;
export 'motion.dart';
export 'segmented.dart' show Segmented;
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import 'badges.dart';
import 'feedback.dart';

/// Warna irisan grafik: rona kategorinya tetap, tetapi yang terlalu mirip
/// dengan irisan sebelumnya dibuat lebih gelap atau terang supaya beda.
/// Donat, keterangan, dan batang harus memakai fungsi yang sama.
List<Color> sliceColors(List<Slice> slices, {required bool dark}) =>
    distinct([for (final s in slices) toneOf(s.color, dark: dark)], dark: dark);

class Slice {
  Slice(this.label, this.value, this.color, {this.icon = 'dots', this.id});
  final String label;
  final int value;
  final int color;
  final String icon;
  final String? id;
}

/// Donat tipis dengan ujung membulat dan celah antar irisan; [center] tampil di tengah.
/// Ketuk irisan untuk menyorotnya: tengah donat menampilkan nama, jumlah, dan
/// persentase irisan itu. Ketuk lagi untuk kembali.
class Donut extends StatefulWidget {
  const Donut({
    super.key,
    required this.slices,
    this.size = 160,
    this.center,
    this.interactive = true,
  });
  final List<Slice> slices;
  final double size;
  final Widget? center;
  final bool interactive;
  @override
  State<Donut> createState() => _DonutState();
}

class _DonutState extends State<Donut> {
  /// Irisan terpilih disimpan menurut id/nama, bukan urutan, supaya saat
  /// periode atau jenis diganti sorotan tidak pindah ke kategori lain.
  String? selKey;

  static String _key(Slice s) => s.id ?? '#${s.label}';

  int? get sel {
    if (selKey == null) return null;
    final i = widget.slices.indexWhere((s) => _key(s) == selKey);
    return i < 0 ? null : i;
  }

  void _tap(Offset p) {
    final r = widget.size / 2;
    final d = p - Offset(r, r);
    final dist = d.distance;
    final stroke = r * .2;
    if (dist < r - stroke * 1.9 || dist > r + 4) {
      setState(() => selKey = null);
      return;
    }
    final total = widget.slices.fold<int>(0, (a, x) => a + x.value);
    if (total == 0) return;
    var ang = math.atan2(d.dy, d.dx) + math.pi / 2;
    if (ang < 0) ang += math.pi * 2;
    var acc = 0.0;
    for (final x in widget.slices) {
      acc += x.value / total * math.pi * 2;
      if (ang <= acc) {
        haptic(context);
        final k = _key(x);
        setState(() => selKey = selKey == k ? null : k);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final slices = widget.slices;
    final total = slices.fold<int>(0, (a, x) => a + x.value);
    final sel = this.sel;
    final s = sel == null ? null : slices[sel];
    Widget? center = widget.center;
    if (s != null) {
      final m = moneyOf(context);
      center = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            s.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: context.c.mute,
            ),
          ),
          FittedBox(
            child: Text(
              m.short(s.value),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: toneOf(s.color, dark: context.c.dark),
              ),
            ),
          ),
          Text(
            fmtPercent(s.value / math.max(1, total)),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: context.c.mute,
            ),
          ),
        ],
      );
    }
    final m = moneyOf(context);
    final summary = [
      for (final x in slices)
        '${x.label} ${m.short(x.value)} '
            '(${(x.value / math.max(1, total) * 100).round()}%)',
    ].join(', ');
    final body = SizedBox(
      width: widget.size,
      height: widget.size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Motion.of(context, const Duration(milliseconds: 800)),
        curve: Curves.easeOutCubic,
        builder: (_, t, _) => TweenAnimationBuilder<double>(
          tween: Tween(end: sel == null ? 0 : 1),
          duration: Motion.of(context, const Duration(milliseconds: 220)),
          curve: Curves.easeOut,
          builder: (_, pop, _) => Morph<_Shares>(
            value: _Shares.of(slices, dark: context.c.dark),
            lerp: _Shares.lerp,
            same: (a, b) => a == b,
            builder: (context, shares) => CustomPaint(
              painter: _DonutPainter(
                shares,
                context.c.soft,
                t,
                sel: sel,
                pop: pop,
              ),
              child: center == null
                  ? null
                  : Center(
                      child: Padding(
                        padding: EdgeInsets.all(widget.size * .2),
                        child: AnimatedSwitcher(
                          duration: Motion.of(context, Motion.quick),
                          child: KeyedSubtree(
                            key: ValueKey(sel),
                            child: center,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
    if (!widget.interactive || slices.isEmpty) {
      return Semantics(label: summary, child: body);
    }
    return Semantics(
      label: summary,
      hint: 'Ketuk irisan untuk melihat rinciannya',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) => _tap(d.localPosition),
        child: body,
      ),
    );
  }
}

/// Porsi tiap irisan (jumlahnya 1) beserta warnanya, supaya donat dan batang
/// bertumpuk bisa mengalir dari satu periode ke periode lain.
@immutable
class _Shares {
  const _Shares(this.parts, this.colors);
  factory _Shares.of(List<Slice> slices, {required bool dark}) {
    final total = slices.fold<int>(0, (a, x) => a + x.value);
    return _Shares([
      for (final s in slices) total == 0 ? 0 : s.value / total,
    ], sliceColors(slices, dark: dark));
  }
  final List<double> parts;
  final List<Color> colors;

  static _Shares lerp(_Shares a, _Shares b, double t) {
    final n = math.max(a.parts.length, b.parts.length);
    double part(_Shares s, int i) => i < s.parts.length ? s.parts[i] : 0;
    return _Shares(
      [for (var i = 0; i < n; i++) part(a, i) * (1 - t) + part(b, i) * t],
      [
        for (var i = 0; i < n; i++)
          Color.lerp(
            i < a.colors.length ? a.colors[i] : b.colors[i],
            i < b.colors.length ? b.colors[i] : a.colors[i],
            t,
          )!,
      ],
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _Shares &&
      listEquals(other.parts, parts) &&
      listEquals(other.colors, colors);
  @override
  int get hashCode =>
      Object.hash(Object.hashAll(parts), Object.hashAll(colors));
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.shares, this.empty, this.t, {this.sel, this.pop = 0});
  final _Shares shares;
  final Color empty;
  final double t, pop;
  final int? sel;
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final stroke = r * .2;
    final rect = Rect.fromCircle(
      center: Offset(r, r),
      radius: r - stroke / 2 - 3,
    );
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = empty,
    );
    final shown = shares.parts.where((p) => p > 0).length;
    final gap = shown > 1 ? stroke / (r - stroke / 2) * 1.05 : 0.0;
    var a = -math.pi / 2;
    for (final (i, part) in shares.parts.indexed) {
      final sweep = part * math.pi * 2 * t;
      if (sweep - gap > 0.001) {
        final on = sel == i;
        final dim = sel != null && !on;
        final col = shares.colors[i];
        canvas.drawArc(
          on ? rect.inflate(3 * pop) : rect,
          a + gap / 2,
          sweep - gap,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = on ? stroke + 6 * pop : stroke
            ..color = dim ? col.withValues(alpha: 1 - .6 * pop) : col,
        );
      }
      a += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter o) =>
      o.t != t ||
      o.shares != shares ||
      o.empty != empty ||
      o.sel != sel ||
      o.pop != pop;
}

/// Cincin progres (target tabungan, anggaran).
class Ring extends StatelessWidget {
  const Ring({
    super.key,
    required this.value,
    required this.color,
    this.size = 56,
    this.stroke = 6,
    this.child,
  });
  final double value;
  final Color color;
  final double size, stroke;
  final Widget? child;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
      duration: Motion.of(context, const Duration(milliseconds: 800)),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => CustomPaint(
        painter: _RingPainter(v, color, context.c.soft, stroke),
        child: child == null ? null : Center(child: child),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.color, this.track, this.stroke);
  final double v, stroke;
  final Color color, track;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.width / 2 - stroke / 2,
    );
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track,
    );
    if (v > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * v,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter o) => o.v != v || o.color != color;
}

class Legend extends StatelessWidget {
  const Legend({super.key, required this.slices, this.max = 5});
  final List<Slice> slices;
  final int max;
  @override
  Widget build(BuildContext context) {
    final total = slices.fold<int>(0, (s, x) => s + x.value);
    if (total == 0) {
      return Text(
        'Belum ada catatan di periode ini',
        style: TextStyle(color: context.c.mute),
      );
    }
    // Huruf besar: persen turun ke bawah nama, bukan mendorongnya keluar.
    final big = isBigText(context);
    Widget percent(Slice s) => Text(
      fmtPercent(s.value / total),
      style: TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 14,
        color: context.c.mute,
        fontFeatures: moneyFeatures,
      ),
    );
    final colors = sliceColors(slices, dark: context.c.dark);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, s) in slices.take(max).indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: colors[i],
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.label,
                        maxLines: isBigText(context) ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      if (big) percent(s),
                    ],
                  ),
                ),
                if (!big) ...[const SizedBox(width: 8), percent(s)],
              ],
            ),
          ),
        if (slices.length > max)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 0, 4),
            child: Text(
              '${slices.length - max} lainnya',
              style: TextStyle(fontSize: 13, color: context.c.mute),
            ),
          ),
      ],
    );
  }
}

/// Grafik garis halus (kurva) dengan isian gradasi.
class LineChart extends StatelessWidget {
  const LineChart({
    super.key,
    required this.values,
    required this.labels,
    required this.color,
    this.height = 180,
    this.zeroBased = true,
    this.markLowest = false,
    this.format,
  });
  final List<int> values;
  final List<String> labels;
  final Color color;
  final double height;

  /// Skala selalu memuat nol. Matikan hanya untuk grafik harga atau nilai aset;
  /// isian di bawah garis lalu dihilangkan supaya tidak terbaca sebagai jumlah.
  final bool zeroBased;

  /// Sorot titik terendah (bukan tertinggi), mis. untuk perkiraan saldo.
  final bool markLowest;
  final String Function(int)? format;
  @override
  Widget build(BuildContext context) => Semantics(
    label: [
      for (var i = 0; i < values.length && i < labels.length; i++)
        if (labels[i].isNotEmpty)
          '${labels[i]}: ${format?.call(values[i]) ?? moneyOf(context).short(values[i])}',
    ].join(', '),
    child: SizedBox(
      height: height,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Motion.of(context, const Duration(milliseconds: 900)),
        curve: Curves.easeOutCubic,
        builder: (_, t, _) => MorphSeries(
          values: values,
          builder: (context, v) => CustomPaint(
            size: Size.infinite,
            painter: _LinePainter(
              v,
              labels,
              color,
              context.c.mute,
              context.c.line,
              context.c.surface,
              zeroBased,
              format ?? (v) => '$v',
              t,
              lowest: markLowest,
              warn: context.c.expense,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Batas atas dan bawah sumbu grafik garis. Dengan [zero], nol selalu termasuk
/// supaya penurunan kecil tidak terlihat seperti habis.
({double lo, double hi}) chartRange(List<int> v, {required bool zero}) {
  var lo = v.reduce(math.min).toDouble(), hi = v.reduce(math.max).toDouble();
  if (zero) {
    lo = math.min(lo, 0);
    hi = math.max(hi, 0);
  }
  return (lo: lo, hi: hi);
}

class _LinePainter extends CustomPainter {
  _LinePainter(
    this.v,
    this.l,
    this.color,
    this.mute,
    this.line,
    this.surface,
    this.zero,
    this.fmt,
    this.t, {
    this.lowest = false,
    required this.warn,
  });
  final bool lowest;
  final Color warn;
  final List<int> v;
  final List<String> l;
  final Color color, mute, line, surface;
  final bool zero;
  final String Function(int) fmt;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    if (v.isEmpty) return;
    const mr = 4.0, mt = 26.0, mb = 24.0;
    final h = size.height - mt - mb;
    final (lo: mn, hi: mx) = chartRange(v, zero: zero);
    // Angka sumbu di kiri: atas, tengah, bawah. Yang kembar cukup sekali.
    final axis = <(double, TextPainter)>[];
    final seen = <String>{};
    for (final k in mx == mn ? const [2] : const [0, 2, 1]) {
      final s = fmt((mx - (mx - mn) * k / 2).round());
      if (seen.add(s)) axis.add((mt + h * k / 2, _label(s, mute)));
    }
    final ml = axis.fold(0.0, (a, x) => math.max(a, x.$2.width)) + 10;
    for (final (yy, tp) in axis) {
      tp.paint(canvas, Offset(ml - 10 - tp.width, yy - tp.height / 2));
    }
    final w = size.width - ml - mr;
    final span = (mx - mn) == 0 ? 1.0 : mx - mn;
    double x(int i) => ml + (v.length < 2 ? w / 2 : w * i / (v.length - 1));
    double y(int i) => mt + h * (1 - (v[i] - mn) / span * t);
    final dash = Paint()
      ..color = line
      ..strokeWidth = 1;
    for (var k = 0; k <= 2; k++) {
      final yy = mt + h * k / 2;
      for (var xx = ml; xx < ml + w; xx += 6) {
        canvas.drawLine(
          Offset(xx, yy),
          Offset(math.min(xx + 3, ml + w), yy),
          dash,
        );
      }
    }
    // Garis nol bila nilainya sempat minus.
    if (mn < 0 && mx > 0) {
      final z = mt + h * (1 + mn / span * t);
      canvas.drawLine(
        Offset(ml, z),
        Offset(ml + w, z),
        Paint()
          ..color = warn.withValues(alpha: .5)
          ..strokeWidth = 1.2,
      );
    }
    final path = Path()..moveTo(x(0), y(0));
    for (var i = 1; i < v.length; i++) {
      final cx = (x(i - 1) + x(i)) / 2;
      path.cubicTo(cx, y(i - 1), cx, y(i), x(i), y(i));
    }
    // Isian berhenti di garis nol, juga saat nilainya minus.
    final base = mt + h * (1 + mn / span * t);
    final area = Path.from(path)
      ..lineTo(x(v.length - 1), base)
      ..lineTo(x(0), base)
      ..close();
    if (zero) {
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: .22),
              color.withValues(alpha: .04),
            ],
          ).createShader(Rect.fromLTWH(0, mt, size.width, h)),
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    final mi = v.indexOf(v.reduce(lowest ? math.min : math.max));
    if (mx > 0 || lowest) {
      final pt = Offset(x(mi), y(mi));
      canvas.drawCircle(pt, 6, Paint()..color = surface);
      canvas.drawCircle(
        pt,
        4,
        Paint()..color = lowest && v[mi] < 0 ? warn : color,
      );
      _text(
        canvas,
        fmt(v[mi]),
        Offset(x(mi).clamp(ml + 26, size.width - 34), y(mi) - 22),
        mute,
        center: true,
      );
    }
    final step = (v.length / (size.width < 520 ? 4 : 7)).ceil().clamp(1, 999);
    for (var i = 0; i < l.length; i += step) {
      _text(
        canvas,
        l[i],
        Offset(x(i).clamp(ml + 12, size.width - 18), size.height - 16),
        mute,
        center: true,
      );
    }
  }

  TextPainter _label(String s, Color col) => TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        color: col,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        fontFamily: kFont,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  void _text(Canvas c, String s, Offset o, Color col, {bool center = false}) {
    final tp = _label(s, col);
    tp.paint(c, Offset(center ? o.dx - tp.width / 2 : o.dx, o.dy));
  }

  @override
  bool shouldRepaint(covariant _LinePainter o) =>
      o.t != t ||
      o.v != v ||
      o.color != color ||
      o.lowest != lowest ||
      o.zero != zero;
}

/// Batang [Histogram], bergradasi lembut: pekat di puncak, ringan di kaki.
class _BarsPainter extends CustomPainter {
  _BarsPainter(
    this.v, {
    required this.t,
    required this.color,
    required this.surface,
    required this.empty,
    this.highlight,
  });
  final List<int> v;
  final double t;
  final Color color, surface, empty;
  final int? highlight;
  @override
  void paint(Canvas canvas, Size size) {
    if (v.isEmpty) return;
    final top = math.max(1, v.reduce(math.max));
    final step = size.width / v.length;
    final dense = v.length > 20;
    final gap = dense ? 1.2 : 3.0;
    for (final (i, x) in v.indexed) {
      final h = math.max(4.0, size.height * x / top * t);
      final rect = Rect.fromLTWH(
        step * i + gap,
        size.height - h,
        math.max(0, step - gap * 2),
        h,
      );
      final on = highlight == null || highlight == i;
      final paint = Paint();
      if (x == 0) {
        paint.color = empty;
      } else {
        paint.shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(surface, color, on ? 1 : .45)!,
            Color.lerp(surface, color, on ? .62 : .25)!,
          ],
        ).createShader(rect);
      }
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          rect,
          topLeft: Radius.circular(dense ? 3 : 6),
          topRight: Radius.circular(dense ? 3 : 6),
          bottomLeft: const Radius.circular(2),
          bottomRight: const Radius.circular(2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter o) =>
      o.t != t ||
      !listEquals(o.v, v) ||
      o.color != color ||
      o.surface != surface ||
      o.empty != empty ||
      o.highlight != highlight;
}

class Histogram extends StatelessWidget {
  const Histogram({
    super.key,
    required this.values,
    required this.labels,
    required this.color,
    this.highlight,
    this.height = 140,
  });
  final List<int> values;
  final List<String> labels;
  final Color color;
  final int? highlight;
  final double height;

  @override
  Widget build(BuildContext context) {
    final step = (labels.length / 6).ceil().clamp(1, 999);
    final style = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: context.c.mute,
    );
    final m = moneyOf(context);
    return Column(
      children: [
        SizedBox(
          height: height,
          child: Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: Motion.of(
                      context,
                      const Duration(milliseconds: 700),
                    ),
                    curve: Curves.easeOutCubic,
                    builder: (_, t, _) => MorphSeries(
                      values: values,
                      builder: (context, v) => CustomPaint(
                        painter: _BarsPainter(
                          v,
                          t: t,
                          color: color,
                          surface: context.c.surface,
                          empty: context.c.soft,
                          highlight: highlight,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < values.length; i++)
                    Expanded(
                      child: Tooltip(
                        message: '${labels[i]}: ${m.tight(values[i])}',
                        child: const SizedBox.expand(),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // Sedikit batang: tiap label tepat di bawah batangnya.
        if (labels.length <= 7)
          Row(
            children: [
              for (final x in labels)
                Expanded(
                  child: Text(
                    x,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: style,
                  ),
                ),
            ],
          )
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < labels.length; i += step)
                Text(labels[i], style: style),
            ],
          ),
      ],
    );
  }
}

class ProgressBar extends StatelessWidget {
  const ProgressBar({
    super.key,
    required this.value,
    required this.color,
    this.height = 8,
  });
  final double value;
  final Color color;
  final double height;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: TweenAnimationBuilder<double>(
      tween: Tween(
        begin: 0,
        end: value.isFinite ? value.clamp(0, 1).toDouble() : 0,
      ),
      duration: Motion.of(context, const Duration(milliseconds: 700)),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) =>
          CustomPaint(painter: _TrackPainter(v, color, context.c.soft)),
    ),
  );
}

/// Batang kemajuan. Digambar, bukan diatur lebarnya: selama bergerak susunan
/// layar di sekitarnya tidak perlu dihitung ulang.
class _TrackPainter extends CustomPainter {
  _TrackPainter(this.v, this.color, this.track);
  final double v;
  final Color color, track;
  @override
  void paint(Canvas canvas, Size size) {
    final round = Radius.circular(size.height / 2);
    void bar(double w, Color c) => canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, size.height), round),
      Paint()..color = c,
    );
    bar(size.width, track);
    if (v > 0) bar(size.width * v, color);
  }

  @override
  bool shouldRepaint(_TrackPainter o) =>
      o.v != v || o.color != color || o.track != track;
}

/// Batang bertumpuk: komposisi beberapa bagian dalam satu garis.
class StackedBar extends StatelessWidget {
  const StackedBar({super.key, required this.slices, this.height = 16});
  final List<Slice> slices;
  final double height;
  @override
  Widget build(BuildContext context) {
    final list = slices.where((s) => s.value > 0).toList();
    final total = list.fold(0, (a, s) => a + s.value);
    if (total == 0) return SizedBox(height: height);
    return LayoutBuilder(
      builder: (context, box) => Morph<_Shares>(
        value: _Shares.of(list, dark: context.c.dark),
        lerp: _Shares.lerp,
        same: (a, b) => a == b,
        builder: (context, shares) {
          const gap = 3.0, least = 4.0;
          final n = shares.parts.length;
          final room = math.max(0.0, box.maxWidth - gap * (n - 1));
          // Bagian kecil tetap terlihat; sisanya dibagi sesuai nilainya.
          final raw = [for (final p in shares.parts) math.max(least, room * p)];
          final k = room / raw.fold(0.0, (a, b) => a + b);
          return Row(
            children: [
              for (var i = 0; i < n; i++) ...[
                if (i > 0) const SizedBox(width: gap),
                Container(
                  width: raw[i] * k,
                  height: height,
                  decoration: BoxDecoration(
                    color: shares.colors[i],
                    borderRadius: BorderRadius.horizontal(
                      left: Radius.circular(i == 0 ? height / 2 : 3),
                      right: Radius.circular(i == n - 1 ? height / 2 : 3),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Warna grafik: pengeluaran memakai cokelat soga, bukan merah peringatan.
Color chartColor(BuildContext c, TxKind k) =>
    k == TxKind.expense ? c.c.spend : kindColor(c, k);
