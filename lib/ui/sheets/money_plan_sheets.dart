import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../domain/health.dart';
import '../../domain/loan.dart';
import '../../domain/money_plans.dart';
import '../widgets/common.dart';
import '../widgets/sum_row.dart';
import 'form_parts.dart' show panelBody, parseAmount;
import 'goal_sheets.dart' show GoalEditor;
import 'input_parts.dart' show fmtInput, moneyField;

Future<void> openFreedom(BuildContext c) =>
    showPanel(c, (_) => const FreedomSheet());
Future<void> openAffordable(BuildContext c) =>
    showPanel(c, (_) => const AffordSheet());
Future<void> openBonus(BuildContext c) =>
    showPanel(c, (_) => const BonusSheet());
Future<void> openLeaks(BuildContext c) =>
    showPanel(c, (_) => const LeakSheet());
Future<void> openLivingCost(BuildContext c) =>
    showPanel(c, (_) => const LivingCostSheet());

/// "8 tahun 3 bulan", "5 bulan".
String spanText(int months) {
  final y = months ~/ 12, m = months % 12;
  if (y == 0) return '$m bulan';
  return m == 0 ? '$y tahun' : '$y tahun $m bulan';
}

Widget numberField(
  TextEditingController t,
  String label,
  String suffix, {
  bool whole = false,
}) => TextField(
  controller: t,
  maxLength: 5,
  keyboardType: TextInputType.numberWithOptions(decimal: !whole),
  inputFormatters: [
    if (whole) FilteringTextInputFormatter.allow(RegExp(r'^\d*')),
  ],
  decoration: InputDecoration(
    labelText: label,
    suffixText: suffix,
    counterText: '',
  ),
);

Widget sheetNote(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.only(top: 12),
  child: Text(text, style: TextStyle(color: context.c.mute, fontSize: 13)),
);

const sheetGap = SizedBox(height: 12);

// ------------------------------------------------------------ bebas finansial

class FreedomSheet extends StatefulWidget {
  const FreedomSheet({super.key});
  @override
  State<FreedomSheet> createState() => _FreedomSheetState();
}

