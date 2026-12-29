import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/calc.dart';
import '../../domain/compare.dart';
import '../../domain/month.dart';
import '../../domain/txn_filter.dart';
export '../../domain/txn_filter.dart' show txnMatches;
import '../sheets/compare_sheet.dart';
import '../sheets/managers.dart';
import '../sheets/txn_editor.dart';
import '../widgets/common.dart';
import '../widgets/txn_list.dart';
import 'history_screen.dart';
import 'recap_screen.dart';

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

/// Tampilan kartu waktu.
enum _TimeView {
  day('Per hari'),
  week('Per minggu'),
  calendar('Kalender');

  const _TimeView(this.label);
  final String label;
}

class _StatsScreenState extends State<StatsScreen> {
  PeriodType per = PeriodType.month;
  int off = 0;
  String q = '';
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  /// Jenis dan tampilan di kartu waktu.
  TxKind timeK = TxKind.expense;
  _TimeView view = _TimeView.day;
  bool line = false;
  final Set<String> expanded = {};

  /// Jenis yang semua kategorinya sedang ditampilkan.
  final Set<TxKind> allCats = {};

  /// Banyaknya kategori yang tampil sebelum dibuka semua.
  static const topCats = 5;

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

  Widget kindToggle(TxKind v, ValueChanged<TxKind> on) => Segmented<TxKind>(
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
    final colors = sliceColors(slices, dark: context.c.dark);
    // Satu baris yang tersisa tidak perlu disembunyikan.
    final fold = slices.length > topCats + 1;
    final shown = fold && !allCats.contains(kind)
        ? slices.take(topCats).toList()
        : slices;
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
      footer: !fold
          ? null
          : LinkButton(
              allCats.contains(kind)
                  ? 'Ringkas'
                  : 'Tampilkan ${slices.length - topCats} kategori lain',
              onPressed: () => setState(
                () => allCats.contains(kind)
                    ? allCats.remove(kind)
                    : allCats.add(kind),
              ),
            ),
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
              const SizedBox(width: 16),
              Expanded(
                child: Legend(slices: slices, max: slices.length > 5 ? 4 : 5),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final (i, s) in shown.indexed) ...[
            InkWell(
              borderRadius: context.look.small,
              onTap: () => openTxnSheet(
                context,
                '${s.label} · ${label(range)}',
                (r) => shownTxns(r)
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
                              // Tinggi baris sama, ada subkategori atau tidak.
                              const SizedBox(height: 34),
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
                                      child: FoldCaret(
                                        PhB.caretDown,
                                        open: expanded.contains(s.id),
                                        size: 14,
                                        color: context.c.mute,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (big) amountOf(s),
                          const SizedBox(height: 4),
                          ProgressBar(
                            value: total == 0 ? 0 : s.value / total,
                            color: colors[i],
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
            Reveal(
              open: expanded.contains(s.id),
              child: Column(
                children: [
                  for (final e in subsOf(raw, parents, s.id))
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => openTxnSheet(
                        context,
                        '${e.key == s.id ? '${s.label} (umum)' : r.category(e.key)?.name} · ${label(range)}',
                        (r) => shownTxns(r)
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
    for (final t in l.where((t) => t.kind == timeK && t.personal)) {
      sums.update(
        ymd(t.occurredAt),
        (x) => x + t.amount,
        ifAbsent: () => t.amount,
      );
    }
    final lead = (days.first.weekday - s.weekStart + 7) % 7;
    final today = ymd(DateTime.now());
    final col = chartColor(context, timeK);
    // Kalender harian: makin besar jumlahnya, makin pekat warnanya.
    final peak = sums.values.fold<int>(0, (a, b) => b > a ? b : a);
    double heat(DateTime d) {
      final v = sums[ymd(d)] ?? 0;
      if (v == 0 || peak == 0) return 0;
      return .18 + .82 * (v / peak);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var k = 0; k < 7; k++)
              Expanded(
                child: Text(
                  hariPendek[(s.weekStart - 1 + k) % 7],
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.c.mute,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _calGrid(context, days, lead, s, today, m, sums, col, heat),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              'Sedikit',
              style: TextStyle(fontSize: 12, color: context.c.mute),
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
                      : Color.lerp(context.c.surface, col, h),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            const SizedBox(width: 6),
            Text(
              'Banyak',
              style: TextStyle(fontSize: 12, color: context.c.mute),
            ),
          ],
        ),
      ],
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
      // Tanpa ini GridView mewarisi jarak bilah bawah dan menyisakan ruang
      // kosong besar di bawah kalender.
      padding: EdgeInsets.zero,
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 5,
      crossAxisSpacing: 5,
      childAspectRatio: .9,
      children: [
        for (var k = 0; k < lead; k++) const SizedBox.shrink(),
        for (final d in days)
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => openTxnSheet(
              context,
              fdate(d),
              (r) => shownBetween(r, d, d),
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
                // Teks memilih gelap atau terang dari warna kotaknya sendiri,
                // jadi tetap terbaca di semua tingkat kepekatan.
                final fg = h == 0
                    ? null
                    : Color.lerp(
                            context.c.surface,
                            col,
                            h,
                          )!.computeLuminance() >
                          .3
                    ? const Color(0xFF0B1220)
                    : Colors.white;
                return AnimatedContainer(
                  duration: Motion.of(context, Motion.base),
                  decoration: BoxDecoration(
                    color: h == 0
                        ? context.c.soft
                        : Color.lerp(context.c.surface, col, h),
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
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: fg ?? context.c.ink,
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
    for (final t in l.where((t) => t.kind == timeK && t.personal)) {
      final i = week(t.occurredAt);
      if (i >= 0 && i < n) v[i] += t.amount;
    }
    final now = DateTime.now();
    final cur = r.contains(now) ? week(now) : -1;
    final mx = v.fold<int>(1, (a, b) => b > a ? b : a);
    final col = chartColor(context, timeK);
    // Minggu yang baru berjalan sebagian tidak dihitung satu minggu penuh.
    final gone = cur < 0
        ? r.days.length
        : DateTime.utc(now.year, now.month, now.day).difference(start).inDays +
              1;
    final sofar = [
      for (final t in l)
        if (t.kind == timeK &&
            t.personal &&
            (cur < 0 || !dayOf(t.occurredAt).isAfter(dayOf(now))))
          t.amount,
    ].fold<int>(0, (a, b) => a + b);
    final avg = (sofar * 7 / (gone < 7 ? 7 : gone)).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 170,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: Motion.of(context, const Duration(milliseconds: 750)),
            curve: Motion.curve,
            builder: (_, t, _) => MorphSeries(
              values: v,
              builder: (context, now) => Row(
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
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: i == cur ? col : context.c.mute,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              height: (110 * now[i] / mx * t)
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
                                fontSize: 12,
                                fontWeight: i == cur
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: i == cur
                                    ? context.c.ink
                                    : context.c.mute,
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
        ),
        const SizedBox(height: 12),
        Text('Rata-rata ${m.tight(avg)} per minggu'),
      ],
    );
  }

  /// Satu kartu untuk pertanyaan "kapan": per hari, per minggu, atau kalender.
  Widget timeCard(List<Txn> list, DateRange range) {
    final m = moneyOf(context);
    final year = per == PeriodType.year;
    final views = [
      if (!year) _TimeView.day,
      if (per == PeriodType.month) _TimeView.week,
      if (!year) _TimeView.calendar,
    ];
    final now = views.contains(view) ? view : _TimeView.day;
    final out = timeK == TxKind.expense;
    return SectionCard(
      title: out ? 'Kapan uang keluar?' : 'Kapan uang masuk?',
      trailing: kindToggle(timeK, (v) => timeK = v),
      footer: now == _TimeView.day
          ? LinkButton(
              line ? 'Tampilkan batang' : 'Tampilkan garis',
              onPressed: () => setState(() => line = !line),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (views.length > 1) ...[
            Segmented<_TimeView>(
              segments: [
                for (final v in views)
                  ButtonSegment(value: v, label: Text(v.label)),
              ],
              selected: {now},
              onSelectionChanged: (v) => setState(() => view = v.first),
            ),
            const SizedBox(height: 16),
          ],
          SwapView(
            id: (now, now == _TimeView.day && line),
            child: switch (now) {
              _TimeView.calendar => calendar(list, range),
              _TimeView.week => weekly(list, range),
              _TimeView.day => trend(list, range, m),
            },
          ),
        ],
      ),
    );
  }

  /// Batang atau garis per hari (per bulan saat melihat setahun).
  Widget trend(List<Txn> list, DateRange range, Money m) {
    final cur = series(list, range, timeK);
    var top = 0;
    for (final (i, v) in cur.values.indexed) {
      if (v > cur.values[top]) top = i;
    }
    final color = chartColor(context, timeK);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (line)
          LineChart(
            values: cur.values,
            labels: cur.labels,
            color: color,
            format: m.short,
          )
        else
          Histogram(values: cur.values, labels: cur.labels, color: color),
        const SizedBox(height: 12),
        if (cur.values[top] > 0)
          Text(
            'Paling besar ${per == PeriodType.year ? bulanPanjang[top] : fshort(range.days[top])}, ${m.tight(cur.values[top])}',
          ),
      ],
    );
  }

  /// Tiga kategori yang paling membuat pengeluaran naik atau turun.
  Widget causeCard(List<CompareRow> top, int diff, DateRange range) {
    final r = context.repo;
    final m = moneyOf(context);
    final parents = r.parentMap;
    final big = isBigText(context);
    final peak = top.first.diff.abs();
    return SectionCard(
      title: diff > 0 ? 'Kenapa naik?' : 'Kenapa turun?',
      subtitle:
          '${diff > 0 ? 'Naik' : 'Turun'} ${m.tight(diff.abs())}, paling banyak dari sini',
      // Lembarnya membandingkan per bulan dan tanpa pencarian.
      footer: per == PeriodType.month && q.isEmpty && off <= 0
          ? LinkButton(
              'Bandingkan semua kategori',
              onPressed: () => openCompare(context, offset: off),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final x in top)
            Builder(
              builder: (context) {
                final cat = r.category(x.categoryId);
                final name = cat?.name ?? 'Tanpa kategori';
                final tone = cat?.color ?? 0xFF64748B;
                final amount = Text(
                  '${x.diff > 0 ? '+' : '−'}${m.tight(x.diff.abs())}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontFeatures: moneyFeatures,
                  ),
                );
                return InkWell(
                  borderRadius: context.look.small,
                  onTap: () => openTxnSheet(
                    context,
                    '$name · ${label(range)}',
                    (r) => shownTxns(r)
                        .where(
                          (t) =>
                              t.kind == TxKind.expense &&
                              range.contains(t.occurredAt) &&
                              inCategorySlice(t, x.categoryId, parents),
                        )
                        .toList(),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        IconTile(
                          icon: cat?.icon ?? 'dots',
                          color: tone,
                          size: 40,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (big) amount,
                              const SizedBox(height: 6),
                              ProgressBar(
                                value: x.diff.abs() / peak,
                                color: toneOf(tone, dark: context.c.dark),
                                height: 6,
                              ),
                            ],
                          ),
                        ),
                        if (!big) ...[const SizedBox(width: 12), amount],
                      ],
                    ),
                  ),
                );
              },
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
    final query = TxnQuery(r, q);
    bool match(Txn t) => query.matches(t);
    final list = shownBetween(r, range.start, range.end).where(match).toList();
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
    // Periode yang masih berjalan dibandingkan sampai hari yang sama di
    // periode lalu, bukan dengan periode lalu yang sudah penuh.
    final now = DateTime.now();
    final running = off == 0 && range.contains(now) && !now.isAfter(range.end);
    var prevEnd = prev.end;
    if (running) {
      final n = DateTime.utc(now.year, now.month, now.day)
          .difference(
            DateTime.utc(range.start.year, range.start.month, range.start.day),
          )
          .inDays;
      final same = DateTime(
        prev.start.year,
        prev.start.month,
        prev.start.day + n,
      );
      if (same.isBefore(prevEnd)) prevEnd = same;
    }
    // Pembanding memakai pencarian yang sama supaya persentasenya sebanding.
    final before = shownBetween(r, prev.start, prevEnd).where(match).toList();
    final pe = sumKind(before, TxKind.expense);
    // Catatan bertanggal nanti belum punya pembanding di periode lalu.
    final soFar = running
        ? ex.where((t) => !dayOf(t.occurredAt).isAfter(dayOf(now))).toList()
        : ex;
    final spentSoFar = sumKind(soFar, TxKind.expense);
    final causes = pe == 0
        ? const <CompareRow>[]
        : topChanges(
            rollUp(byCategory(soFar, TxKind.expense), r.parentMap),
            rollUp(byCategory(before, TxKind.expense), r.parentMap),
          );
    final cause = causes.isEmpty
        ? null
        : causeCard(causes, spentSoFar - pe, range);
    final change = pe == 0 ? null : ((spentSoFar - pe) / pe * 100).round();

    // Donat kosong tidak bercerita apa-apa: tampilkan yang ada isinya saja.
    final cats = [
      if (e > 0) catBlock('Pengeluaran', TxKind.expense, ex, range),
      if (i > 0) catBlock('Pemasukan', TxKind.income, inc, range),
      if (e <= 0 && i <= 0)
        AppCard(
          child: EmptyState(
            icon: 'chart',
            mood: q.isEmpty ? Mood.wave : Mood.think,
            title: q.isEmpty ? 'Belum ada catatan' : 'Tidak ketemu',
            subtitle: q.isEmpty
                ? 'Grafik kategori muncul begitu ada catatan di periode ini'
                : 'Tidak ada catatan yang cocok di periode ini',
          ),
        ),
    ];
    // Tanpa catatan, kalender dan grafiknya cuma kotak kosong.
    final when = list.isEmpty ? null : timeCard(list, range);
    final charts = [
      if (list.isNotEmpty) ...[
        SectionCard(
          title: 'Daftar transaksi',
          trailing: list.isEmpty
              ? null
              : LinkButton(
                  'Cari & saring',
                  onPressed: () => openHistory(
                    context,
                    filter: TxnFilter(query: q, range: range),
                  ),
                ),
          child: TxnList(list, limit: 200, page: 12),
        ),
      ],
    ];

    final pad = context.wide ? 28.0 : 16.0;
    final hero = HeroCard(
      motif: Motif.parang,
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
              change == 0
                  ? 'Sama dengan periode sebelumnya'
                  : '${change > 0 ? 'Naik' : 'Turun'} ${change.abs()}% dari ${running ? 'periode lalu s.d. hari yang sama' : 'periode sebelumnya'}',
            ),
      stats: [
        HeroStat(
          label: 'Pemasukan',
          value: m(i),
          icon: 'coins',
          color: 0xFF0CA678,
        ),
        HeroStat(
          label: 'Selisih',
          value: m(i - e),
          icon: 'scales',
          color: 0xFFF0693A,
        ),
      ],
    );

    final title = PageTitle(
      'Statistik',
      actions: [
        Segmented<PeriodType>(
          segments: const [
            ButtonSegment(value: PeriodType.week, label: Text('Minggu')),
            ButtonSegment(value: PeriodType.month, label: Text('Bulan')),
            ButtonSegment(value: PeriodType.year, label: Text('Tahun')),
          ],
          selected: {per == PeriodType.day ? PeriodType.week : per},
          onSelectionChanged: (v) => setState(() {
            per = v.first;
            off = 0;
          }),
        ),
      ],
    );
    final find = TextField(
      controller: search,
      decoration: InputDecoration(
        prefixIcon: const Icon(PhR.magnifyingGlass),
        hintText: 'Cari jumlah, kategori, atau catatan',
        suffixIcon: q.isEmpty
            ? null
            : IconButton(
                tooltip: 'Hapus pencarian',
                icon: const Icon(PhB.x, size: 16),
                onPressed: () {
                  search.clear();
                  setState(() => q = '');
                },
              ),
      ),
      onChanged: (v) => setState(() => q = v),
    );
    // Semua buku berarti semua buku pribadi, sama seperti Beranda.
    final apart = shownTxns(r).length == r.txns.length
        ? null
        : Text(
            'Buku usaha tidak ikut dihitung di sini. Pilih bukunya di Beranda '
            'untuk melihat angkanya.',
            style: TextStyle(color: context.c.mute, fontSize: 13),
          );
    // Musim kilas balik atau saat melihat setahun penuh.
    final recap = per == PeriodType.year && range.start.year <= now.year
        ? RecapBanner(year: range.start.year, closable: false)
        : null;
    final insets = EdgeInsets.fromLTRB(
      pad,
      context.wide ? 24 : 12,
      pad,
      context.wide ? 40 : 112,
    );
    List<Widget> stack(List<Widget> l) => [
      for (final (i, w) in l.indexed) ...[
        if (i > 0) const SizedBox(height: 16),
        w,
      ],
    ];
    if (!context.twoCol) {
      // Anak daftar terpisah: kartu di luar layar tidak ikut dibangun.
      return ListView(
        key: const PageStorageKey('stats'),
        padding: insets,
        children: [
          title,
          ...stack([
            FadeIn(child: hero),
            ?cause,
            find,
            ?apart,
            ?recap,
            ?when,
            ...cats,
            ...charts,
          ]),
        ],
      );
    }
    return ListView(
      key: const PageStorageKey('stats'),
      padding: insets,
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1144),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                title,
                ...stack([
                  FadeIn(child: hero),
                  find,
                  ?apart,
                  ?recap,
                  if (charts.isEmpty)
                    ...cats
                  else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 23,
                          child: Column(children: stack([?cause, ...cats])),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 20,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: stack([?when, ...charts]),
                          ),
                        ),
                      ],
                    ),
                ]),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
