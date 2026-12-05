import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/calc.dart';
import '../sheets/managers.dart';
import '../sheets/txn_editor.dart';
import '../widgets/common.dart';
import '../widgets/txn_list.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

const _perLabel = {PeriodType.day: 'Harian', PeriodType.week: 'Mingguan', PeriodType.month: 'Bulanan', PeriodType.year: 'Tahunan'};

class _StatsScreenState extends State<StatsScreen> {
  PeriodType per = PeriodType.month;
  int off = 0;
  String q = '';
  TxKind calK = TxKind.expense, curK = TxKind.expense, histK = TxKind.expense;

  String label(DateRange r) {
    if (per == PeriodType.month && context.repo.settings.monthStart == 1) return '${bulan[r.start.month - 1]} ${r.start.year}';
    if (per == PeriodType.year) return '${r.start.year}';
    if (per == PeriodType.day) return fdate(r.start);
    return '${r.start.day} ${bulan[r.start.month - 1]} – ${r.end.day} ${bulan[r.end.month - 1]}';
  }

  ({List<String> labels, List<int> values}) series(List<Txn> l, DateRange r, TxKind k) {
    if (per == PeriodType.year) {
      final v = List.filled(12, 0);
      for (final t in l.where((t) => t.kind == k)) {
        v[t.occurredAt.month - 1] += t.amount;
      }
      return (labels: bulan, values: v);
    }
    final days = r.days;
    final m = <String, int>{};
    for (final t in l.where((t) => t.kind == k)) {
      m.update(ymd(t.occurredAt), (x) => x + t.amount, ifAbsent: () => t.amount);
    }
    return (labels: [for (final d in days) '${d.day}'], values: [for (final d in days) m[ymd(d)] ?? 0]);
  }

  Widget kindToggle(TxKind v, ValueChanged<TxKind> on) => SegmentedButton<TxKind>(
        segments: const [
          ButtonSegment(value: TxKind.expense, icon: Icon(Icons.south_rounded), tooltip: 'Pengeluaran'),
          ButtonSegment(value: TxKind.income, icon: Icon(Icons.north_rounded), tooltip: 'Pendapatan'),
        ],
        selected: {v},
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        onSelectionChanged: (s) => setState(() => on(s.first)),
      );

