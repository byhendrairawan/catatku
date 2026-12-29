import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/auto_budget.dart';
import '../widgets/common.dart';
import 'form_parts.dart' show panelBody, parseAmount;
import 'input_parts.dart' show ThousandsFormatter, fmtInput;

List<BudgetIdea> _ideas(Repository r) {
  final now = DateTime.now();
  return r.memo('budgetIdeas:${ymd(now)}', () => budgetIdeas(r, now));
}

/// Tombol usulan anggaran. Tidak tampil bila tidak ada yang bisa diusulkan.
class BudgetIdeasLink extends StatelessWidget {
  const BudgetIdeasLink({super.key});
  @override
  Widget build(BuildContext context) => _ideas(context.repo).isEmpty
      ? const SizedBox.shrink()
      : LinkRow(
          child: LinkButton(
            'Buatkan dari kebiasaanku',
            onPressed: () => showPanel(context, (_) => const AutoBudgetSheet()),
          ),
        );
}

class AutoBudgetSheet extends StatefulWidget {
  const AutoBudgetSheet({super.key});
  @override
  State<AutoBudgetSheet> createState() => _AutoBudgetSheetState();
}

class _AutoBudgetSheetState extends State<AutoBudgetSheet> {
  late final ideas = _ideas(AppScope.read(context));
  late final amounts = [
    for (final x in ideas) TextEditingController(text: fmtInput(x.amount)),
  ];
  late final picked = {for (var i = 0; i < ideas.length; i++) i};

  @override
  void dispose() {
    for (final c in amounts) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() => once(this, () async {
    final list = [
      for (final i in picked)
        if (parseAmount(amounts[i].text) case final v when v > 0)
          Budget(
            id: newId(),
            name: ideas[i].category.name,
            limit: v,
            items: [BudgetItem(ideas[i].category.id, v)],
          ),
    ];
    if (list.isEmpty) return toast(context, 'Pilih minimal satu kategori');
    await context.repo.upsertAll(list);
    if (!mounted) return;
    toast(context, '${list.length} anggaran dibuat');
    Navigator.pop(context);
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final m = moneyOf(context);
    final n = ideas.firstOrNull?.months.length ?? 0;
    final total = picked.fold(0, (a, i) => a + parseAmount(amounts[i].text));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          'Anggaran dari kebiasaan',
          subtitle: 'Dihitung dari $n bulan terakhir',
        ),
        panelBody([
          for (final (i, x) in ideas.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Checkbox(
                    value: picked.contains(i),
                    semanticLabel: x.category.name,
                    onChanged: (v) =>
                        setState(() => v! ? picked.add(i) : picked.remove(i)),
                  ),
                  IconTile(
                    icon: x.category.icon,
                    color: x.category.color,
                    size: 36,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          x.category.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          x.months.map(m.short).join(' · '),
                          style: TextStyle(color: c.mute, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 132,
                    child: TextField(
                      controller: amounts[i],
                      enabled: picked.contains(i),
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.end,
                      style: const TextStyle(fontSize: 15),
                      inputFormatters: [ThousandsFormatter()],
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(isDense: true),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Text(
            'Total ${m.tight(total)} per bulan. Angka kecil di bawah nama adalah '
            'belanja tiap bulannya.',
            style: TextStyle(color: c.mute, fontSize: 13),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: picked.isEmpty ? null : _save,
            child: Text(
              picked.isEmpty
                  ? 'Buat anggaran'
                  : 'Buat ${picked.length} anggaran',
            ),
          ),
        ]),
      ],
    );
  }
}

/// Usulan menggeser jatah saat ada anggaran yang lewat batas.
class ShiftHint extends StatelessWidget {
  const ShiftHint({super.key});

  Future<void> _apply(BuildContext context, BudgetShift x) =>
      once(context, () async {
        final messenger = ScaffoldMessenger.of(context);
        final undo = await applyShift(context.repo, x);
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: const Text('Jatah digeser untuk bulan ini'),
              action: SnackBarAction(label: 'Batalkan', onPressed: undo),
            ),
          );
      });

  @override
  Widget build(BuildContext context) {
    final x = shiftIdea(context.repo, DateTime.now());
    if (x == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: context.c.brandSoft,
        borderRadius: context.look.small,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${shiftText(x, moneyOf(context).tight)} Bulan depan kembali seperti semula.',
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 8),
          FilledButton.tonal(
            onPressed: () => _apply(context, x),
            child: const Text('Geser jatah'),
          ),
        ],
      ),
    );
  }
}