class _FreedomSheetState extends State<FreedomSheet> {
  final withdraw = TextEditingController(text: '4'),
      yearly = TextEditingController(text: '6'),
      spend = TextEditingController();
  late final all = [withdraw, yearly, spend];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (spend.text.isEmpty) {
      final e = monthlyAverage(context.repo, DateTime.now()).expense;
      if (e > 0) spend.text = fmtInput(e);
    }
  }

  @override
  void dispose() {
    for (final t in all) {
      t.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader(
        'Bebas finansial',
        subtitle: 'Dana yang cukup untuk hidup dari hasilnya',
      ),
      panelBody([
        moneyField(context, spend, 'Pengeluaran per bulan'),
        sheetGap,
        numberField(withdraw, 'Diambil per tahun', '%'),
        sheetGap,
        numberField(yearly, 'Hasil investasi per tahun', '%'),
        const SizedBox(height: 16),
        ListenableBuilder(
          listenable: Listenable.merge(all),
          builder: (context, _) => _result(context),
        ),
      ]),
    ],
  );

  Widget _result(BuildContext context) {
    final m = moneyOf(context);
    final e = parseAmount(spend.text);
    final w = parseRate(withdraw.text).clamp(0.5, 20).toDouble();
    final f = freedomOf(
      context.repo,
      DateTime.now(),
      withdraw: w,
      yearly: parseRate(yearly.text).clamp(0, 50).toDouble(),
      expense: e,
    );
    if (e <= 0) {
      return Text(
        'Isi pengeluaran per bulan untuk melihat dananya.',
        style: TextStyle(color: context.c.mute),
      );
    }
    final months = f.months;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResultBox(
          label: 'Dana bebas finansial',
          value: m(f.target),
          rows: [
            SumRow('Sudah terkumpul', m(f.have)),
            SumRow('Sisa pemasukan per bulan', m(f.monthlySave)),
            SumRow(
              'Tercapai dalam',
              months == null
                  ? 'belum terkejar'
                  : months == 0
                  ? 'sudah tercapai'
                  : spanText(months),
              bold: true,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Semantics(
          label: 'Kemajuan ${fmtPercent(f.progress)}',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: f.progress, minHeight: 8),
          ),
        ),
        sheetNote(
          context,
          'Yang terkumpul adalah uang tunai, bank, e-wallet, dan investasi. '
          'Sisa pemasukan diambil dari rata-rata tiga bulan terakhir. Hanya '
          'perkiraan; hasil investasi bisa naik turun.',
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => showPanel(
            context,
            (_) => GoalEditor(
              name: 'Bebas finansial',
              target: f.target,
              icon: 'umbrella',
            ),
          ),
          icon: const Icon(PhB.check, size: 18),
          label: const Text('Jadikan target'),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------- mampu cicil

class AffordSheet extends StatefulWidget {
  const AffordSheet({super.key});
  @override
  State<AffordSheet> createState() => _AffordSheetState();
}

class _AffordSheetState extends State<AffordSheet> {
  final income = TextEditingController(),
      running = TextEditingController(),
      rate = TextEditingController(text: '11'),
      tenor = TextEditingController(text: '60');
  LoanMethod method = LoanMethod.annuity;
  late final all = [income, running, rate, tenor];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (income.text.isEmpty) {
      final h = financeHealth(context.repo, DateTime.now());
      if (h.income > 0) income.text = fmtInput(h.income);
      if (h.installments > 0) running.text = fmtInput(h.installments);
    }
  }

  @override
  void dispose() {
    for (final t in all) {
      t.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader(
        'Mampu cicil',
        subtitle: 'Batas aman cicilan baru sebelum mengambil kredit',
      ),
      panelBody([
        moneyField(context, income, 'Pemasukan per bulan'),
        sheetGap,
        moneyField(context, running, 'Cicilan yang sudah berjalan'),
        sheetGap,
        Segmented<LoanMethod>(
          segments: const [
            ButtonSegment(value: LoanMethod.annuity, label: Text('Anuitas')),
            ButtonSegment(value: LoanMethod.flat, label: Text('Flat')),
          ],
          selected: {method},
          onSelectionChanged: (v) => setState(() => method = v.first),
        ),
        sheetGap,
        numberField(rate, 'Bunga per tahun', '%'),
        sheetGap,
        numberField(tenor, 'Lama cicilan', 'bulan', whole: true),
        const SizedBox(height: 16),
        ListenableBuilder(
          listenable: Listenable.merge(all),
          builder: (context, _) => _result(context),
        ),
      ]),
    ],
  );

  Widget _result(BuildContext context) {
    final m = moneyOf(context);
    final a = affordable(parseAmount(income.text), parseAmount(running.text));
    if (a.income <= 0) {
      return Text(
        'Isi pemasukan per bulan untuk melihat batasnya.',
        style: TextStyle(color: context.c.mute),
      );
    }
    final n = parseAmount(tenor.text).clamp(0, 600);
    final p = a.principal(
      parseRate(rate.text).clamp(0, 100).toDouble(),
      n,
      method,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResultBox(
          label: a.maxInstallment == 0
              ? 'Belum aman menambah cicilan'
              : 'Cicilan baru paling besar',
          value: m(a.maxInstallment),
          rows: [
            SumRow('Batas semua cicilan (30%)', m((a.income * .3).floor())),
            SumRow('Cicilan yang sudah berjalan', m(a.installments)),
            if (n > 0 && a.maxInstallment > 0)
              SumRow('Pinjaman paling besar', m(p), bold: true),
          ],
        ),
        sheetNote(
          context,
          'Patokan umum: semua cicilan tidak lebih dari 30% pemasukan, supaya '
          'kebutuhan dan tabungan tetap aman. Bank bisa memakai batas lain.',
        ),
      ],
    );
  }
}

// ------------------------------------------------------------ bagi bonus

class BonusSheet extends StatefulWidget {
  const BonusSheet({super.key});
  @override
  State<BonusSheet> createState() => _BonusSheetState();
}

class _BonusSheetState extends State<BonusSheet> {
  final amount = TextEditingController();
  bool zakat = false;

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader(
        'Bagi bonus & THR',
        subtitle: 'Saran pembagian uang tambahan dari catatanmu',
      ),
      panelBody([
        moneyField(context, amount, 'Bonus, THR, atau uang tambahan'),
        const SizedBox(height: 4),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Sisihkan zakat atau sedekah 2,5%'),
          value: zakat,
          onChanged: (v) => setState(() => zakat = v),
        ),
        ListenableBuilder(
          listenable: amount,
          builder: (context, _) => _result(context),
        ),
      ]),
    ],
  );

  Widget _result(BuildContext context) {
    final m = moneyOf(context);
    final v = parseAmount(amount.text);
    if (v <= 0) {
      return Text(
        'Isi jumlahnya untuk melihat saran pembagian.',
        style: TextStyle(color: context.c.mute),
      );
    }
    final b = bonusBasis(context.repo, DateTime.now());
    final parts = splitBonus(
      v,
      monthlyExpense: b.expense,
      liquid: b.liquid,
      cardDebt: b.cardDebt,
      goalsLeft: b.goalsLeft,
      zakat: zakat,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResultBox(
          label: 'Saran pembagian',
          value: m(v),
          rows: [for (final p in parts) SumRow(p.label, m(p.amount))],
        ),
        sheetNote(
          context,
          'Utang kartu dan paylater didahulukan karena bunganya paling mahal. '
          'Dana darurat dilengkapi sampai 3 bulan pengeluaran. Ubah sesukamu; '
          'ini hanya saran.',
        ),
      ],
    );
  }
}

