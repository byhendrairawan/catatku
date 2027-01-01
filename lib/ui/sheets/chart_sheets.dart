import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/calc.dart';
import '../../domain/forecast.dart';
import '../../domain/month_story.dart';
import '../../domain/visuals.dart';
import '../../platform/share_files.dart';
import '../widgets/common.dart';
import 'form_parts.dart' show panelBody;
import 'forecast_sheet.dart' show forecastOf;
import 'money_plan_sheets.dart' show sheetNote;

Future<void> openCashCalendar(BuildContext c) =>
    showPanel(c, (_) => const CashCalendarSheet());
Future<void> openMoneyFlow(BuildContext c) =>
    showPanel(c, (_) => const MoneyFlowSheet());
Future<void> openYearHeat(BuildContext c) =>
    showPanel(c, (_) => const YearHeatSheet());
Future<void> openTreemap(BuildContext c) =>
    showPanel(c, (_) => const TreemapSheet());
Future<void> openMonthStory(BuildContext c) =>
    showPanel(c, (_) => const MonthStorySheet());

String _monthName(DateRange r) =>
    '${bulanPanjang[r.start.month - 1]} ${r.start.year}';

/// Pilih bulan: tombol kiri dan kanan, tidak melewati bulan ini.
Widget _monthPicker(
  BuildContext context,
  DateRange range,
  int off,
  ValueChanged<int> onChanged,
) => Row(
  children: [
    IconButton(
      tooltip: 'Bulan sebelumnya',
      onPressed: () => onChanged(off - 1),
      icon: const Icon(PhB.caretLeft),
    ),
    Expanded(
      child: Text(
        _monthName(range),
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    IconButton(
      tooltip: 'Bulan berikutnya',
      onPressed: off >= 0 ? null : () => onChanged(off + 1),
      icon: const Icon(PhB.caretRight),
    ),
  ],
);

DateRange _range(BuildContext context, int off) => periodRange(
  PeriodType.month,
  off,
  DateTime.now(),
  monthStart: context.repo.settings.monthStart,
  weekStart: context.repo.settings.weekStart,
);

// ---------------------------------------------------------- kalender arus kas

class CashCalendarSheet extends StatefulWidget {
  const CashCalendarSheet({super.key});
  @override
  State<CashCalendarSheet> createState() => _CashCalendarSheetState();
}

class _CashCalendarSheetState extends State<CashCalendarSheet> {
  DateTime? picked;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final m = moneyOf(context);
    final f = forecastOf(context.repo, 35);
    final byDay = <DateTime, List<ForecastEvent>>{};
    for (final e in f.events) {
      (byDay[dayOf(e.date)] ??= []).add(e);
    }
    final week = context.repo.settings.weekStart;
    final first = f.days.first;
    final lead = (first.weekday - week + 7) % 7;
    final day = picked ?? first;
    final at = f.days.indexWhere((d) => dayOf(d) == dayOf(day));
    final events = byDay[dayOf(day)] ?? const <ForecastEvent>[];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Kalender arus kas',
          subtitle: 'Gaji, tagihan, dan perkiraan saldo 5 minggu ke depan',
        ),
        panelBody([
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Text(
                    hariPendek[(week - 1 + i) % 7],
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: c.mute),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            childAspectRatio: .78,
            children: [
              for (var i = 0; i < lead; i++) const SizedBox(),
              for (var i = 0; i < f.days.length; i++)
                _CashDay(
                  date: f.days[i],
                  balance: f.balances[i],
                  events: byDay[dayOf(f.days[i])] ?? const [],
                  selected: dayOf(f.days[i]) == dayOf(day),
                  onTap: () => setState(() => picked = f.days[i]),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(fday(day), style: const TextStyle(fontWeight: FontWeight.w600)),
          if (at >= 0)
            Text(
              'Perkiraan saldo akhir hari: ${m(f.balances[at])}',
              style: TextStyle(color: f.balances[at] < 0 ? c.expense : c.mute),
            ),
          for (final e in events)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(e.label),
              trailing: Text(
                m(e.amount.abs(), sign: e.amount >= 0 ? '+' : '-'),
                style: TextStyle(
                  color: e.amount >= 0 ? c.income : c.expense,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          if (events.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Tidak ada gaji atau tagihan terjadwal.',
                style: TextStyle(color: c.mute),
              ),
            ),
          sheetNote(
            context,
            f.shortDay == null
                ? 'Saldo diperkirakan cukup sampai akhir kalender.'
                : 'Saldo diperkirakan kurang mulai ${fdate(f.shortDay!)}.',
          ),
        ]),
      ],
    );
  }
}

class _CashDay extends StatelessWidget {
  const _CashDay({
    required this.date,
    required this.balance,
    required this.events,
    required this.selected,
    required this.onTap,
  });
  final DateTime date;
  final int balance;
  final List<ForecastEvent> events;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final m = moneyOf(context);
    final inMoney = events.any((e) => e.amount > 0);
    final out = events.any((e) => e.amount < 0);
    return Semantics(
      button: true,
      selected: selected,
      label:
          '${fdate(date)}, saldo ${m(balance)}'
          '${inMoney ? ', ada uang masuk' : ''}${out ? ', ada tagihan' : ''}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: selected
                ? c.brandSoft
                : balance < 0
                ? c.expense.withValues(alpha: .12)
                : c.soft,
            borderRadius: BorderRadius.circular(10),
            border: selected ? Border.all(color: c.brand, width: 1.5) : null,
          ),
          padding: const EdgeInsets.all(4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${date.day}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
              const Spacer(),
              Row(
                children: [
                  if (inMoney) _dot(c.income),
                  if (out) _dot(c.expense),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  m.tight(balance),
                  style: TextStyle(
                    fontSize: 10,
                    color: balance < 0 ? c.expense : c.mute,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dot(Color col) => Container(
    width: 6,
    height: 6,
    margin: const EdgeInsets.only(right: 3, bottom: 2),
    decoration: BoxDecoration(color: col, shape: BoxShape.circle),
  );
}

// ------------------------------------------------------------- aliran uang

class MoneyFlowSheet extends StatefulWidget {
  const MoneyFlowSheet({super.key});
  @override
  State<MoneyFlowSheet> createState() => _MoneyFlowSheetState();
}

class _MoneyFlowSheetState extends State<MoneyFlowSheet> {
  int off = 0;

  @override
  Widget build(BuildContext context) {
    final range = _range(context, off);
    final flow = moneyFlow(context.repo, range);
    final m = moneyOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Aliran uang',
          subtitle: 'Dari mana uangmu datang dan ke mana perginya',
        ),
        panelBody([
          _monthPicker(context, range, off, (v) => setState(() => off = v)),
          const SizedBox(height: 8),
          if (flow.isEmpty)
            const EmptyLine(
              icon: 'trend',
              text: 'Belum ada pemasukan atau belanja di bulan ini.',
            )
          else ...[
            Semantics(
              label:
                  'Diagram aliran uang ${_monthName(range)}. Masuk: '
                  '${flow.sources.map((n) => '${n.name} ${m(n.amount)}').join(', ')}. '
                  'Keluar: ${flow.targets.map((n) => '${n.name} ${m(n.amount)}').join(', ')}.',
              excludeSemantics: true,
              child: LayoutBuilder(
                builder: (context, box) => CustomPaint(
                  size: Size(
                    box.maxWidth,
                    math.max(flow.sources.length, flow.targets.length) * 44.0 +
                        20,
                  ),
                  painter: _FlowPainter(flow, context.c, m),
                ),
              ),
            ),
            sheetNote(
              context,
              'Kiri: sumber uang. Kanan: ke mana perginya. Makin tebal pitanya, '
              'makin besar jumlahnya.',
            ),
          ],
        ]),
      ],
    );
  }
}

class _FlowPainter extends CustomPainter {
  _FlowPainter(this.flow, this.c, this.m);
  final MoneyFlowChart flow;
  final AppColors c;
  final Money m;

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 8.0, bar = 10.0;
    final total = flow.total.toDouble();
    final labelW = size.width * .3;
    final leftX = labelW, rightX = size.width - labelW - bar;
    final midX = size.width / 2 - bar / 2;
    double usable(int n) => size.height - gap * (n - 1);
    List<(double, double)> stack(List<FlowNode> l) {
      final h = usable(l.length);
      var y = 0.0;
      return [
        for (final n in l)
          () {
            final part = (y, n.amount / total * h);
            y += part.$2 + gap;
            return part;
          }(),
      ];
    }

    final left = stack(flow.sources), right = stack(flow.targets);
    final midH = usable(1);
    final band = Paint()..style = PaintingStyle.fill;
    // Tengah: satu batang untuk seluruh uang.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(midX, 0, bar, midH),
        const Radius.circular(3),
      ),
      Paint()..color = c.brand,
    );
    void ribbon(
      double x1,
      double y1,
      double h1,
      double x2,
      double y2,
      double h2,
      Color col,
    ) {
      final mx = (x1 + x2) / 2;
      final p = Path()
        ..moveTo(x1, y1)
        ..cubicTo(mx, y1, mx, y2, x2, y2)
        ..lineTo(x2, y2 + h2)
        ..cubicTo(mx, y2 + h2, mx, y1 + h1, x1, y1 + h1)
        ..close();
      canvas.drawPath(p, band..color = col.withValues(alpha: .35));
    }

    var midY = 0.0;
    for (var i = 0; i < flow.sources.length; i++) {
      final n = flow.sources[i];
      final (y, h) = left[i];
      final col = Color(n.color);
      final share = n.amount / total * midH;
      ribbon(leftX + bar, y, h, midX, midY, share, col);
      midY += share;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(leftX, y, bar, math.max(2, h)),
          const Radius.circular(3),
        ),
        Paint()..color = col,
      );
      _label(canvas, n, Offset(0, y + h / 2), labelW - 6, TextAlign.right);
    }
    midY = 0;
    for (var i = 0; i < flow.targets.length; i++) {
      final n = flow.targets[i];
      final (y, h) = right[i];
      final col = Color(n.color);
      final share = n.amount / total * midH;
      ribbon(midX + bar, midY, share, rightX, y, h, col);
      midY += share;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(rightX, y, bar, math.max(2, h)),
          const Radius.circular(3),
        ),
        Paint()..color = col,
      );
      _label(
        canvas,
        n,
        Offset(rightX + bar + 6, y + h / 2),
        labelW - 6,
        TextAlign.left,
      );
    }
  }

  void _label(Canvas canvas, FlowNode n, Offset at, double w, TextAlign align) {
    final tp = TextPainter(
      text: TextSpan(
        children: [
          TextSpan(
            text: '${n.name}\n',
            style: TextStyle(
              fontSize: 11,
              color: c.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          TextSpan(
            text: m.tight(n.amount),
            style: TextStyle(fontSize: 10, color: c.mute),
          ),
        ],
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: w);
    tp.paint(
      canvas,
      Offset(
        align == TextAlign.right ? at.dx + w - tp.width : at.dx,
        at.dy - tp.height / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(_FlowPainter old) => old.flow != flow || old.c != c;
}

// ------------------------------------------------------------ kalender belanja

class YearHeatSheet extends StatefulWidget {
  const YearHeatSheet({super.key});
  @override
  State<YearHeatSheet> createState() => _YearHeatSheetState();
}

class _YearHeatSheetState extends State<YearHeatSheet> {
  late int year = DateTime.now().year;
  DateTime? picked;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final m = moneyOf(context);
    final sums = dailySpendOf(context.repo, year);
    final cap = heatCap(sums.values);
    final jan1 = DateTime(year);
    final lead = jan1.weekday - 1; // Senin di atas
    final daysInYear = DateTime(year + 1).difference(jan1).inDays;
    final weeks = ((lead + daysInYear) / 7).ceil();
    final today = dayOf(DateTime.now());
    const cell = 13.0, gapW = 3.0;
    final colors = [
      c.soft,
      Color.lerp(c.soft, c.expense, .3)!,
      Color.lerp(c.soft, c.expense, .5)!,
      Color.lerp(c.soft, c.expense, .72)!,
      c.expense,
    ];
    final quiet = [
      for (var i = 0; i < daysInYear; i++)
        if (!jan1.add(Duration(days: i)).isAfter(today) &&
            (sums[DateTime(year, 1, 1 + i)] ?? 0) == 0)
          i,
    ].length;
    final total = sums.values.fold<int>(0, (a, b) => a + b);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Kalender belanja',
          subtitle: 'Setahun dalam satu layar: makin gelap, makin besar',
        ),
        panelBody([
          Row(
            children: [
              IconButton(
                tooltip: 'Tahun sebelumnya',
                onPressed: () => setState(() => year--),
                icon: const Icon(PhB.caretLeft),
              ),
              Expanded(
                child: Text(
                  '$year',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: 'Tahun berikutnya',
                onPressed: year >= DateTime.now().year
                    ? null
                    : () => setState(() => year++),
                icon: const Icon(PhB.caretRight),
              ),
            ],
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: year == DateTime.now().year,
            child: SizedBox(
              width: weeks * (cell + gapW),
              height: 7 * (cell + gapW) + 18,
              child: Stack(
                children: [
                  for (var mo = 0; mo < 12; mo++)
                    Positioned(
                      left:
                          ((lead +
                                  DateTime(
                                    year,
                                    mo + 1,
                                  ).difference(jan1).inDays) ~/
                              7) *
                          (cell + gapW),
                      top: 0,
                      child: Text(
                        bulan[mo],
                        style: TextStyle(fontSize: 10, color: c.mute),
                      ),
                    ),
                  for (var i = 0; i < daysInYear; i++)
                    () {
                      final d = DateTime(year, 1, 1 + i);
                      final k = lead + i;
                      final v = sums[d] ?? 0;
                      final future = d.isAfter(today);
                      return Positioned(
                        left: (k ~/ 7) * (cell + gapW),
                        top: 18 + (k % 7) * (cell + gapW),
                        child: GestureDetector(
                          onTap: () => setState(() => picked = d),
                          child: Container(
                            width: cell,
                            height: cell,
                            decoration: BoxDecoration(
                              color: future
                                  ? Colors.transparent
                                  : colors[heatLevel(v, cap)],
                              borderRadius: BorderRadius.circular(3),
                              border: picked == d
                                  ? Border.all(color: c.ink, width: 1.5)
                                  : future
                                  ? Border.all(color: c.line)
                                  : null,
                            ),
                          ),
                        ),
                      );
                    }(),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            picked == null
                ? 'Ketuk kotak untuk melihat belanja hari itu.'
                : '${fday(picked!)}: ${(sums[picked] ?? 0) == 0 ? 'tanpa belanja' : m(sums[picked]!)}',
            style: TextStyle(color: picked == null ? c.mute : c.ink),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('Sedikit', style: TextStyle(fontSize: 11, color: c.mute)),
              const SizedBox(width: 6),
              for (final col in colors)
                Container(
                  width: 12,
                  height: 12,
                  margin: const EdgeInsets.only(right: 3),
                  decoration: BoxDecoration(
                    color: col,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              const SizedBox(width: 3),
              Text('Banyak', style: TextStyle(fontSize: 11, color: c.mute)),
            ],
          ),
          sheetNote(
            context,
            'Total $year ${m(total)} · $quiet hari tanpa belanja.',
          ),
        ]),
      ],
    );
  }
}

// ------------------------------------------------------------- peta kotak

class TreemapSheet extends StatefulWidget {
  const TreemapSheet({super.key});
  @override
  State<TreemapSheet> createState() => _TreemapSheetState();
}

class _TreemapSheetState extends State<TreemapSheet> {
  int off = 0;
  FlowNode? parent;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final m = moneyOf(context);
    final r = context.repo;
    final range = _range(context, off);
    final nodes = rootTotals(
      r,
      TxKind.expense,
      range,
      parent: parent?.categoryId,
    );
    final total = nodes.fold<int>(0, (a, n) => a + n.amount);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Peta kategori',
          subtitle: 'Besar kotaknya sesuai besar belanjanya',
        ),
        panelBody([
          _monthPicker(
            context,
            range,
            off,
            (v) => setState(() {
              off = v;
              parent = null;
            }),
          ),
          if (parent != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => parent = null),
                icon: const Icon(PhB.arrowLeft, size: 16),
                label: Text('Semua kategori · ${parent!.name}'),
              ),
            ),
          const SizedBox(height: 8),
          if (nodes.isEmpty)
            const EmptyLine(
              icon: 'pie',
              text: 'Belum ada belanja di bulan ini.',
            )
          else
            LayoutBuilder(
              builder: (context, box) {
                final w = box.maxWidth, h = math.min(w * .9, 420.0);
                final boxes = squarify([for (final n in nodes) n.amount], w, h);
                return SizedBox(
                  width: w,
                  height: h,
                  child: Stack(
                    children: [
                      for (var i = 0; i < nodes.length; i++)
                        Positioned(
                          left: boxes[i].x,
                          top: boxes[i].y,
                          width: boxes[i].w,
                          height: boxes[i].h,
                          child: _Tile(
                            node: nodes[i],
                            share: total <= 0 ? 0 : nodes[i].amount / total,
                            money: m,
                            onTap: parent == null && nodes[i].categoryId != null
                                ? () {
                                    HapticFeedback.selectionClick();
                                    setState(() => parent = nodes[i]);
                                  }
                                : null,
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          sheetNote(
            context,
            parent == null
                ? 'Total ${m(total)}. Ketuk kotak untuk melihat rinciannya.'
                : 'Total ${parent!.name} ${m(total)}.',
          ),
          if (c.dark) const SizedBox.shrink(),
        ]),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.node,
    required this.share,
    required this.money,
    this.onTap,
  });
  final FlowNode node;
  final double share;
  final Money money;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final col = Color(node.color);
    final ink = col.computeLuminance() > .45 ? Colors.black87 : Colors.white;
    return Padding(
      padding: const EdgeInsets.all(1.5),
      child: Semantics(
        button: onTap != null,
        label: '${node.name}, ${money(node.amount)}, ${fmtPercent(share)}',
        excludeSemantics: true,
        child: Material(
          color: col,
          borderRadius: BorderRadius.circular(8),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: LayoutBuilder(
              builder: (context, box) => box.maxWidth < 44 || box.maxHeight < 30
                  ? const SizedBox.expand()
                  : Padding(
                      padding: const EdgeInsets.all(6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            node.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: ink,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (box.maxHeight > 48)
                            Text(
                              '${money.tight(node.amount)} · ${fmtPercent(share)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: ink, fontSize: 11),
                            ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- cerita bulanan

class MonthStorySheet extends StatefulWidget {
  const MonthStorySheet({super.key});
  @override
  State<MonthStorySheet> createState() => _MonthStorySheetState();
}

class _MonthStorySheetState extends State<MonthStorySheet> {
  final page = PageController();
  final shot = GlobalKey();
  int at = 0;
  bool busy = false;

  @override
  void dispose() {
    page.dispose();
    super.dispose();
  }

  Future<void> _share(String month) async {
    setState(() => busy = true);
    try {
      final box =
          shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await box.toImage(pixelRatio: 3);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      final ok = await sharePng(
        data!.buffer.asUint8List(),
        'cerita-${month.toLowerCase().replaceAll(' ', '-')}.png',
        'Ceritaku $month dari Celengin',
      );
      if (ok && !canShareFiles && mounted) toast(context, 'Gambar disimpan');
    } catch (_) {
      if (mounted) toast(context, 'Gambar gagal dibuat, coba lagi');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final m = moneyOf(context);
    final s = monthStory(context.repo, DateTime.now());
    final month = _monthName(s.range);
    final change = s.change;
    final slides = <(String, String, String)>[
      (
        month,
        m(s.spent),
        'keluar dari ${s.count} catatan. Masuk ${m(s.income)}.',
      ),
      if (s.top != null)
        (
          'Paling banyak untuk',
          s.top!.name,
          '${m(s.top!.amount)}, ${fmtPercent(s.topShare)} dari belanjamu.',
        ),
      if (s.bigDay != null)
        (
          'Hari paling boros',
          fday(s.bigDay!),
          'Belanja ${m(s.bigDayAmount)} hari itu.',
        ),
      (
        'Hari tanpa belanja',
        '${s.quietDays} hari',
        'dari ${s.days} hari di bulan ini.',
      ),
      if (s.place.isNotEmpty)
        ('Paling sering ke', s.place, '${s.placeCount} kali bulan ini.'),
      if (change != null)
        (
          'Dibanding bulan sebelumnya',
          '${change >= 0 ? 'Naik' : 'Turun'} ${fmtPercent(change.abs())}',
          change >= 0
              ? 'Belanjamu bertambah ${m(s.spent - s.prevSpent)}.'
              : 'Kamu hemat ${m(s.prevSpent - s.spent)}.',
        ),
      (
        s.left >= 0 ? 'Sisa bulan ini' : 'Lebih besar pasak',
        m(s.left.abs()),
        s.left >= 0
            ? 'Pemasukan yang tidak terpakai. Mantap.'
            : 'Belanja melebihi pemasukan bulan ini.',
      ),
    ];
    final i = at.clamp(0, slides.length - 1);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Cerita bulanan',
          subtitle: 'Bulan lalu dalam beberapa slide, bisa dibagikan',
        ),
        panelBody([
          if (s.isEmpty)
            const EmptyLine(
              icon: 'book',
              text: 'Belum ada catatan bulan lalu untuk diceritakan.',
            )
          else ...[
            RepaintBoundary(
              key: shot,
              child: AspectRatio(
                aspectRatio: .8,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: c.hero,
                    ),
                  ),
                  child: PageView(
                    controller: page,
                    onPageChanged: (v) {
                      HapticFeedback.selectionClick();
                      setState(() => at = v);
                    },
                    children: [
                      for (final (head, big, line) in slides)
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                head,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 8),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  big,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 34,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                line,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                ),
                              ),
                              const Spacer(),
                              const Text(
                                'Celengin',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var k = 0; k < slides.length; k++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: k == i ? 18 : 7,
                    height: 7,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: k == i ? c.brand : c.line,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: busy ? null : () => _share(month),
              icon: const Icon(PhB.arrowUpRight, size: 18),
              label: const Text('Bagikan slide ini'),
            ),
          ],
        ]),
      ],
    );
  }
}
