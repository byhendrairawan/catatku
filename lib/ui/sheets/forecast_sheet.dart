import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/arisan.dart' show arisanPayIds, arisanUnpaid;
import '../../domain/forecast.dart';
import '../widgets/common.dart';
import 'managers.dart' show RecurringEditor, panelBody;

Forecast _forecast(Repository r, int days, {bool withDaily = true}) {
  final now = DateTime.now();
  return r.memo(
    'forecast:${ymd(now)}:$days:$withDaily',
    () => forecastBalance(
      accounts: r.accounts,
      txns: r.allTxns,
      rules: r.recurring,
      debts: r.debts,
      now: now,
      categoryName: (id) => r.category(id)?.name ?? 'Tanpa kategori',
      days: days,
      withDaily: withDaily,
      arisanPayments: arisanPayIds(r),
      arisans: arisanUnpaid(
        r,
        now,
        DateTime(now.year, now.month, now.day + days),
      ),
    ),
  );
}

/// Ada yang bisa diperkirakan (saldo, jadwal, atau kebiasaan belanja).
bool hasForecast(Repository r) {
  final f = _forecast(r, 30);
  return f.events.isNotEmpty || (f.start != 0 && f.dailySpend > 0);
}

/// Perkiraan saldo beberapa minggu ke depan.
Future<void> openForecast(BuildContext c) =>
    showPanel(c, (_) => const ForecastSheet());

/// Satu kalimat kesimpulan, merah bila saldo diperkirakan minus.
class _Verdict extends StatelessWidget {
  const _Verdict(this.f);
  final Forecast f;
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final short = f.shortDay;
    final col = short != null ? context.c.expense : context.c.income;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: col.withValues(alpha: .10),
        borderRadius: context.look.small,
      ),
      child: Row(
        children: [
          Glyph(short != null ? 'warn' : 'shield', size: 20, color: col),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              short != null
                  ? 'Saldo bisa minus mulai ${fshort(short)}. Kurang sampai ${m(-f.lowest)}.'
                  : 'Cukup sampai ${fshort(f.days.last)}. Terendah ${m(f.lowest)} pada ${fshort(f.lowestDay)}.',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

class _Chart extends StatelessWidget {
  const _Chart(this.f, {this.height = 150});
  final Forecast f;
  final double height;
  @override
  Widget build(BuildContext context) => LineChart(
    values: f.balances,
    labels: [for (final d in f.days) fshort(d)],
    color: f.shortDay != null ? context.c.expense : context.c.brand,
    height: height,
    markLowest: true,
    format: moneyOf(context).short,
  );
}

/// Kartu Beranda: saldo 30 hari ke depan.
class ForecastCard extends StatelessWidget {
  const ForecastCard({super.key});
  @override
  Widget build(BuildContext context) {
    final f = _forecast(context.repo, 30);
    final m = moneyOf(context);
    return SectionCard(
      title: 'Perkiraan saldo',
      subtitle: '30 hari ke depan',
      trailing: LinkButton('Rincian', onPressed: () => openForecast(context)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              Text(
                m(f.end),
                style: const TextStyle(
                  fontSize: 22,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.4,
                  fontFeatures: moneyFeatures,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  'pada ${fshort(f.days.last)}',
                  style: TextStyle(color: context.c.mute, fontSize: 13),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          _Chart(f, height: 132),
          const SizedBox(height: 12),
          _Verdict(f),
        ],
      ),
    );
  }
}

class ForecastSheet extends StatefulWidget {
  const ForecastSheet({super.key});
  @override
  State<ForecastSheet> createState() => _ForecastSheetState();
}

class _ForecastSheetState extends State<ForecastSheet> {
  int days = 30;
  bool daily = true;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final f = _forecast(r, days, withDaily: daily);
    final usual = daily ? f.dailySpend : _forecast(r, days).dailySpend;
    Widget stat(String label, int v) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: context.c.mute)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              m(v),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: v < 0 ? context.c.expense : context.c.ink,
                fontFeatures: moneyFeatures,
              ),
            ),
          ),
        ],
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Perkiraan saldo',
          subtitle: 'Uang tunai, bank, dan e-wallet',
        ),
        panelBody([
          Segmented<int>(
            segments: const [
              ButtonSegment(value: 30, label: Text('30 hari')),
              ButtonSegment(value: 60, label: Text('60 hari')),
              ButtonSegment(value: 90, label: Text('90 hari')),
            ],
            selected: {days},
            onSelectionChanged: (v) => setState(() => days = v.first),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              stat('Sekarang', f.start),
              const SizedBox(width: 12),
              stat('Terendah', f.lowest),
              const SizedBox(width: 12),
              stat('Akhir', f.end),
            ],
          ),
          const SizedBox(height: 8),
          _Chart(f, height: 190),
          const SizedBox(height: 12),
          _Verdict(f),
          if (usual > 0)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Hitung belanja harian'),
              subtitle: Text('Kebiasaanmu sekitar ${m(usual)} per hari'),
              value: daily,
              onChanged: (v) => setState(() => daily = v),
            )
          else
            const SizedBox(height: 12),
          if (!f.hasIncome) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: context.c.brandSoft,
                borderRadius: context.look.small,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Belum ada pemasukan terjadwal, jadi saldo hanya terlihat turun. Jadwalkan gajimu supaya perkiraannya pas.',
                    style: TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.tonal(
                    onPressed: () => showPanel(
                      context,
                      (_) => const RecurringEditor(kind: TxKind.income),
                    ),
                    child: const Text('Jadwalkan gaji'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            'Yang akan terjadi',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          if (f.events.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Belum ada tagihan, gaji, atau cicilan terjadwal.',
                style: TextStyle(color: context.c.mute, fontSize: 14),
              ),
            ),
          for (final e in f.events.take(60)) _event(context, r, m, e),
          const SizedBox(height: 12),
          Text(
            'Dihitung dari transaksi berulang, cicilan, utang, dan tagihan kartu. Piutang tidak dihitung karena belum pasti dibayar.',
            style: TextStyle(color: context.c.mute, fontSize: 13),
          ),
        ]),
      ],
    );
  }

  Widget _event(BuildContext context, Repository r, Money m, ForecastEvent e) {
    final cat = r.category(e.categoryId);
    final into = e.amount > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          IconTile(
            icon: cat?.icon ?? (into ? 'coins' : 'receipt'),
            color: cat?.color ?? (into ? 0xFF0CA678 : 0xFFE8590C),
            size: 40,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  '${fshort(e.date)}, ${dueLabel(e.date).toLowerCase()}',
                  style: TextStyle(fontSize: 13, color: context.c.mute),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                m(e.amount.abs(), sign: into ? '+' : '-'),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: into ? context.c.income : context.c.ink,
                  fontFeatures: moneyFeatures,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
