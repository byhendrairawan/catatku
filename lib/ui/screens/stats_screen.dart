import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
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

const _perLabel = {
  PeriodType.day: 'Harian',
  PeriodType.week: 'Mingguan',
  PeriodType.month: 'Bulanan',
  PeriodType.year: 'Tahunan',
};

class _StatsScreenState extends State<StatsScreen> {
  PeriodType per = PeriodType.month;
  int off = 0;
  String q = '';
  TxKind calK = TxKind.expense, curK = TxKind.expense, histK = TxKind.expense;
  final Set<String> expanded = {};

  String label(DateRange r) {
    if (per == PeriodType.month && context.repo.settings.monthStart == 1) {
      return '${bulan[r.start.month - 1]} ${r.start.year}';
    }
    if (per == PeriodType.year) return '${r.start.year}';
    if (per == PeriodType.day) return fdate(r.start);
    return '${r.start.day} ${bulan[r.start.month - 1]} – ${r.end.day} ${bulan[r.end.month - 1]}';
  }

  ({List<String> labels, List<int> values}) series(
    List<Txn> l,
    DateRange r,
    TxKind k,
  ) {
    if (per == PeriodType.year) {
      final v = List.filled(12, 0);
      for (final t in l.where((t) => t.kind == k && t.personal)) {
        v[t.occurredAt.month - 1] += t.amount;
      }
      return (labels: bulan, values: v);
    }
    final days = r.days;
    final m = <String, int>{};
    for (final t in l.where((t) => t.kind == k && t.personal)) {
      m.update(
        ymd(t.occurredAt),
        (x) => x + t.amount,
        ifAbsent: () => t.amount,
      );
    }
    return (
      labels: [for (final d in days) '${d.day}'],
      values: [for (final d in days) m[ymd(d)] ?? 0],
    );
  }

  Widget kindToggle(TxKind v, ValueChanged<TxKind> on) =>
      SegmentedButton<TxKind>(
        segments: const [
          ButtonSegment(
            value: TxKind.expense,
            icon: Icon(PhB.arrowDown),
            tooltip: 'Pengeluaran',
          ),
          ButtonSegment(
            value: TxKind.income,
            icon: Icon(PhB.arrowUp),
            tooltip: 'Pendapatan',
          ),
        ],
        selected: {v},
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        onSelectionChanged: (s) => setState(() => on(s.first)),
      );

