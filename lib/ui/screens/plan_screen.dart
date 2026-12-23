import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../domain/calc.dart';
import '../../data/models.dart';
import '../sheets/extras.dart';
import '../sheets/game.dart';
import '../sheets/managers.dart';
import '../sheets/plans.dart';
import '../sheets/vehicles.dart';
import '../widgets/common.dart';

/// Tab Rencana: target tabungan, anggaran, utang-piutang, dan tagihan rutin.
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key});
  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  /// Bagian yang ditampilkan di layar sempit (null = semua).
  String? only;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final pad = context.wide ? 28.0 : 16.0;
    final simple = r.settings.simple;
    final saved = r.goals.fold<int>(0, (a, g) => a + g.saved);
    final target = r.goals.fold<int>(0, (a, g) => a + g.target);
    final bills = r.recurring
        .where((x) => x.kind == TxKind.expense)
        .fold<int>(0, (a, x) => a + monthlyCost(x));
    final owe = r.debts
        .where((d) => d.kind == DebtKind.owe)
        .fold<int>(0, (a, d) => a + d.remaining);

    final hero = HeroCard(
      label: 'Total terkumpul untuk target',
      amount: saved,
      caption: Text(
        target == 0
            ? 'Buat target pertama untuk mulai menabung terarah'
            : '${(saved / target * 100).round()}% dari total target ${m(target)}',
      ),
      stats: [
        HeroStat(
          label: 'Tagihan/bulan',
          value: m(bills),
          icon: PhB.calendarCheck,
        ),
        HeroStat(label: 'Sisa utang', value: m(owe), icon: PhB.handCoins),
      ],
    );
    final goals = SectionCard(
      title: 'Target tabungan',
      trailing: LinkButton(
        'Tambah',
        icon: PhB.plus,
        onPressed: () => showPanel(context, (_) => const GoalEditor()),
      ),
      child: const GoalGrid(),
    );
    final budgets = SectionCard(
      title: 'Anggaran',
      trailing: LinkButton(
        'Tambah',
        icon: PhB.plus,
        onPressed: () => showPanel(context, (_) => const BudgetEditor()),
      ),
      child: const BudgetList(),
    );
    final debts = SectionCard(
      title: 'Utang & piutang',
      trailing: LinkButton(
        'Tambah',
        icon: PhB.plus,
        onPressed: () => showPanel(context, (_) => const DebtEditor()),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [DebtSummary(), SizedBox(height: 8), DebtList(max: 5)],
      ),
    );
    final vehicles = SectionCard(
      title: 'Kendaraan',
      subtitle: 'Pajak, STNK 5 tahunan, servis, dan biaya',
      trailing: LinkButton(
        'Tambah',
        icon: PhB.plus,
        onPressed: () => showPanel(context, (_) => const VehicleEditor()),
      ),
      child: const VehicleList(),
    );
    const reimb = SectionCard(
      title: 'Reimburse',
      subtitle: 'Uang kantor yang menunggu diganti',
      child: ReimburseView(),
    );
    const challenges = ChallengesCard();
    const achievements = AchievementsCard();
    final subs = SectionCard(
      title: 'Langganan & tagihan',
      trailing: LinkButton(
        'Tambah',
        icon: PhB.plus,
        onPressed: () => showPanel(context, (_) => const RecurringEditor()),
      ),
      child: const BillsView(max: 6),
    );

    final title = Padding(
      padding: const EdgeInsets.only(bottom: 14, top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Rencana', style: Theme.of(context).textTheme.headlineSmall),
          Text(
            simple
                ? 'Target, anggaran, utang, dan tagihan'
                : 'Target, anggaran, tantangan, utang, tagihan, dan kendaraan',
            style: TextStyle(color: context.c.mute, fontSize: 13),
          ),
        ],
      ),
    );
    final insets = EdgeInsets.fromLTRB(
      pad,
      context.wide ? 24 : 12,
      pad,
      context.wide ? 40 : 150,
    );
    if (!context.twoCol) {
      // Satu kolom: chip untuk langsung ke satu bagian, dan tiap kartu jadi
      // anak daftar sendiri supaya yang belum terlihat tidak ikut dibangun.
      final sections = <(String, Widget)>[
        ('Target', goals),
        ('Anggaran', budgets),
        ('Tagihan', subs),
        ('Utang', debts),
        if (!simple) ('Tantangan', challenges),
        if (!simple) ('Lencana', achievements),
        if (!simple) ('Kendaraan', vehicles),
        ('Reimburse', reimb),
      ];
      final shown = sections.any((s) => s.$1 == only) ? only : null;
      return ListView(
        key: const PageStorageKey('plan'),
        padding: insets,
        children: [
          title,
          FadeIn(child: hero),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: [
                for (final k in [null, for (final x in sections) x.$1])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(k ?? 'Semua'),
                      selected: shown == k,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => only = k),
                    ),
                  ),
              ],
            ),
          ),
          for (final x in sections)
            if (shown == null || shown == x.$1)
              Padding(
                key: ValueKey(x.$1),
                padding: EdgeInsets.only(
                  top: shown != null || x == sections.first ? 8 : 16,
                ),
                child: x.$2,
              ),
        ],
      );
    }
    return ListView(
      key: const PageStorageKey('plan'),
      padding: insets,
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1144),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                title,
                FadeIn(child: hero),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          FadeIn(delay: 1, child: goals),
                          const SizedBox(height: 16),
                          FadeIn(delay: 2, child: budgets),
                          if (!simple) ...[
                            const SizedBox(height: 16),
                            const FadeIn(delay: 3, child: challenges),
                            const SizedBox(height: 16),
                            FadeIn(delay: 3, child: vehicles),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        children: [
                          if (!simple) ...[
                            const FadeIn(delay: 1, child: achievements),
                            const SizedBox(height: 16),
                          ],
                          FadeIn(delay: 1, child: subs),
                          const SizedBox(height: 16),
                          FadeIn(delay: 2, child: debts),
                          const SizedBox(height: 16),
                          const FadeIn(delay: 3, child: reimb),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
