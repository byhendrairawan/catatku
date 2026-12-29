import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/invest_ops.dart';
import '../../data/models.dart';
import '../../domain/invest.dart';
import '../../domain/invest_income.dart';
import '../../domain/invest_return.dart';
import '../widgets/common.dart';
import 'form_parts.dart';
import 'invest_editor.dart';
import 'invest_parts.dart';
import 'invest_plan_sheets.dart';
import 'invest_prices_sheet.dart';
import 'invest_trade_sheet.dart';

Future<void> openInvestment(BuildContext c, Investment i) =>
    showPanel(c, (_) => InvestmentDetail(id: i.id));

class InvestmentDetail extends StatelessWidget {
  const InvestmentDetail({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final i = r.investment(id);
    if (i == null || i.deleted) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Aset ini sudah dihapus.'),
      );
    }
    final m = moneyOf(context);
    final now = DateTime.now();
    final k = investKindOf(i.kind);
    final s = investStat(i, now);
    final quote = quoteAt(i, now);
    final p = quote?.price;
    final yearly = yearlyReturn(investFlows([i], until: now), s.value, now);
    final place = liveAccount(r, i.accountId);
    final parts = splitGain(i, now);
    final due = dueOf(i, now);
    final next = s.held
        ? coupons(
            i,
            now,
            DateTime(now.year + 40),
          ).where((c) => !couponRecorded(i, c.on)).firstOrNull
        : null;
    final accrued = s.held ? accruedInterest(i, now) : 0;
    final sellFee = place?.sellFee ?? 0;
    final plan = nextPlan(i, now);
    final hist = portfolioHistory([i], now);
    // Grafik mulai dari bulan pertama punya aset ini.
    final from = hist.indexWhere((x) => x.$2 > 0);
    final shown = from < 0 ? <(DateTime, int)>[] : hist.sublist(from);
    final rows = <(String, String, Color?)>[
      if (s.held && !k.byValue) ('Dimiliki', qtyLabel(k, s.qty), null),
      if (p != null && !k.byValue && s.held)
        (
          'Harga per ${k.unit}',
          [
            if (quote?.fx != null && i.currency != null)
              foreignPrice(m, i.currency!, p / quote!.fx!),
            priceText(m, p),
            fdate(pricedOn(i)!),
          ].join('\n'),
          null,
        ),
      if (s.held && !k.byValue)
        ('Modal rata-rata', priceText(m, s.cost / s.qty), null),
      if (s.held) ('Modal', m(s.cost), null),
      if (s.held)
        (
          'Untung/rugi belum dijual',
          gainText(m, s.gain, s.gainRatio),
          gainColor(context, s.gain),
        ),
      if (parts != null && s.held) ...[
        (
          '  dari harganya',
          m(parts.price, sign: parts.price > 0 ? '+' : ''),
          gainColor(context, parts.price),
        ),
        (
          '  dari kurs ${i.currency}',
          m(parts.currency, sign: parts.currency > 0 ? '+' : ''),
          gainColor(context, parts.currency),
        ),
      ],
      if (s.held && sellFee > 0)
        (
          'Bersih bila dijual sekarang',
          m((s.value * (1 - sellFee / 100)).round()),
          null,
        ),
      if (s.realized != 0)
        (
          'Untung/rugi terjual',
          m(s.realized, sign: s.realized > 0 ? '+' : ''),
          gainColor(context, s.realized),
        ),
      if (s.income != 0)
        ('Hasil diterima', m(s.income, sign: '+'), context.c.income),
      if (yearly != null)
        (
          'Hasil per tahun',
          '${yearly > 0 ? '+' : ''}${fmtPercent(yearly)}',
          gainColor(context, yearly == 0 ? 0 : (yearly > 0 ? 1 : -1)),
        ),
      if (i.rate > 0)
        (
          'Bunga',
          '${fmtUnits(i.rate, digits: 3)}% setahun, pajak ${fmtUnits(taxOf(i), digits: 2)}%',
          null,
        ),
      if (accrued > 0) ('Bunga berjalan (perkiraan)', m(accrued), null),
      if (next != null)
        (
          'Bunga berikutnya (perkiraan)',
          '${m(next.net)}\n${fdate(next.on)}',
          null,
        ),
      if (due != null)
        (
          'Jatuh tempo',
          i.rollMonths > 0
              ? '${fdate(due)}\ndiperpanjang otomatis'
              : fdate(due),
          null,
        ),
      if (plan != null)
        ('Nabung rutin', '${m(i.planAmount)}\ntiap tanggal ${i.planDay}', null),
      if (i.priceHigh > 0) ('Target harga', priceText(m, i.priceHigh), null),
      if (i.priceLow > 0) ('Batas rugi', priceText(m, i.priceLow), null),
      if (place != null) ('Disimpan di', place.name, null),
      if (i.note.isNotEmpty) ('Keterangan', i.note, null),
    ];
    final trades = sortedTrades(i).reversed.toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          i.name,
          subtitle: i.code.isEmpty ? k.label : '${i.code}, ${k.label}',
          trailing: IconButton(
            tooltip: 'Ubah aset',
            icon: const Icon(PhR.pencilSimple),
            onPressed: () {
              final nav = Navigator.of(context)..pop();
              openInvestmentEditor(nav.context, existing: i);
            },
          ),
        ),
        panelBody([
          Text(
            s.held ? 'Nilai sekarang' : 'Tidak ada yang dimiliki',
            style: TextStyle(color: context.c.mute),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              m(s.value),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                fontFeatures: moneyFeatures,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => openTrade(context, i),
                  child: const _Fit('Beli'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: s.held
                      ? () => openTrade(context, i, kind: TradeKind.sell)
                      : null,
                  child: _Fit(k.byValue ? 'Cairkan' : 'Jual'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  // Bunga yang jadwalnya sudah dekat langsung terisi.
                  onPressed: () {
                    final c = couponToRecord(i, now);
                    openTrade(
                      context,
                      i,
                      kind: TradeKind.income,
                      amount: c?.gross ?? 0,
                      fee: c?.tax ?? 0,
                    );
                  },
                  child: const _Fit('Hasil'),
                ),
              ),
            ],
          ),
          if (s.held) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => openPrices(context, only: i),
              icon: const Icon(PhB.arrowsClockwise, size: 16),
              label: Text(k.byValue ? 'Perbarui nilai' : 'Perbarui harga'),
            ),
          ],
          const SizedBox(height: 4),
          LinkRow(
            child: LinkButton(
              k.byValue ? 'Nabung rutin' : 'Nabung rutin dan batas harga',
              icon: PhR.target,
              onPressed: () => openAssetPlan(context, i),
            ),
          ),
          if (s.held && !k.byValue && i.kind != 'gold')
            LinkRow(
              child: LinkButton(
                _shares.contains(i.kind)
                    ? 'Saham bonus atau pecah saham'
                    : 'Unit tambahan tanpa membeli',
                icon: PhR.arrowsSplit,
                onPressed: () => openAdjust(context, i),
              ),
            ),
          const SizedBox(height: 16),
          for (final (a, b, col) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(a, style: TextStyle(color: context.c.mute)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: Text(
                      b,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: col,
                        fontFeatures: moneyFeatures,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (shown.length > 1) ...[
            const SizedBox(height: 16),
            const SectionTitle('Nilai tiap bulan'),
            const SizedBox(height: 12),
            LineChart(
              values: [for (final x in shown) x.$2],
              labels: [for (final x in shown) bulan[x.$1.month - 1]],
              color: toneOf(k.color, dark: context.c.dark),
              height: 140,
              zeroBased: false,
              format: m.short,
            ),
          ],
          const SizedBox(height: 16),
          const SectionTitle('Riwayat'),
          const SizedBox(height: 4),
          if (trades.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Belum ada pembelian. Ketuk Beli untuk mulai.',
                style: TextStyle(color: context.c.mute),
              ),
            ),
          for (final t in trades) _TradeRow(i, k, t),
        ]),
      ],
    );
  }
}

