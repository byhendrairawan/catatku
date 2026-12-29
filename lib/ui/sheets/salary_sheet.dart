import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../domain/health.dart';
import '../../domain/salary_split.dart';
import '../widgets/common.dart';
import 'budget_sheets.dart' show openBudgets;
import 'form_parts.dart' show panelBody, parseAmount;
import 'input_parts.dart' show fmtInput, moneyField;

/// Bagi gaji ke pos kebutuhan, keinginan, dan tabungan, lalu jadikan anggaran.
Future<void> openSalarySplit(BuildContext c) =>
    showPanel(c, (_) => const SalarySheet());

class SalarySheet extends StatefulWidget {
  const SalarySheet({super.key});
  @override
  State<SalarySheet> createState() => _SalarySheetState();
}

class _SalarySheetState extends State<SalarySheet> {
  SplitScheme scheme = splitSchemes.first;
  late List<int> pct = [for (final p in scheme.posts) p.pct];
  final income = TextEditingController();
  bool ready = false, busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ready) return;
    ready = true;
    final r = context.repo;
    final old = r.settings.extra['salary_split'];
    if (old is Map) {
      scheme =
          splitSchemes.where((s) => s.key == old['scheme']).firstOrNull ??
          scheme;
      final saved = (old['pct'] as List?)?.cast<int>() ?? const [];
      pct = saved.length == scheme.posts.length
          ? [...saved]
          : [for (final p in scheme.posts) p.pct];
      income.text = fmtInput((old['income'] as num?)?.toInt() ?? 0);
    } else {
      income.text = fmtInput(monthlyAverage(r, DateTime.now()).income);
    }
  }

  @override
  void dispose() {
    income.dispose();
    super.dispose();
  }

  int get sum => pct.fold(0, (a, b) => a + b);

  Future<void> save() async {
    setState(() => busy = true);
    final n = await saveSplit(
      context.repo,
      scheme,
      parseAmount(income.text),
      pct,
    );
    if (!mounted) return;
    toast(context, '$n anggaran bulanan disimpan');
    final nav = Navigator.of(context);
    final host = nav.context;
    nav.pop();
    // ignore: use_build_context_synchronously
    openBudgets(host).ignore();
  }

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final c = context.c;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Bagi gaji',
          subtitle: 'Tentukan jatah tiap pos begitu uang masuk',
        ),
        panelBody([
          moneyField(context, income, 'Pemasukan per bulan'),
          const SizedBox(height: 12),
          Segmented<String>(
            segments: [
              for (final s in splitSchemes)
                ButtonSegment(value: s.key, label: Text(s.label)),
            ],
            selected: {scheme.key},
            onSelectionChanged: (v) => setState(() {
              scheme = splitSchemes.firstWhere((s) => s.key == v.first);
              pct = [for (final p in scheme.posts) p.pct];
            }),
          ),
          const SizedBox(height: 16),
          ListenableBuilder(
            listenable: income,
            builder: (context, _) {
              final now = splitAmounts(parseAmount(income.text), pct);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  StackedBar(
                    slices: [
                      for (final (i, p) in scheme.posts.indexed)
                        Slice(p.name, pct[i], p.color),
                    ],
                  ),
                  const SizedBox(height: 12),
                  for (final (i, p) in scheme.posts.indexed)
                    _PostRow(
                      p,
                      pct: pct[i],
                      amount: m(now[i]),
                      onChanged: (v) => setState(() => pct[i] = v),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 4),
          Text(
            sum == 100
                ? 'Kebutuhan, keinginan, dan pos belanja lain jadi anggaran bulanan. Tabungan tidak dianggarkan, sisihkan di awal.'
                : (sum < 100
                      ? 'Masih ada ${100 - sum}% yang belum dibagi'
                      : 'Kelebihan ${sum - 100}%, kurangi salah satu pos'),
            style: TextStyle(
              color: sum == 100 ? c.mute : c.expense,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 16),
          ListenableBuilder(
            listenable: income,
            builder: (context, _) => FilledButton.icon(
              onPressed: sum == 100 && parseAmount(income.text) > 0 && !busy
                  ? save
                  : null,
              icon: const Icon(PhB.check, size: 18),
              label: const Text('Jadikan anggaran'),
            ),
          ),
        ]),
      ],
    );
  }
}

class _PostRow extends StatelessWidget {
  const _PostRow(
    this.p, {
    required this.pct,
    required this.amount,
    required this.onChanged,
  });
  final SplitPost p;
  final int pct;
  final String amount;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final big = isBigText(context);
    final steps = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Kurangi ${p.name}',
          onPressed: pct <= 0 ? null : () => onChanged((pct - 5).clamp(0, 100)),
          icon: const Icon(PhB.minus, size: 16),
        ),
        SizedBox(
          width: big ? 64 : 44,
          child: Text(
            '$pct%',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontFeatures: moneyFeatures,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Tambah ${p.name}',
          onPressed: pct >= 100
              ? null
              : () => onChanged((pct + 5).clamp(0, 100)),
          icon: const Icon(PhB.plus, size: 16),
        ),
      ],
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            amount,
            style: TextStyle(
              color: context.c.mute,
              fontFeatures: moneyFeatures,
            ),
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          IconTile(icon: p.icon, color: p.color, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: big
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [text, steps],
                  )
                : text,
          ),
          if (!big) steps,
        ],
      ),
    );
  }
}
