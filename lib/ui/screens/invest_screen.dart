import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/calc.dart' show daysBetween;
import '../../domain/invest.dart';
import '../../domain/invest_income.dart';
import '../../domain/invest_mix.dart';
import '../../domain/invest_return.dart';
import '../sheets/future_sheet.dart';
import '../sheets/invest_plan_sheets.dart';
import '../sheets/invest_parts.dart';
import '../sheets/invest_editor.dart';
import '../sheets/invest_trade_sheet.dart';
import '../sheets/invest_prices_sheet.dart';
import '../sheets/invest_detail.dart';
import '../sheets/account_editor.dart' show AccountEditor;
import '../widgets/common.dart';
import '../widgets/grid.dart';
import '../widgets/sum_row.dart';

Future<void> openInvestments(BuildContext context) =>
    pushScreen<void>(context, (_) => const InvestScreen());

enum _Sort {
  value('Nilai'),
  gain('Untung'),
  name('Nama');

  const _Sort(this.label);
  final String label;
}

/// Semua aset investasi: nilai sekarang, hasil per periode, hal yang perlu
/// dicek, isi tiap dompet, susunan, dan jadwalnya.
class InvestScreen extends StatefulWidget {
  const InvestScreen({super.key});
  @override
  State<InvestScreen> createState() => _InvestScreenState();
}

class _InvestScreenState extends State<InvestScreen> {
  Span span = Span.all;
  _Sort sort = _Sort.value;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final now = DateTime.now();
    final all = r.investments;
    final stats = {for (final i in all) i: investStat(i, now)};
    final held = all.where((i) => stats[i]!.held).toList()
      ..sort(
        (a, b) => switch (sort) {
          _Sort.value => stats[b]!.value.compareTo(stats[a]!.value),
          _Sort.gain => stats[b]!.gainRatio.compareTo(stats[a]!.gainRatio),
          _Sort.name => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        },
      );
    final rest = all.where((i) => !stats[i]!.held).toList();
    final sum = portfolio(all, now);
    final first = firstTrade(all);

