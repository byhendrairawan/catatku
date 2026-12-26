import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart' show Repository, newId;
import '../../domain/calc.dart';
import '../../domain/subscriptions.dart';
import '../widgets/common.dart';
import '../widgets/sum_row.dart';
import 'managers.dart' show RecurringEditor, freqText, ruleSchedule, panelBody;

/// Pantau langganan: total sebulan, setahun, dan yang belum tercatat rutin.
Future<void> openSubscriptions(BuildContext c) =>
    showPanel(c, (_) => const SubsSheet());

const _ignoredKey = 'subs_ignored';

Set<String> _ignored(Repository r) => {
  for (final x in (r.settings.extra[_ignoredKey] as List?) ?? const []) '$x',
};

class SubsSheet extends StatefulWidget {
  const SubsSheet({super.key});
  @override
  State<SubsSheet> createState() => _SubsSheetState();
}

class _SubsSheetState extends State<SubsSheet> {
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
      for (final x in r.recurring)
        if (x.kind == TxKind.expense) x,
    ]..sort((a, b) => monthlyCost(b).compareTo(monthlyCost(a)));
    final found = findSubscriptions(
      r.allBetween(DateTime(now.year - 2, now.month, now.day), now),
      r.recurring,
      now,
      ignored: _ignored(r),
    );
    final month = rules.fold<int>(0, (a, x) => a + monthlyCost(x));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Pantau langganan',
          subtitle: 'Biaya rutin yang jalan terus tanpa terasa',
        ),
        panelBody([
          if (rules.isEmpty && found.isEmpty)
            const EmptyState(
              icon: 'repeat',
              title: 'Belum ada yang rutin',
              subtitle: 'Pembayaran yang sama tiap bulan akan dikenali sendiri',
            ),
          if (rules.isNotEmpty)
            ResultBox(
              label: 'Biaya rutin setahun',
              value: m(month * 12),
              rows: [SumRow('Rata-rata per bulan', m(month))],
            ),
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
                      '${m(s.last.amount)} per ${s.yearly ? 'tahun' : 'bulan'}, terakhir ${fdate(s.last.occurredAt)}',
                      style: TextStyle(color: c.mute, fontSize: 13),
                    ),
                    if (s.rise > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Naik ${m(s.rise)} dari sebelumnya',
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
          if (rules.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Sudah tercatat rutin',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ],
          for (final x in rules)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: IconTile(
                icon: r.category(x.categoryId)?.icon ?? 'dots',
                color: r.category(x.categoryId)?.color ?? 0xFF64748B,
              ),
              title: Text(
                x.memo.isEmpty
                    ? (r.category(x.categoryId)?.name ?? 'Tanpa nama')
                    : x.memo,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                x.active
                    ? '${freqText(x)}, ${m(monthlyCost(x) * 12)} setahun'
                    : ruleSchedule(x),
              ),
              onTap: () =>
                  showPanel(context, (_) => RecurringEditor(existing: x)),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => showPanel(context, (_) => const RecurringEditor()),
            icon: const Icon(PhB.plus, size: 18),
            label: const Text('Tambah langganan'),
          ),
        ]),
      ],
    );
  }
}
