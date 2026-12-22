import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/calc.dart';
import '../sheets/managers.dart';
import '../sheets/txn_editor.dart';
import '../widgets/common.dart';
import '../widgets/txn_list.dart';

/// Pencarian catatan: catatan/memo, nama kategori (termasuk induk dan bagian
/// split), nama akun, dan jumlah (boleh diketik dengan titik ribuan).
bool txnMatches(Repository r, Txn t, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  if (t.memo.toLowerCase().contains(q)) return true;
  if (t.kind == TxKind.transfer) {
    if ('transfer'.contains(q)) return true;
  } else {
    for (final (c, _) in t.parts) {
      if (r.catLabel(c).toLowerCase().contains(q)) return true;
    }
  }
  for (final a in [t.accountId, t.toAccountId]) {
    if (r.account(a)?.name.toLowerCase().contains(q) ?? false) return true;
  }
  final digits = q.replaceAll(RegExp(r'[.,\s]|^rp'), '');
  return RegExp(r'^\d+$').hasMatch(digits) && '${t.amount}'.contains(digits);
}

/// Catatan yang membentuk satu irisan kategori di statistik: catatan pribadi
/// yang (sebagian) berada di kategori [id] atau subkategorinya. "Tanpa
/// kategori" (id null) hanya cocok dengan bagian tanpa kategori, bukan semua
/// kategori utama.
bool inCategorySlice(Txn t, String? id, Map<String, String> parents) =>
    t.personal &&
    t.parts.any(
      (p) => p.$1 == id || (p.$1 != null && id != null && parents[p.$1] == id),
    );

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
  TxKind calK = TxKind.expense,
      curK = TxKind.expense,
      histK = TxKind.expense,
      weekK = TxKind.expense;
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
            tooltip: 'Pemasukan',
          ),
        ],
        selected: {v},
        showSelectedIcon: false,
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
    // Huruf besar: nominal turun ke bawah nama supaya batang tetap lebar.
    final big = isBigText(context);
    Widget amountOf(Slice s) => Column(
      crossAxisAlignment: big
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        Text(
          m(s.value),
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontFeatures: moneyFeatures,
          ),
        ),
        Text(
          fmtPercent(s.value / total),
          style: TextStyle(fontSize: 13, color: context.c.mute),
        ),
      ],
    );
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
                          t.kind == kind &&
                          range.contains(t.occurredAt) &&
                          inCategorySlice(t, s.id, parents),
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
                                Semantics(
                                  button: true,
                                  label: expanded.contains(s.id)
                                      ? 'Sembunyikan subkategori ${s.label}'
                                      : 'Tampilkan subkategori ${s.label}',
                                  excludeSemantics: true,
                                  child: InkResponse(
                                    radius: 22,
                                    onTap: () => setState(
                                      () => expanded.contains(s.id)
                                          ? expanded.remove(s.id)
                                          : expanded.add(s.id!),
                                    ),
                                    child: Padding(
                                      // Area sentuh diperluas dari 26 x 14
                                      // menjadi 44 x 34 tanpa memperbesar ikon.
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 15,
                                        vertical: 10,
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
                                ),
                            ],
                          ),
                          if (big) amountOf(s),
                          const SizedBox(height: 6),
                          ProgressBar(
                            value: total == 0 ? 0 : s.value / total,
                            color: toneOf(s.color, dark: context.c.dark),
                            height: 6,
                          ),
                        ],
                      ),
                    ),
                    if (!big) ...[const SizedBox(width: 12), amountOf(s)],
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
                              t.personal &&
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
    // Sama seperti grafik lain: reimburse kantor/modal tidak dihitung.
    for (final t in l.where((t) => t.kind == calK && t.personal)) {
      sums.update(
        ymd(t.occurredAt),
        (x) => x + t.amount,
        ifAbsent: () => t.amount,
      );
    }
    final lead = (days.first.weekday - s.weekStart + 7) % 7;
    final today = ymd(DateTime.now());
    final col = kindColor(context, calK);
    // Kalender panas: makin besar jumlahnya, makin pekat warnanya.
    final peak = sums.values.fold<int>(0, (a, b) => b > a ? b : a);
    double heat(DateTime d) {
      final v = sums[ymd(d)] ?? 0;
      if (v == 0 || peak == 0) return 0;
      return .18 + .82 * (v / peak);
    }

    return SectionCard(
      title: 'Kalender panas',
      subtitle: 'Warna makin pekat, makin besar jumlahnya',
      trailing: kindToggle(calK, (v) => calK = v),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _calGrid(context, days, lead, s, today, m, sums, col, heat),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                'Sedikit',
                style: TextStyle(fontSize: 11.5, color: context.c.mute),
              ),
              const SizedBox(width: 6),
              for (final h in [0.0, .3, .55, .8, 1.0])
                Container(
                  width: 14,
                  height: 14,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: h == 0
                        ? context.c.soft
                        : Color.lerp(context.c.soft, col, h),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              const SizedBox(width: 6),
              Text(
                'Banyak',
                style: TextStyle(fontSize: 11.5, color: context.c.mute),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _calGrid(
    BuildContext context,
    List<DateTime> days,
    int lead,
    Settings s,
    String today,
    Money m,
    Map<String, int> sums,
    Color col,
    double Function(DateTime) heat,
  ) {
    return GridView.count(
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
              (r) => r.txns.where((t) => ymd(t.occurredAt) == ymd(d)).toList(),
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
            child: Builder(
              builder: (context) {
                final h = heat(d);
                final strong = h > .55;
                final fg = strong
                    ? (context.c.dark ? const Color(0xFF0B1220) : Colors.white)
                    : null;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  decoration: BoxDecoration(
                    color: h == 0
                        ? context.c.soft
                        : Color.lerp(context.c.soft, col, h),
                    borderRadius: BorderRadius.circular(10),
                    border: ymd(d) == today
                        ? Border.all(color: context.c.ink, width: 1.6)
                        : null,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '${d.day}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: fg,
                          ),
                        ),
                        Text(
                          sums[ymd(d)] == null ? '' : m.short(sums[ymd(d)]!),
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: fg ?? col,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  /// Batang per minggu dalam satu bulan, minggu berjalan disorot.
  Widget weekly(List<Txn> l, DateRange r) {
    final m = moneyOf(context);
    final n = (r.days.length / 7).ceil();
    final v = List.filled(n, 0);
    // Hitung selisih hari kalender dalam UTC supaya tidak meleset saat DST.
    final start = DateTime.utc(r.start.year, r.start.month, r.start.day);
    int week(DateTime d) =>
        DateTime.utc(d.year, d.month, d.day).difference(start).inDays ~/ 7;
    for (final t in l.where((t) => t.kind == weekK && t.personal)) {
      final i = week(t.occurredAt);
      if (i >= 0 && i < n) v[i] += t.amount;
    }
    final now = DateTime.now();
    final cur = r.contains(now) ? week(now) : -1;
    final mx = v.fold<int>(1, (a, b) => b > a ? b : a);
    final col = kindColor(context, weekK);
    final avg = v.fold<int>(0, (a, b) => a + b) ~/ (cur >= 0 ? cur + 1 : n);
    return SectionCard(
      title: 'Per minggu',
      subtitle: 'Rata-rata ${m(avg)} per minggu',
      trailing: kindToggle(weekK, (x) => weekK = x),
      child: SizedBox(
        height: 170,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 750),
          curve: Curves.easeOutBack,
          builder: (_, t, _) => Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < n; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          v[i] == 0 ? '' : m.short(v[i]),
                          maxLines: 1,
                          // Grafik bertinggi tetap: angka tidak ikut membesar
                          // lebih dari 120% supaya batang tetap terlihat.
                          textScaler: MediaQuery.textScalerOf(context)
                              .clamp(maxScaleFactor: 1.2),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: i == cur ? col : context.c.mute,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          height: (110 * v[i] / mx * t)
                              .clamp(6, 120)
                              .toDouble(),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            gradient: v[i] == 0
                                ? null
                                : LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: i == cur || cur < 0
                                        ? [col, col.withValues(alpha: .7)]
                                        : [
                                            col.withValues(alpha: .45),
                                            col.withValues(alpha: .3),
                                          ],
                                  ),
                            color: v[i] == 0 ? context.c.soft : null,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Mg ${i + 1}',
                          maxLines: 1,
                          textScaler: MediaQuery.textScalerOf(context)
                              .clamp(maxScaleFactor: 1.2),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: i == cur
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: i == cur ? context.c.ink : context.c.mute,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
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
    bool match(Txn t) => q.isEmpty || txnMatches(r, t, q);
    final list = r.txnsBetween(range.start, range.end).where(match).toList();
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
    // Pembanding memakai pencarian yang sama supaya persentasenya sebanding.
    final pe = sumKind(
      r.txnsBetween(prev.start, prev.end).where(match),
      TxKind.expense,
    );
    final change = pe == 0 ? null : ((e - pe) / pe * 100).round();
    final cur = series(list, range, curK), hist = series(list, range, histK);

    final left = Column(
      children: [
        catBlock('Pengeluaran', TxKind.expense, ex, range),
        const SizedBox(height: 16),
        catBlock('Pemasukan', TxKind.income, inc, range),
      ],
    );
    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (per == PeriodType.month || per == PeriodType.week) ...[
          calendar(list, range),
          const SizedBox(height: 14),
        ],
        if (per == PeriodType.month) ...[
          weekly(list, range),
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
        HeroStat(label: 'Pemasukan', value: m(i), icon: PhB.arrowDownLeft),
        HeroStat(label: 'Selisih', value: m(i - e), icon: PhB.scales),
      ],
    );

    return ListView(
      padding: EdgeInsets.fromLTRB(
        pad,
        context.wide ? 24 : 12,
        pad,
        context.wide ? 40 : 150,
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
