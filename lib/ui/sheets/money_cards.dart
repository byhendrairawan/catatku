import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/credit_card.dart';
import '../../domain/month.dart';
import '../../domain/net_worth.dart';
import '../widgets/common.dart';
import 'game.dart' show FreeDayButton;
import 'wallet_sheet.dart';

class NoSpendCard extends StatelessWidget {
  const NoSpendCard({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final now = DateTime.now();
    final ns = r.memo(
      'nospend:${r.settings.selectedBookId}:${ymd(now)}',
      () => noSpend(shownTxns(r), now),
    );
    if (ns.empty) {
      return const SectionCard(
        title: 'Hari tanpa belanja',
        child: EmptyLine(
          icon: 'cal',
          text: 'Mulai dihitung sejak catatan pertamamu',
        ),
      );
    }
    final last = DateTime(now.year, now.month + 1, 0).day;
    return SectionCard(
      title: 'Hari tanpa belanja',
      subtitle: ns.streak > 0
          ? '${ns.streak} hari berturut-turut'
          : 'Hari ini sudah ada belanja',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ns.streak > 0) ...[
            const Mascot(mood: Mood.happy, size: 40),
            const SizedBox(width: 4),
          ],
          Icon(
            PhF.fire,
            color: ns.streak > 0 ? context.c.gold : context.c.faint,
            size: 20,
          ),
          const SizedBox(width: 4),
          Text(
            '${ns.daysThisMonth}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
          ),
          Text(' hari', style: TextStyle(color: context.c.mute, fontSize: 13)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [
              for (var d = 1; d <= last; d++)
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: d > now.day
                        ? Colors.transparent
                        : ns.days.contains(d)
                        ? context.c.income.withValues(alpha: .16)
                        : context.c.soft,
                    borderRadius: BorderRadius.circular(8),
                    border: d == now.day
                        ? Border.all(color: context.c.brand, width: 1.5)
                        : null,
                  ),
                  child: Text(
                    '$d',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: d > now.day
                          ? context.c.faint
                          : ns.days.contains(d)
                          ? context.c.income
                          : context.c.mute,
                    ),
                  ),
                ),
            ],
          ),
          const FreeDayButton(),
        ],
      ),
    );
  }
}

class NetWorthCard extends StatelessWidget {
  const NetWorthCard({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final h = r.memo(
      'networth:${ymd(DateTime.now())}',
      () => netWorthHistory(
        r.accounts,
        r.allTxns,
        DateTime.now(),
        investments: r.investments,
        debts: r.debts,
        assets: r.assets,
      ),
    );
    final first = h.first.$2, last = h.last.$2;
    final diff = last - first;
    return SectionCard(
      title: 'Kekayaan bersih 12 bulan',
      subtitle:
          '${diff >= 0 ? 'Naik' : 'Turun'} ${m.tight(diff.abs())} sejak ${bulan[h.first.$1.month - 1]} ${h.first.$1.year}',
      child: LineChart(
        values: [for (final x in h) x.$2],
        labels: [for (final x in h) bulan[x.$1.month - 1]],
        color: diff >= 0 ? context.c.income : context.c.expense,
        height: 150,
        format: m.short,
      ),
    );
  }
}

class CreditCards extends StatelessWidget {
  const CreditCards({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final cards = r.accounts
        .where((a) => a.kind == 'credit' || a.kind == 'paylater')
        .toList();
    if (cards.isEmpty) return const SizedBox.shrink();
    final now = DateTime.now();
    return SectionCard(
      title: 'Kartu kredit & paylater',
      child: Column(
        children: [
          for (final a in cards)
            Builder(
              builder: (context) {
                final ci = creditInfo(
                  a,
                  const [],
                  now,
                  balance: r.balanceOf(a),
                );
                final col = ci.ratio > .8
                    ? context.c.expense
                    : toneOf(a.color, dark: context.c.dark);
                return InkWell(
                  borderRadius: context.look.small,
                  onTap: () => openWallet(context, a),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            AccountBadge(a, size: 40),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    a.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    [
                                          if (ci.nextDue != null)
                                            'Jatuh tempo ${dueLabel(ci.nextDue!, now: now)}',
                                          if (ci.nextStatement != null)
                                            'cetak ${fshort(ci.nextStatement!)}',
                                        ]
                                        .join(' · ')
                                        .ifEmpty(
                                          'Atur tanggal tagihan di pengaturan dompet',
                                        ),
                                    style: TextStyle(
                                      color: context.c.mute,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  m(ci.used),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: moneyFeatures,
                                  ),
                                ),
                                if (ci.limit > 0)
                                  Text(
                                    'sisa ${m.short(ci.available)}',
                                    style: TextStyle(
                                      color: context.c.mute,
                                      fontSize: 12,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                        if (ci.limit > 0) ...[
                          const SizedBox(height: 8),
                          ProgressBar(
                            value: ci.ratio.clamp(0, 1),
                            color: col,
                            height: 6,
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

extension on String {
  String ifEmpty(String v) => isEmpty ? v : this;
}