  Widget catBlock(String title, TxKind kind, List<Txn> list, DateRange range) {
    final r = context.repo;
    final m = moneyOf(context);
    final agg = <String?, int>{};
    for (final t in list) {
      agg.update(t.categoryId, (x) => x + t.amount, ifAbsent: () => t.amount);
    }
    final total = agg.values.fold(0, (a, b) => a + b);
    final slices = [
      for (final e in agg.entries) Slice(r.category(e.key)?.name ?? 'Tanpa kategori', e.value, r.category(e.key)?.color ?? 0xFFE5E5E5, icon: r.category(e.key)?.icon ?? 'dots', id: e.key),
    ]..sort((a, b) => b.value.compareTo(a.value));
    return SectionCard(
      title: title,
      trailing: Text(m(total), style: TextStyle(fontWeight: FontWeight.w900, color: kindColor(context, kind))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Donut(slices: slices, size: 140), const SizedBox(width: 16), Expanded(child: Legend(slices: slices))]),
        const SizedBox(height: 8),
        for (final s in slices)
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => openTxnSheet(context, '${s.label} · ${label(range)}', (r) => r.txns.where((t) => t.categoryId == s.id && t.kind == kind && range.contains(t.occurredAt)).toList()),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                IconTile(icon: s.icon, color: s.color),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.label, style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    ProgressBar(value: total == 0 ? 0 : s.value / total, color: kindColor(context, kind)),
                  ]),
                ),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(m(s.value), style: const TextStyle(fontWeight: FontWeight.w900)),
                  Text('${(s.value / total * 100).toStringAsFixed(1)}%', style: TextStyle(fontSize: 13, color: context.c.mute)),
                ]),
              ]),
            ),
          ),
      ]),
    );
  }

  Widget calendar(List<Txn> l, DateRange r) {
    final s = context.repo.settings;
    final m = moneyOf(context);
    final days = r.days;
    final sums = <String, int>{};
    for (final t in l.where((t) => t.kind == calK)) {
      sums.update(ymd(t.occurredAt), (x) => x + t.amount, ifAbsent: () => t.amount);
    }
    final lead = (days.first.weekday - s.weekStart + 7) % 7;
    final today = ymd(DateTime.now());
    final col = kindColor(context, calK);
    return SectionCard(
      title: 'Kalender',
      trailing: kindToggle(calK, (v) => calK = v),
      child: GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 5,
        crossAxisSpacing: 5,
        childAspectRatio: .9,
        children: [
          for (var k = 0; k < 7; k++)
            Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(color: context.c.soft, borderRadius: BorderRadius.circular(8)),
              child: Text(hariPendek[(s.weekStart - 1 + k) % 7], style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: context.c.mute)),
            ),
          for (var k = 0; k < lead; k++) const SizedBox.shrink(),
          for (final d in days)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => openTxnSheet(context, fdate(d), (r) => r.txns.where((t) => ymd(t.occurredAt) == ymd(d)).toList(),
                  header: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          openTxnEditor(context, date: d);
                        },
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Catat di tanggal ini'),
                      ),
                    ),
                  )),
              child: Container(
                decoration: BoxDecoration(
                    color: context.c.soft, borderRadius: BorderRadius.circular(10), border: ymd(d) == today ? Border.all(color: Palette.honey, width: 2) : null),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('${d.day}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                  Text(sums[ymd(d)] == null ? '' : m.short(sums[ymd(d)]!), maxLines: 1, overflow: TextOverflow.clip, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: col)),
                ]),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final s = r.settings;
    final range = periodRange(per, off, DateTime.now(), monthStart: s.monthStart, weekStart: s.weekStart);
    var list = r.txns.where((t) => range.contains(t.occurredAt)).toList();
    if (q.isNotEmpty) {
      final qq = q.toLowerCase();
      list = list.where((t) => t.memo.toLowerCase().contains(qq) || (r.category(t.categoryId)?.name.toLowerCase().contains(qq) ?? false) || '${t.amount}'.contains(qq)).toList();
    }
    final ex = list.where((t) => t.kind == TxKind.expense).toList();
    final inc = list.where((t) => t.kind == TxKind.income).toList();
    final e = sumKind(ex, TxKind.expense), i = sumKind(inc, TxKind.income);
    final prev = periodRange(per, off - 1, DateTime.now(), monthStart: s.monthStart, weekStart: s.weekStart);
    final pe = sumKind(r.txns.where((t) => prev.contains(t.occurredAt)), TxKind.expense);
    final change = pe == 0 ? null : ((e - pe) / pe * 100).round();
    final cur = series(list, range, curK), hist = series(list, range, histK);

    final left = Column(children: [catBlock('Pengeluaran', TxKind.expense, ex, range), const SizedBox(height: 14), catBlock('Pendapatan', TxKind.income, inc, range)]);
    final right = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (per == PeriodType.month || per == PeriodType.week) ...[calendar(list, range), const SizedBox(height: 14)],
      SectionCard(title: 'Kurva', trailing: kindToggle(curK, (v) => curK = v), child: LineChart(values: cur.values, labels: cur.labels, color: kindColor(context, curK), format: m.short)),
      const SizedBox(height: 14),
      SectionCard(title: 'Histogram', trailing: kindToggle(histK, (v) => histK = v), child: Histogram(values: hist.values, labels: hist.labels, color: kindColor(context, histK))),
      const SizedBox(height: 14),
      SectionCard(title: 'Daftar transaksi', child: TxnList(list, limit: 200)),
    ]);

    return ListView(padding: EdgeInsets.zero, children: [
      SummaryBand(
        left: BookChip(onManage: () => openBooks(context)),
        right: MenuAnchor(
          builder: (ctx, ctl, _) => Chip2(icon: 'cal', color: 0xFFBFE1F6, label: '${_perLabel[per]}\n${label(range)}', onTap: () => ctl.isOpen ? ctl.close() : ctl.open()),
          menuChildren: [
            for (final p in PeriodType.values)
              MenuItemButton(
                trailingIcon: p == per ? const Icon(Icons.check_rounded) : null,
                onPressed: () => setState(() {
                  per = p;
                  off = 0;
                }),
                child: Text(_perLabel[p]!),
              ),
          ],
        ),
        label1: 'Pengeluaran',
        value1: m(e),
        label2: 'Pendapatan',
        value2: m(i),
        sub: change == null ? null : '${change > 0 ? '▲' : '▼'} ${change.abs()}% dari periode lalu',
      ),
      Container(
        decoration: BoxDecoration(color: context.c.bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
        transform: Matrix4.translationValues(0, -24, 0),
        padding: EdgeInsets.fromLTRB(context.wide ? 32 : 16, 20, context.wide ? 32 : 16, 130),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                IconButton.filledTonal(tooltip: 'Periode sebelumnya', onPressed: () => setState(() => off--), icon: const Icon(Icons.chevron_left_rounded)),
                SegmentedButton<PeriodType>(
                  segments: const [
                    ButtonSegment(value: PeriodType.week, label: Text('Minggu')),
                    ButtonSegment(value: PeriodType.month, label: Text('Bulan')),
                    ButtonSegment(value: PeriodType.year, label: Text('Tahun')),
                  ],
                  selected: {per == PeriodType.day ? PeriodType.week : per},
                  showSelectedIcon: false,
                  onSelectionChanged: (v) => setState(() {
                    per = v.first;
                    off = 0;
                  }),
                ),
                IconButton.filledTonal(tooltip: 'Periode berikutnya', onPressed: () => setState(() => off++), icon: const Icon(Icons.chevron_right_rounded)),
                Text(label(range), style: const TextStyle(fontWeight: FontWeight.w900)),
              ]),
              const SizedBox(height: 12),
              TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Cari jumlah, kategori, atau catatan'),
                onChanged: (v) => setState(() => q = v),
              ),
              const SizedBox(height: 14),
              if (context.twoCol)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 23, child: left), const SizedBox(width: 16), Expanded(flex: 20, child: right)])
              else ...[left, const SizedBox(height: 14), right],
            ]),
          ),
        ),
      ),
    ]);
  }
}