// ------------------------------------------------------------- bocor halus

class LeakSheet extends StatelessWidget {
  const LeakSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final leaks = smallLeaks(context.repo, DateTime.now()).take(8).toList();
    final total = leaks.fold<int>(0, (a, l) => a + l.perYear);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Bocor halus',
          subtitle: 'Belanja kecil yang sering, dihitung setahun',
        ),
        panelBody([
          if (leaks.isEmpty)
            const EmptyLine(
              icon: 'coins',
              text:
                  'Belum ada belanja kecil yang sering dalam 3 bulan terakhir.',
            )
          else ...[
            ResultBox(
              label: 'Setahun dari belanja kecil ini',
              value: m(total),
              rows: [
                SumRow(
                  'Bila ditabung 10 tahun (hasil 5%)',
                  m(leaks.fold<int>(0, (a, l) => a + l.tenYears(5))),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final l in leaks)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  l.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${l.count} kali dalam 3 bulan · ${m(l.perMonth)} per bulan',
                ),
                trailing: Text(
                  '${m(l.perYear)}/th',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            sheetNote(
              context,
              'Tidak harus dihentikan. Mengurangi separuhnya saja sudah terasa '
              'dalam setahun.',
            ),
          ],
        ]),
      ],
    );
  }
}

// -------------------------------------------------------- kenaikan biaya hidup

class LivingCostSheet extends StatelessWidget {
  const LivingCostSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final l = livingCost(context.repo, DateTime.now());
    String change(double v) =>
        '${v >= 0 ? 'naik' : 'turun'} ${fmtPercent(v.abs())}';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Biaya hidup',
          subtitle: 'Belanja 3 bulan terakhir dibanding setahun lalu',
        ),
        panelBody([
          if (l == null)
            const EmptyLine(
              icon: 'trend',
              text:
                  'Butuh catatan dari setahun lalu. Bandingannya muncul setelah '
                  'catatanmu genap setahun.',
            )
          else ...[
            ResultBox(
              label: 'Belanja per bulan ${change(l.change)}',
              value: m(l.now),
              rows: [SumRow('Setahun lalu', m(l.before))],
            ),
            const SizedBox(height: 12),
            for (final c in l.categories.take(8))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(c.name),
                subtitle: Text('${m(c.before)} → ${m(c.now)} per bulan'),
                trailing: Text(
                  change(c.change),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: c.change > 0 ? context.c.expense : context.c.mute,
                  ),
                ),
              ),
            sheetNote(
              context,
              'Ini perubahan belanjamu sendiri, gabungan harga dan kebiasaan, '
              'bukan angka inflasi resmi.',
            ),
          ],
        ]),
      ],
    );
  }
}
