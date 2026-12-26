import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/invest.dart';
import '../sheets/invest_sheets.dart';
import '../widgets/common.dart';

Future<void> openInvestments(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const InvestScreen()));

/// Semua aset investasi: nilai sekarang, untung/rugi, dan susunannya.
class InvestScreen extends StatelessWidget {
  const InvestScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final now = DateTime.now();
    final all = r.investments;
    final stats = {for (final i in all) i: investStat(i, now)};
    final held = all.where((i) => stats[i]!.held).toList()
      ..sort((a, b) => stats[b]!.value.compareTo(stats[a]!.value));
    final rest = all.where((i) => !stats[i]!.held).toList();
    final sum = portfolio(all, now);
    final mix = allocation(all, now);
    final hist = portfolioHistory(all, now);
    final from = hist.indexWhere((x) => x.$2 > 0);
    final shown = from < 0 ? <(DateTime, int)>[] : hist.sublist(from);

    final hero = HeroCard(
      motif: Motif.megamendung,
      label: 'Nilai sekarang',
      amount: sum.value,
      stats: [
        HeroStat(
          label: 'Modal',
          value: m(sum.cost),
          icon: 'coins',
          color: 0xFFF59F00,
        ),
        HeroStat(
          label:
              '${sum.gain < 0 ? 'Rugi' : 'Untung'} ${fmtPercent(sum.gainRatio.abs())}',
          value: m(sum.gain, sign: sum.gain > 0 ? '+' : ''),
          icon: 'invest',
          color: sum.gain < 0 ? 0xFFE5484D : 0xFF0CA678,
        ),
      ],
    );
    final slices = [for (final (k, v) in mix) Slice(k.label, v, k.color)];
    final side = [
      if (slices.length > 1)
        SectionCard(
          title: 'Susunan aset',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StackedBar(slices: slices),
              const SizedBox(height: 12),
              Legend(slices: slices, max: 8),
            ],
          ),
        ),
      if (shown.length > 1)
        SectionCard(
          title: 'Nilai tiap bulan',
          child: LineChart(
            values: [for (final x in shown) x.$2],
            labels: [for (final x in shown) bulan[x.$1.month - 1]],
            color: context.c.brand,
            height: 150,
            zeroBased: false,
            format: m.short,
          ),
        ),
      if (sum.realized != 0 || sum.income != 0)
        SectionCard(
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
        ),
    ];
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
          for (final i in held) _AssetRow(i, stats[i]!),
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
            for (final i in rest) _AssetRow(i, stats[i]!),
          ],
        ],
      ),
    );

    final pad = context.wide ? 28.0 : 16.0;
    List<Widget> spaced(List<Widget> xs) => [
      for (var k = 0; k < xs.length; k++) ...[
        if (k > 0) const SizedBox(height: 16),
        xs[k],
      ],
    ];
    return Scaffold(
      appBar: AppBar(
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
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(pad, 8, pad, 32),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1144),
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
                    : context.twoCol && side.isNotEmpty
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: spaced([hero, list]),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: spaced(side),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: spaced([hero, list, ...side]),
                      ),
              ),
            ),
          ],
        ),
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

class _AssetRow extends StatelessWidget {
  const _AssetRow(this.i, this.s);
  final Investment i;
  final InvestStat s;
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final k = investKindOf(i.kind);
    final big = isBigText(context);
    final q = s.held ? qtyLabel(k, s.qty) : '';
    final figures = Column(
      crossAxisAlignment: big
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            m(s.held ? s.value : s.realized + s.income),
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 15,
              fontFeatures: moneyFeatures,
            ),
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            s.held ? gainText(m, s.gain, s.gainRatio) : 'hasil akhir',
            style: TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 13,
              color: s.held ? gainColor(context, s.gain) : context.c.mute,
              fontFeatures: moneyFeatures,
            ),
          ),
        ),
      ],
    );
    return InkWell(
      borderRadius: context.look.small,
      onTap: () => openInvestment(context, i),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            IconTile(icon: k.icon, color: k.color, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    i.name,
                    maxLines: big ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    q.isEmpty ? k.label : q,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.c.mute, fontSize: 13),
                  ),
                  if (big) ...[const SizedBox(height: 4), figures],
                ],
              ),
            ),
            if (!big) ...[
              const SizedBox(width: 12),
              // Nama mendapat sisa ruang; angka panjang diperkecil.
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 168),
                child: figures,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Ringkasan investasi di tab Dompet.
class InvestCard extends StatelessWidget {
  const InvestCard({super.key});
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final all = context.repo.investments;
    final s = portfolio(all, DateTime.now());
    final empty = all.isEmpty;
    return AppCard(
      padding: const EdgeInsets.all(16),
      onTap: () => openInvestments(context),
      child: Row(
        children: [
          const IconTile(icon: 'invest', color: 0xFF0CA678, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Investasi',
                  style: empty
                      ? const TextStyle(fontWeight: FontWeight.w600)
                      : TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: context.c.mute,
                        ),
                ),
                const SizedBox(height: 2),
                if (empty)
                  Text(
                    'Catat emas, reksa dana, saham, atau deposito',
                    style: TextStyle(color: context.c.mute, fontSize: 13),
                  )
                else
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          m(s.value),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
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
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(PhB.caretRight, size: 16, color: context.c.faint),
        ],
      ),
    );
  }
}