    final hero = HeroCard(
      motif: Motif.megamendung,
      label: 'Nilai sekarang',
      amount: sum.value,
      stats: [
        HeroStat(label: 'Modal', value: m(sum.cost), icon: 'coins'),
        HeroStat(
          label:
              '${sum.gain < 0 ? 'Rugi' : 'Untung'} ${fmtPercent(sum.gainRatio.abs())}',
          value: m(sum.gain, sign: sum.gain > 0 ? '+' : ''),
          icon: 'invest',
        ),
      ],
    );
    final list = SectionCard(
      title: 'Aset',
      trailing: LinkButton(
        'Tambah',
        icon: PhB.plus,
        onPressed: () => openInvestmentEditor(context),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (held.length > 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Segmented<_Sort>(
                segments: [
                  for (final x in _Sort.values)
                    ButtonSegment(value: x, label: Text(x.label)),
                ],
                selected: {sort},
                onSelectionChanged: (v) => setState(() => sort = v.first),
              ),
            ),
          for (final i in held) AssetRow(i, stats[i]!),
          if (rest.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text(
                'Sudah tidak dimiliki',
                style: TextStyle(
                  color: context.c.mute,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
            for (final i in rest) AssetRow(i, stats[i]!),
          ],
        ],
      ),
    );
    final checks = _checks(context, all, now);
    final result = first == null
        ? null
        : _performance(context, all, sum, first, now, m);
    final places = _places(context, all, now, m);
    final mix = _mix(context, all, now);
    final events = _events(context, all, now, m);
    final total = sum.realized == 0 && sum.income == 0
        ? null
        : SectionCard(
            title: 'Hasil keseluruhan',
            subtitle: 'Termasuk aset yang sudah dijual',
            child: Column(
              children: [
                _line(context, 'Belum dijual', sum.gain, m),
                _line(context, 'Sudah dijual', sum.realized, m),
                _line(context, 'Dividen dan bunga', sum.income, m),
                const Divider(height: 16),
                _line(context, 'Jumlah', sum.total, m, bold: true),
              ],
            ),
          );
    final monthly = all.fold(0, (a, i) => a + i.planAmount);
    final tools = MenuCard(
      children: [
        MenuRow(
          icon: 'target',
          color: 0xFF7048E8,
          title: 'Susunan target',
          line: 'Atur bagian tiap jenis dan lihat yang perlu ditambah',
          onTap: () => openMix(context),
        ),
        MenuRow(
          icon: 'trend',
          color: 0xFF1C7ED6,
          title: 'Simulasi hasil nanti',
          line: 'Perkiraan nilai kalau rutin menambah',
          onTap: () => openFuture(context, have: sum.value, monthly: monthly),
        ),
        MenuRow(
          icon: 'list',
          color: 0xFFE8590C,
          title: 'Rekap per tahun',
          line: 'Untung terjual, dividen, biaya, dan berkas Excel',
          onTap: () => openInvestReport(context),
        ),
      ],
    );

    final pad = context.wide ? 28.0 : 16.0;
    List<Widget> spaced(List<Widget?> xs) {
      final shown = xs.nonNulls.toList();
      return [
        for (var k = 0; k < shown.length; k++) ...[
          if (k > 0) const SizedBox(height: 16),
          shown[k],
        ],
      ];
    }

    Widget column(List<Widget?> xs) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: spaced(xs),
    );
    return Scaffold(
      appBar: PageBar(
        AppBar(
          title: const Text('Investasi'),
          actions: [
            if (held.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: IconButton(
                  tooltip: 'Perbarui harga',
                  icon: const Icon(PhB.arrowsClockwise),
                  onPressed: () => openPrices(context),
                ),
              ),
          ],
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(pad, 8, pad, 32),
          children: [
            PageBody(
              // Belum ada apa-apa: kartunya tidak perlu selebar layar.
              max: all.isEmpty ? 640 : pageMax,
              child: all.isEmpty
                  ? AppCard(
                      child: EmptyState(
                        icon: 'invest',
                        title: 'Belum ada investasi',
                        subtitle: 'Catat emas, reksa dana, saham, atau deposito. Nilainya ikut dihitung di kekayaan bersih.',
                        action: FilledButton.icon(
                          onPressed: () => openInvestmentEditor(context),
                          icon: const Icon(PhB.plus, size: 18),
                          label: const Text('Tambah aset'),
                        ),
                      ),
                    )
                  : context.twoCol
                  ? CardGrid(
                      cols: context.cols,
                      drop: coverRing,
                      children: [
                        hero,
                        ?result,
                        ?checks,
                        list,
                        ?mix,
                        ?events,
                        ?places,
                        ?total,
                        tools,
                      ],
                    )
                  : column([
                      hero,
                      checks,
                      list,
                      result,
                      places,
                      mix,
                      events,
                      total,
                      tools,
                    ]),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------ perlu dicek

  Widget? _checks(BuildContext context, List<Investment> all, DateTime now) {
    final checks = investChecks(
      all,
      now,
      target: context.repo.settings.investMix,
    );
    if (checks.isEmpty) return null;
    void open(InvestCheck x) {
      final i = x.asset;
      switch (x.kind) {
        case CheckKind.stale:
          openPrices(context);
        case CheckKind.mix:
          openMix(context);
        case CheckKind.plan when i != null:
          openTrade(context, i, amount: i.planAmount);
        default:
          if (i != null) openInvestment(context, i);
      }
    }

    return SectionCard(
      title: 'Perlu dicek',
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        children: [
          for (final x in checks)
            InkWell(
              borderRadius: context.look.small,
              onTap: () => open(x),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Icon(
                      switch (x.kind) {
                        CheckKind.high => PhB.flag,
                        CheckKind.low => PhF.warningCircle,
                        CheckKind.due || CheckKind.plan => PhB.calendarCheck,
                        CheckKind.stale => PhB.arrowsClockwise,
                        CheckKind.heavy || CheckKind.mix => PhB.scales,
                      },
                      size: 20,
                      color: switch (x.kind) {
                        CheckKind.high => context.c.income,
                        CheckKind.low => context.c.expense,
                        _ => context.c.brand,
                      },
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            x.title,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            x.text,
                            style: TextStyle(
                              color: context.c.mute,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(PhB.caretRight, size: 16, color: context.c.faint),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ hasil

  Widget _performance(
    BuildContext context,
    List<Investment> all,
    InvestStat sum,
    DateTime first,
    DateTime now,
    Money m,
  ) {
    final g = periodGain(all, spanStart(span, now, first), now);
    final flows = investFlows(all, until: now);
    final yearly = yearlyReturn(flows, sum.value, now);
    final series = valueSeries(all, g.from, now);
    final bench = context.repo.settings.investBench;
    final rival = bench <= 0 ? null : benchmarkValue(flows, bench, now);
    final short = daysBetween(g.from, dayOf(now)) <= 92;
    final style = TextStyle(color: context.c.mute, fontSize: 13);
    return SectionCard(
      title: 'Hasil investasi',
      subtitle: 'Untung rugi, dividen, dan bunga sudah termasuk',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Segmented<Span>(
            segments: [
              for (final x in Span.values)
                ButtonSegment(value: x, label: Text(x.label)),
            ],
            selected: {span},
            onSelectionChanged: (v) => setState(() => span = v.first),
          ),
          const SizedBox(height: 16),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              m(g.gain, sign: g.gain > 0 ? '+' : ''),
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: gainColor(context, g.gain),
                fontFeatures: moneyFeatures,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            [
              if (g.ratio != null)
                '${g.gain < 0 ? 'Turun' : 'Naik'} ${fmtPercent(g.ratio!.abs())}',
              if (g.added != 0)
                g.added > 0
                    ? 'uang ditambah ${m.tight(g.added)}'
                    : 'uang diambil ${m.tight(-g.added)}',
            ].join(', '),
            style: style,
          ),
          if (series.length > 1) ...[
            const SizedBox(height: 12),
            LineChart(
              values: [for (final x in series) x.$2],
              labels: [
                for (final x in series)
                  short
                      ? fshort(x.$1)
                      : "${bulan[x.$1.month - 1]} '${two(x.$1.year % 100)}",
              ],
              color: context.c.brand,
              height: 150,
              zeroBased: false,
              format: m.short,
            ),
          ],
          const SizedBox(height: 8),
          SumRow(
            'Hasil per tahun sejak awal',
            yearly == null
                ? 'Setelah $yearlyAfterDays hari'
                : '${yearly > 0 ? '+' : ''}${fmtPercent(yearly)}',
          ),
          if (rival != null) ...[
            SumRow('Andai berbunga ${fmtUnits(bench, digits: 2)}%', m(rival)),
            SumRow(
              sum.value >= rival ? 'Kamu unggul' : 'Kamu tertinggal',
              m((sum.value - rival).abs()),
            ),
          ],
          LinkRow(
            child: LinkButton(
              rival == null ? 'Bandingkan dengan deposito' : 'Ubah pembanding',
              icon: PhB.scales,
              onPressed: () => openBench(context),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ dompet

  Widget? _places(
    BuildContext context,
    List<Investment> all,
    DateTime now,
    Money m,
  ) {
    final r = context.repo;
    final byId = {for (final a in r.accounts) a.id: a};
    final places = investPlaces(all, now, byId.containsKey);
    final used = {for (final p in places) p.accountId};
    final empty = [
      for (final a in r.accounts)
        if (a.kind == 'investment' && !used.contains(a.id)) a,
    ];
    Widget row(Account? a, InvestPlace? p) {
      final cash = a != null && a.kind == 'investment' ? r.balanceOf(a) : null;
      final value = p?.value ?? 0;
      return InkWell(
        borderRadius: context.look.small,
        onTap: a == null ? null : () => openPlace(context, a.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              if (a == null)
                const IconTile(icon: 'wallet', color: 0xFF64748B, size: 40)
              else
                AccountBadge(a, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a?.name ?? 'Belum dipilih',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (a == null)
                          'Ubah asetnya untuk memilih dompet'
                        else
                          '${p?.assets.length ?? 0} aset',
                        if (cash != null) 'kas ${m.tight(cash)}',
                      ].join(', '),
                      style: TextStyle(
                        color: context.c.mute,
                        fontSize: 13,
                        fontFeatures: moneyFeatures,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 130),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    m(value + (cash ?? 0)),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontFeatures: moneyFeatures,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SectionCard(
      title: 'Dompet investasi',
      subtitle: 'Kas dan aset di tiap aplikasi atau bank',
      trailing: LinkButton(
        'Tambah',
        icon: PhB.plus,
        onPressed: () => showPanel<void>(
          context,
          (_) => const AccountEditor(kind: 'investment'),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final p in places) row(byId[p.accountId], p),
          for (final a in empty) row(a, null),
          if (places.isEmpty && empty.isEmpty)
            const EmptyLine(
              icon: 'wallet',
              text: 'Tambah akun sekuritas atau aplikasi tempatmu berinvestasi',
            ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ susunan

  Widget? _mix(BuildContext context, List<Investment> all, DateTime now) {
    final slices = [
      for (final (k, v) in allocation(all, now)) Slice(k.label, v, k.color),
    ];
    if (slices.length < 2) return null;
    return SectionCard(
      title: 'Susunan aset',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StackedBar(slices: slices),
          const SizedBox(height: 12),
          Legend(slices: slices, max: 8),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ jadwal

  Widget? _events(
    BuildContext context,
    List<Investment> all,
    DateTime now,
    Money m,
  ) {
    final year = investEvents(
      all,
      now,
      DateTime(now.year + 1, now.month, now.day),
    );
    final past = incomeLastYear(all, now);
    if (year.isEmpty && past == 0) return null;
    final ahead = year
        .where((e) => e.kind == InvestEventKind.coupon)
        .fold(0, (a, e) => a + e.amount);
    return SectionCard(
      title: 'Jadwal dan penghasilan',
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (past > 0) SumRow('Diterima 12 bulan terakhir', m(past)),
          if (past > 0) SumRow('Rata-rata per bulan', m((past / 12).round())),
          if (ahead > 0) SumRow('Perkiraan bunga 12 bulan ke depan', m(ahead)),
          for (final e in year.take(5)) EventRow(e),
          if (year.length > 5)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Dan ${year.length - 5} jadwal lagi dalam setahun',
                style: TextStyle(color: context.c.mute, fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }

  Widget _line(
    BuildContext context,
    String label,
    int v,
    Money m, {
    bool bold = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: bold ? context.c.ink : context.c.mute,
              fontWeight: bold ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              m(v, sign: v > 0 ? '+' : ''),
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: gainColor(context, v),
                fontFeatures: moneyFeatures,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Ringkasan investasi di tab Dompet.
class InvestRow extends StatelessWidget {
  const InvestRow({super.key});
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final all = context.repo.investments;
    final s = portfolio(all, DateTime.now());
    final empty = all.isEmpty;
    return MenuRow(
      icon: 'invest',
      color: 0xFF0CA678,
      title: 'Investasi',
      line: 'Catat emas, reksa dana, saham, atau deposito',
      detail: empty
          ? null
          : Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    m(s.value),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      fontFeatures: moneyFeatures,
                    ),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    gainText(m, s.gain, s.gainRatio),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: gainColor(context, s.gain),
                      fontFeatures: moneyFeatures,
                    ),
                  ),
                ),
              ],
            ),
      onTap: () => openInvestments(context),
    );
  }
}