  Widget catBlock(String title, TxKind kind, List<Txn> list, DateRange range) {
    final r = context.repo;
    final m = moneyOf(context);
    final raw = byCategory(list, kind);
    final parents = r.parentMap;
    final agg = rollUp(raw, parents);
    final total = agg.values.fold(0, (a, b) => a + b);
    final slices = [
      for (final e in agg.entries)
        Slice(
          r.category(e.key)?.name ?? 'Tanpa kategori',
          e.value,
          r.category(e.key)?.color ?? 0xFFE5E5E5,
          icon: r.category(e.key)?.icon ?? 'dots',
          id: e.key,
        ),
    ]..sort((a, b) => b.value.compareTo(a.value));
    return SectionCard(
      title: title,
      subtitle: '${slices.length} kategori',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Donut(
                slices: slices,
                size: 136,
                center: FittedBox(
                  child: Text(
                    m.short(total),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 18),
              Expanded(child: Legend(slices: slices)),
            ],
          ),
          const SizedBox(height: 12),
          for (final s in slices) ...[
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => openTxnSheet(
                context,
                '${s.label} · ${label(range)}',
                (r) => r.txns
                    .where(
                      (t) =>
                          t.parts.any(
                            (p) => p.$1 == s.id || parents[p.$1] == s.id,
                          ) &&
                          t.kind == kind &&
                          range.contains(t.occurredAt),
                    )
                    .toList(),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    IconTile(icon: s.icon, color: s.color, size: 40),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  s.label,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (subsOf(raw, parents, s.id).isNotEmpty)
                                InkResponse(
                                  radius: 18,
                                  onTap: () => setState(
                                    () => expanded.contains(s.id)
                                        ? expanded.remove(s.id)
                                        : expanded.add(s.id!),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    child: Icon(
                                      expanded.contains(s.id)
                                          ? PhB.caretUp
                                          : PhB.caretDown,
                                      size: 14,
                                      color: context.c.mute,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ProgressBar(
                            value: total == 0 ? 0 : s.value / total,
                            color: toneOf(s.color, dark: context.c.dark),
                            height: 6,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          m(s.value),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontFeatures: moneyFeatures,
                          ),
                        ),
                        Text(
                          '${(s.value / total * 100).toStringAsFixed(1)}%',
                          style: TextStyle(fontSize: 13, color: context.c.mute),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (expanded.contains(s.id))
              for (final e in subsOf(raw, parents, s.id))
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => openTxnSheet(
                    context,
                    '${e.key == s.id ? '${s.label} (umum)' : r.category(e.key)?.name} · ${label(range)}',
                    (r) => r.txns
                        .where(
                          (t) =>
                              t.parts.any((p) => p.$1 == e.key) &&
                              t.kind == kind &&
                              range.contains(t.occurredAt),
                        )
                        .toList(),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(54, 4, 0, 4),
                    child: Row(
                      children: [
                        Glyph(
                          r.category(e.key)?.icon ?? 'dots',
                          size: 16,
                          color: toneOf(s.color, dark: context.c.dark),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            e.key == s.id
                                ? 'Umum'
                                : (r.category(e.key)?.name ?? '-'),
                            style: TextStyle(
                              fontSize: 13,
                              color: context.c.mute,
                            ),
                          ),
                        ),
                        Text(
                          m(e.value),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            fontFeatures: moneyFeatures,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ],
      ),
    );
  }

  /// Rincian subkategori (termasuk "umum" = langsung di kategori utama) bila ada subkategori terpakai.
  List<MapEntry<String?, int>> subsOf(
    Map<String?, int> raw,
    Map<String, String> parents,
    String? root,
  ) {
    if (root == null) return const [];
    final l = raw.entries
        .where((e) => e.key == root || parents[e.key] == root)
        .toList();
    if (!l.any((e) => e.key != root)) return const [];
    return l..sort((a, b) => b.value.compareTo(a.value));
  }

  Widget calendar(List<Txn> l, DateRange r) {
    final s = context.repo.settings;
    final m = moneyOf(context);
    final days = r.days;
    final sums = <String, int>{};
    for (final t in l.where((t) => t.kind == calK)) {
      sums.update(
        ymd(t.occurredAt),
        (x) => x + t.amount,
        ifAbsent: () => t.amount,
      );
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
              decoration: BoxDecoration(
                color: context.c.soft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                hariPendek[(s.weekStart - 1 + k) % 7],
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: context.c.mute,
                ),
              ),
            ),
          for (var k = 0; k < lead; k++) const SizedBox.shrink(),
          for (final d in days)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => openTxnSheet(
                context,
                fdate(d),
                (r) =>
                    r.txns.where((t) => ymd(t.occurredAt) == ymd(d)).toList(),
                header: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        openTxnEditor(context, date: d);
                      },
                      icon: const Icon(PhB.plus),
                      label: const Text('Catat di tanggal ini'),
                    ),
                  ),
                ),
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: context.c.soft,
                  borderRadius: BorderRadius.circular(10),
                  border: ymd(d) == today
                      ? Border.all(color: context.c.brand, width: 1.6)
                      : null,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${d.day}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      sums[ymd(d)] == null ? '' : m.short(sums[ymd(d)]!),
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: col,
                      ),
                    ),
                  ],
                ),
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
    final range = periodRange(
      per,
      off,
      DateTime.now(),
      monthStart: s.monthStart,
      weekStart: s.weekStart,
    );
    var list = r.txns.where((t) => range.contains(t.occurredAt)).toList();
    if (q.isNotEmpty) {
      final qq = q.toLowerCase();
      list = list
          .where(
            (t) =>
                t.memo.toLowerCase().contains(qq) ||
                (r.category(t.categoryId)?.name.toLowerCase().contains(qq) ??
                    false) ||
                '${t.amount}'.contains(qq),
          )
          .toList();
    }
    final ex = list
        .where((t) => t.kind == TxKind.expense && t.personal)
        .toList();
    final inc = list
        .where((t) => t.kind == TxKind.income && t.personal)
        .toList();
    final e = sumKind(ex, TxKind.expense), i = sumKind(inc, TxKind.income);
    final prev = periodRange(
      per,
      off - 1,
      DateTime.now(),
      monthStart: s.monthStart,
      weekStart: s.weekStart,
    );
    final pe = sumKind(
      r.txns.where((t) => prev.contains(t.occurredAt)),
      TxKind.expense,
    );
    final change = pe == 0 ? null : ((e - pe) / pe * 100).round();
    final cur = series(list, range, curK), hist = series(list, range, histK);

    final left = Column(
      children: [
        catBlock('Pengeluaran', TxKind.expense, ex, range),
        const SizedBox(height: 16),
        catBlock('Pendapatan', TxKind.income, inc, range),
      ],
    );
    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (per == PeriodType.month || per == PeriodType.week) ...[
          calendar(list, range),
          const SizedBox(height: 14),
        ],
        SectionCard(
          title: 'Kurva',
          trailing: kindToggle(curK, (v) => curK = v),
          child: LineChart(
            values: cur.values,
            labels: cur.labels,
            color: kindColor(context, curK),
            format: m.short,
          ),
        ),
        const SizedBox(height: 14),
        SectionCard(
          title: 'Histogram',
          trailing: kindToggle(histK, (v) => histK = v),
          child: Histogram(
            values: hist.values,
            labels: hist.labels,
            color: kindColor(context, histK),
          ),
        ),
        const SizedBox(height: 14),
        SectionCard(
          title: 'Daftar transaksi',
          child: TxnList(list, limit: 200),
        ),
      ],
    );

    final pad = context.wide ? 28.0 : 16.0;
    final hero = HeroCard(
      top: Row(
        children: [
          IconButton(
            tooltip: 'Periode sebelumnya',
            onPressed: () => setState(() => off--),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: .12),
            ),
            icon: const Icon(PhB.caretLeft, color: Colors.white, size: 18),
          ),
          Expanded(
            child: Text(
              label(range),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Periode berikutnya',
            onPressed: () => setState(() => off++),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: .12),
            ),
            icon: const Icon(PhB.caretRight, color: Colors.white, size: 18),
          ),
        ],
      ),
      label: 'Pengeluaran ${_perLabel[per]!.toLowerCase()}',
      amount: e,
      caption: change == null
          ? null
          : Text(
              '${change > 0 ? '▲' : '▼'} ${change.abs()}% dibanding periode sebelumnya',
            ),
      stats: [
        HeroStat(label: 'Pendapatan', value: m(i), icon: PhB.arrowDownLeft),
        HeroStat(label: 'Selisih', value: m(i - e), icon: PhB.scales),
      ],
    );

    return ListView(
      padding: EdgeInsets.fromLTRB(
        pad,
        context.wide ? 24 : 12,
        pad,
        context.wide ? 40 : 130,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1144),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 14, top: 4),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Statistik',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      SegmentedButton<PeriodType>(
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                        ),
                        segments: const [
                          ButtonSegment(
                            value: PeriodType.week,
                            label: Text('Minggu'),
                          ),
                          ButtonSegment(
                            value: PeriodType.month,
                            label: Text('Bulan'),
                          ),
                          ButtonSegment(
                            value: PeriodType.year,
                            label: Text('Tahun'),
                          ),
                        ],
                        selected: {
                          per == PeriodType.day ? PeriodType.week : per,
                        },
                        showSelectedIcon: false,
                        onSelectionChanged: (v) => setState(() {
                          per = v.first;
                          off = 0;
                        }),
                      ),
                    ],
                  ),
                ),
                FadeIn(child: hero),
                const SizedBox(height: 14),
                TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(PhR.magnifyingGlass),
                    hintText: 'Cari jumlah, kategori, atau catatan',
                  ),
                  onChanged: (v) => setState(() => q = v),
                ),
                const SizedBox(height: 16),
                if (context.twoCol)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 23, child: left),
                      const SizedBox(width: 18),
                      Expanded(flex: 20, child: right),
                    ],
                  )
                else ...[
                  left,
                  const SizedBox(height: 16),
                  right,
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