/// Jenis yang bisa dipecah atau digabung sahamnya.
const _shares = {'stock', 'foreign'};

class _Fit extends StatelessWidget {
  const _Fit(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));
}

class _TradeRow extends StatelessWidget {
  const _TradeRow(this.i, this.k, this.t);
  final Investment i;
  final InvestKind k;
  final InvestTrade t;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final acc = r.account(tradeAccountId(r, t.id))?.name;
    final q = qtyLabel(k, t.qty);
    final title = switch (t.kind) {
      TradeKind.buy => 'Beli',
      TradeKind.sell => k.byValue ? 'Cairkan' : 'Jual',
      TradeKind.income => 'Hasil',
      TradeKind.bonus => 'Bonus',
      TradeKind.split =>
        t.ratio >= 1
            ? 'Pecah saham 1 jadi ${fmtUnits(t.ratio, digits: 4)}'
            : 'Gabung saham ${fmtUnits(1 / t.ratio, digits: 4)} jadi 1',
    };
    final sub = [
      fdate(t.at),
      if (t.hasMoney && t.kind != TradeKind.income && !k.byValue)
        '@ ${priceText(m, t.price)}',
      ?acc,
      if (t.note.isNotEmpty) t.note,
    ].join(' · ');
    final amount = Text(
      t.hasMoney ? m(t.cash, sign: t.kind == TradeKind.buy ? '-' : '+') : '',
      style: TextStyle(
        fontWeight: FontWeight.w600,
        color: t.kind == TradeKind.buy ? context.c.ink : context.c.income,
        fontFeatures: moneyFeatures,
      ),
    );
    final big = isBigText(context);
    return InkWell(
      borderRadius: context.look.small,
      onTap: () => openTrade(context, i, existing: t),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.kind == TradeKind.income ||
                            t.kind == TradeKind.split ||
                            q.isEmpty
                        ? title
                        : '$title $q',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.c.mute, fontSize: 13),
                  ),
                  if (big) amount,
                ],
              ),
            ),
            if (!big) ...[
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: FittedBox(fit: BoxFit.scaleDown, child: amount),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
