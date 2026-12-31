import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart' show Repository, newId;
import '../../domain/calc.dart';
import '../../domain/subscriptions.dart';
import '../widgets/common.dart';
import '../widgets/sum_row.dart';
import 'recurring_sheets.dart' show RecurringEditor, RuleRow, sortedRules;
import 'form_parts.dart' show panelBody;

const _ignoredKey = 'subs_ignored';

Set<String> _ignored(Repository r) => {
  for (final x in (r.settings.extra[_ignoredKey] as List?) ?? const []) '$x',
};

/// Tagihan & langganan: semua yang berulang, biayanya per bulan atau per
/// tahun, dan yang belum tercatat rutin.
class SubsSheet extends StatefulWidget {
  const SubsSheet({super.key});
  @override
  State<SubsSheet> createState() => _SubsSheetState();
}

class _SubsSheetState extends State<SubsSheet> {
  bool yearly = false;

  Future<void> ignore(FoundSubscription s) async {
    final r = context.repo;
    r.settings.extra[_ignoredKey] = [..._ignored(r), s.key];
    await r.saveSettings();
    if (mounted) setState(() {});
  }

  Future<void> accept(FoundSubscription s) async {
    final rule = ruleFrom(s, newId(), DateTime.now());
    await context.repo.upsert(rule);
    if (mounted) {
      toast(context, 'Tercatat otomatis mulai ${fdate(rule.nextDate)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    final now = DateTime.now();
    final rules = [
      for (final x in sortedRules(r.recurring))
        if (x.kind == TxKind.expense) x,
    ];
    if (yearly) {
      rules.sort((a, b) => monthlyCost(b).compareTo(monthlyCost(a)));
    }
    final incomes = [
      for (final x in sortedRules(r.recurring))
        if (x.kind == TxKind.income) x,
    ];
    final moves = [
      for (final x in sortedRules(r.recurring))
        if (x.kind == TxKind.transfer) x,
    ];
    int sum(List<RecurringRule> l) =>
        l.fold<int>(0, (a, x) => a + (yearly ? yearlyCost(x) : monthlyCost(x)));
    final found = findSubscriptions(
      r.allBetween(DateTime(now.year - 2, now.month, now.day), now),
      r.recurring,
      now,
      ignored: _ignored(r),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Tagihan & langganan',
          subtitle: 'Dicatat otomatis saat jatuh tempo',
        ),
        panelBody([
          if (rules.isEmpty &&
              incomes.isEmpty &&
              moves.isEmpty &&
              found.isEmpty)
            const EmptyState(
              icon: 'repeat',
              title: 'Belum ada yang rutin',
              subtitle:
                  'Sewa, listrik, internet, atau gaji bisa dicatat otomatis',
            ),
          if (rules.isNotEmpty || incomes.isNotEmpty) ...[
            Segmented<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Per bulan')),
                ButtonSegment(value: true, label: Text('Per tahun')),
              ],
              selected: {yearly},
              onSelectionChanged: (v) => setState(() => yearly = v.first),
            ),
            const SizedBox(height: 12),
            ResultBox(
              label: yearly ? 'Biaya rutin setahun' : 'Biaya rutin per bulan',
              value: m(sum(rules)),
              rows: [
                if (incomes.isNotEmpty)
                  SumRow('Pemasukan rutin', m(sum(incomes))),
              ],
            ),
          ],
          if (found.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Sepertinya langganan',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            for (final s in found) ...[
              AppCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.last.memo,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${m.tight(s.last.amount)} per ${s.yearly ? 'tahun' : 'bulan'}, terakhir ${fdate(s.last.occurredAt)}',
                      style: TextStyle(color: c.mute, fontSize: 13),
                    ),
                    if (s.rise > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Naik ${m.tight(s.rise)} dari sebelumnya',
                        style: TextStyle(color: c.expense, fontSize: 13),
                      ),
                    ],
                    Wrap(
                      spacing: 8,
                      children: [
                        LinkButton(
                          'Catat otomatis',
                          onPressed: () => once(this, () => accept(s)),
                        ),
                        LinkButton(
                          'Bukan langganan',
                          onPressed: () => once(this, () => ignore(s)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
          ],
          for (final (title, list) in [
            ('Pengeluaran rutin', rules),
            ('Pemasukan rutin', incomes),
            ('Transfer rutin', moves),
          ])
            if (list.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 4),
              for (final x in list) RuleRow(x, yearly: yearly),
            ],
          const SizedBox(height: 16),
          SheetAction(
            label: 'Tambah tagihan',
            onPressed: () => showPanel(context, (_) => const RecurringEditor()),
          ),
        ]),
      ],
    );
  }
}
