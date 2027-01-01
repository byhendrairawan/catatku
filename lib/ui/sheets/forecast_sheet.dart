import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/invest_ops.dart' show usualWallet;
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/arisan.dart' show arisanPayIds, arisanUnpaid;
import '../../domain/forecast.dart';
import '../../domain/invest_income.dart' show investForecast;
import '../../domain/salary.dart' show salaryEvents;
import '../widgets/common.dart';
import 'recurring_sheets.dart' show RecurringEditor;
import 'form_parts.dart' show panelBody, parseAmount;
import 'input_parts.dart' show fmtInput, moneyField;

Forecast forecastOf(Repository r, int days, {bool withDaily = true}) {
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
      salaries: [
        ...salaryEvents(r, now, DateTime(now.year, now.month, now.day + days)),
        ...investForecast(
          r.investments,
          now,
          DateTime(now.year, now.month, now.day + days),
          (i, kind) => usualWallet(r, i, kind),
        ),
      ],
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
  final f = forecastOf(r, 30);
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
                  ? 'Saldo bisa minus mulai ${fshort(short)}. Kurang sampai ${m.tight(-f.lowest)}.'
                  : 'Cukup sampai ${fshort(f.days.last)}. Terendah ${m.tight(f.lowest)} pada ${fshort(f.lowestDay)}.',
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
    final f = forecastOf(context.repo, 30);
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

  /// Pengandaian yang sedang dicoba. Hilang saat lembar ditutup.
  final ideas = <WhatIf>[];
  int cut = 0;

  Future<void> _try(
    String title, {
    bool income = false,
    bool monthly = false,
  }) async {
    final x = await showPanel<WhatIf>(
      context,
      (_) => _WhatIfEditor(title: title, income: income, monthly: monthly),
    );
    if (x != null && mounted) setState(() => ideas.add(x));
  }

  Widget _whatIf(BuildContext context, Forecast plan, Forecast f) {
    final c = context.c;
    final m = moneyOf(context);
    final diff = f.end - plan.end;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Bagaimana kalau…', style: context.heading),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              label: const Text('Beli sesuatu'),
              onPressed: () => _try('Beli sesuatu'),
            ),
            ActionChip(
              label: const Text('Tagihan baru'),
              onPressed: () => _try('Tagihan baru', monthly: true),
            ),
            ActionChip(
              label: const Text('Pemasukan tambahan'),
              onPressed: () => _try('Pemasukan tambahan', income: true),
            ),
            if (plan.dailySpend > 0)
              for (final p in const [10, 20, 30])
                ChoiceChip(
                  label: Text('Hemat $p%'),
                  selected: cut == p,
                  onSelected: (v) => setState(() => cut = v ? p : 0),
                ),
          ],
        ),
        for (final x in ideas)
          Row(
            children: [
              Expanded(
                child: Text(
                  '${x.label} ${m.tight(x.amount.abs(), sign: x.amount > 0 ? '+' : '-')}'
                  '${x.monthly ? ' tiap bulan mulai' : ' pada'} ${fshort(x.date)}',
                  style: const TextStyle(fontSize: 14),
                ),
              ),
              IconButton(
                tooltip: 'Hapus ${x.label}',
                icon: Icon(PhB.x, size: 16, color: c.mute),
                onPressed: () => setState(() => ideas.remove(x)),
              ),
            ],
          ),
        if (ideas.isNotEmpty || cut > 0) ...[
          const SizedBox(height: 8),
          Text(
            diff == 0
                ? 'Belum berpengaruh dalam $days hari ke depan.'
                : 'Saldo akhir ${m.tight(diff.abs())} ${diff > 0 ? 'lebih banyak' : 'lebih sedikit'} '
                      'daripada rencana sekarang (${m.tight(plan.end)}).',
            style: TextStyle(color: c.mute, fontSize: 13),
          ),
          Text(
            'Ini hanya coba-coba, tidak ada yang dicatat.',
            style: TextStyle(color: c.mute, fontSize: 13),
          ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final plan = forecastOf(r, days, withDaily: daily);
    final f = ideas.isEmpty && cut == 0
        ? plan
        : tryWhatIf(plan, ideas, cut: cut);
    final usual = daily ? plan.dailySpend : forecastOf(r, days).dailySpend;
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
          subtitle: 'Uang tunai, bank, e-wallet, dan e-money',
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
              subtitle: Text('Kebiasaanmu sekitar ${m.tight(usual)} per hari'),
              value: daily,
              onChanged: (v) => setState(() {
                daily = v;
                if (!v) cut = 0;
              }),
            )
          else
            const SizedBox(height: 12),
          _whatIf(context, plan, f),
          if (!plan.hasIncome) ...[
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
          Text('Yang akan terjadi', style: context.heading),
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

/// Mengisi satu pengandaian. Hasilnya dikembalikan, tidak disimpan.
class _WhatIfEditor extends StatefulWidget {
  const _WhatIfEditor({
    required this.title,
    required this.income,
    required this.monthly,
  });
  final String title;
  final bool income, monthly;
  @override
  State<_WhatIfEditor> createState() => _WhatIfEditorState();
}

class _WhatIfEditorState extends State<_WhatIfEditor> {
  final name = TextEditingController();
  final amount = TextEditingController(text: fmtInput(0));
  late bool monthly = widget.monthly;
  late DateTime date = () {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day + 1);
  }();

  @override
  void dispose() {
    name.dispose();
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(widget.title, subtitle: 'Hanya coba-coba, tidak dicatat'),
      panelBody([
        moneyField(context, amount, 'Jumlah', autofocus: true),
        const SizedBox(height: 12),
        TextField(
          controller: name,
          maxLength: 40,
          decoration: const InputDecoration(
            labelText: 'Nama (opsional)',
            counterText: '',
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: ActionChip(
            label: Text('${monthly ? 'Mulai' : 'Tanggal'} ${fdate(date)}'),
            onPressed: () async {
              final n = DateTime.now();
              final p = await showDatePicker(
                context: context,
                initialDate: date,
                firstDate: DateTime(n.year, n.month, n.day + 1),
                lastDate: DateTime(n.year, n.month, n.day + 90),
              );
              if (p != null && mounted) setState(() => date = p);
            },
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Berulang tiap bulan'),
          value: monthly,
          onChanged: (v) => setState(() => monthly = v),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () {
            final v = parseAmount(amount.text);
            if (v <= 0) return toast(context, 'Isi jumlahnya dulu');
            Navigator.pop(
              context,
              WhatIf(
                name.text.trim().isEmpty ? widget.title : name.text.trim(),
                widget.income ? v : -v,
                date,
                monthly: monthly,
              ),
            );
          },
          child: const Text('Lihat hasilnya'),
        ),
      ]),
    ],
  );
}
