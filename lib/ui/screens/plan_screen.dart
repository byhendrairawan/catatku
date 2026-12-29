import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/salary.dart';
import '../../domain/schedule.dart';
import '../../domain/vehicle.dart';
import '../sheets/due.dart';
import '../sheets/txn_sheets.dart';
import '../sheets/game.dart';
import '../sheets/budget_sheets.dart';
import '../sheets/recurring_sheets.dart';
import '../sheets/goal_sheets.dart';
import '../sheets/debt_sheets.dart';
import '../sheets/salary_pay_sheet.dart';
import '../sheets/vehicles.dart';
import '../widgets/common.dart';
import '../widgets/grid.dart';

/// Tab Rencana: apa yang harus dibayar berikutnya, lalu target, anggaran,
/// utang, dan lainnya sebagai baris ringkas yang bisa dibuka.
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key});
  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  static const _days = 30;

  /// Bagian yang sudah diketuk: terbuka, atau terlipat bila tadinya terbuka.
  final open = <String>{};

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final now = DateTime.now();
    final pad = context.wide ? 28.0 : 16.0;
    // Tagihan kartu dihitung dari semua catatan, jadi disimpan sampai berubah.
    final due = r.memo(
      'schedule:${ymd(now)}',
      () => moneySchedule(r, now, days: _days),
    );
    final late = due.where((d) => d.lateAt(now)).length;
    final saved = r.goals.fold<int>(0, (a, g) => a + g.saved);
    final owe = r.debts
        .where((d) => d.kind == DebtKind.owe)
        .fold<int>(0, (a, d) => a + d.remaining);

    final hero = HeroCard(
      motif: Motif.truntum,
      compact: !context.wide,
      label:
          'Harus dibayar sampai ${fshort(DateTime(now.year, now.month, now.day + _days))}',
      amount: due.fold(0, (a, d) => a + d.amount),
      caption: Text(
        due.isEmpty
            ? 'Tidak ada yang jatuh tempo sebulan ke depan'
            : '${due.length} pembayaran${late > 0 ? ', $late sudah lewat tempo' : ''}',
      ),
      stats: [
        HeroStat(
          label: 'Tabungan target',
          value: m(saved),
          icon: 'piggy',
          plain: !context.wide,
        ),
        HeroStat(
          label: 'Sisa utang',
          value: m(owe),
          icon: 'handcoins',
          plain: !context.wide,
        ),
      ],
    );
    final schedule = _ScheduleCard(due);
    final sections = _sections(context, now);
    // Dengan kisi, bagian yang ada isinya langsung terbuka di kartunya sendiri.
    final grid = context.twoCol;
    Widget fold(List<_Section> list) => AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, x) in list.indexed) ...[
            if (i > 0) Divider(height: 1, indent: 52, color: context.c.line),
            _FoldRow(
              x,
              open: open.contains(x.title) != (grid && x.live),
              onToggle: () => setState(
                () => open.contains(x.title)
                    ? open.remove(x.title)
                    : open.add(x.title),
              ),
            ),
          ],
        ],
      ),
    );

    const title = PageTitle('Rencana');
    final insets = EdgeInsets.fromLTRB(
      pad,
      context.wide ? 24 : 12,
      pad,
      context.wide ? 40 : 112,
    );
    if (!context.twoCol) {
      return ListView(
        key: const PageStorageKey('plan'),
        padding: insets,
        children: [
          title,
          FadeIn(child: hero),
          const SizedBox(height: 16),
          FadeIn(delay: 1, child: schedule),
          const SizedBox(height: 16),
          FadeIn(delay: 2, child: fold(sections)),
        ],
      );
    }
    return ListView(
      key: const PageStorageKey('plan'),
      padding: insets,
      children: [
        PageBody(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              title,
              CardGrid(
                cols: context.cols,
                drop: coverRing,
                children: [
                  FadeIn(child: hero),
                  FadeIn(delay: 1, child: schedule),
                  for (final x in sections)
                    if (x.live)
                      FadeIn(
                        key: ValueKey(x.title),
                        delay: 2,
                        child: fold([x]),
                      ),
                  if (sections.any((x) => !x.live))
                    FadeIn(
                      key: const ValueKey('lain'),
                      delay: 2,
                      child: fold([
                        for (final x in sections)
                          if (!x.live) x,
                      ]),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<_Section> _sections(BuildContext context, DateTime now) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    final simple = r.settings.simple;

    final saved = r.goals.fold<int>(0, (a, g) => a + g.saved);
    final target = r.goals.fold<int>(0, (a, g) => a + g.target);

    final used = [for (final b in r.budgets) r.usageOf(b, now).ratio(b.limit)];
    final over = used.where((p) => p >= 1).length;
    final near = used.where((p) => p >= .8 && p < 1).length;
    final worst = used.fold<double>(0, (a, p) => p > a ? p : a);

    final owes = r.debts.where((d) => d.kind == DebtKind.owe);
    final owe = owes.fold<int>(0, (a, d) => a + d.remaining);
    final oweAll = owes.fold<int>(0, (a, d) => a + d.amount);
    final lend = r.debts
        .where((d) => d.kind == DebtKind.lend)
        .fold<int>(0, (a, d) => a + d.remaining);

    final alerts = [
      for (final v in r.vehicles)
        for (final a in vehicleAlerts(v, now))
          if (a.soon) a,
    ]..sort((a, b) => (a.overdue ? 0 : 1).compareTo(b.overdue ? 0 : 1));

    final reimb = r.txns
        .where((t) => t.reimburse == 1)
        .fold<int>(0, (a, t) => a + r.reimburseLeft(t));

    final pays = [
      for (final s in r.salaries)
        if (salaryStateOf(r, s) case final x when !x.done) x,
    ];
    final payPaid = pays.fold<int>(0, (a, x) => a + x.paid);
    final payLeft = pays.fold<int>(0, (a, x) => a + x.left);

    return [
      _Section(
        'Target tabungan',
        'target',
        0xFF0CA678,
        r.goals.isEmpty
            ? 'Nabung terarah, misalnya dana darurat'
            : '${r.goals.length} target, ${m.tight(saved)} terkumpul',
        const GoalGrid(),
        progress: target > 0 ? saved / target : null,
        color: c.income,
        live: r.goals.isNotEmpty,
        onAdd: () => showPanel(context, (_) => const GoalEditor()),
      ),
      _Section(
        'Anggaran',
        'pie',
        0xFF0F5C4D,
        used.isEmpty
            ? 'Batasi belanja per hari, minggu, atau bulan'
            : over > 0
            ? '$over dari ${used.length} anggaran lewat batas'
            : near > 0
            ? '$near dari ${used.length} anggaran hampir habis'
            : '${used.length} anggaran, semuanya aman',
        const BudgetList(card: true),
        progress: used.isEmpty ? null : worst,
        // Hijau tetap, bukan warna tab yang kemerahan.
        color: over > 0
            ? c.expense
            : near > 0
            ? c.gold
            : c.income,
        alert: over > 0,
        live: used.isNotEmpty,
        onAdd: () => showPanel(context, (_) => const BudgetEditor()),
      ),
      _Section(
        'Utang & piutang',
        'handcoins',
        0xFFE8590C,
        r.debts.isEmpty
            ? 'Catat pinjaman supaya diingatkan'
            : owe == 0 && lend == 0
            ? 'Semua sudah lunas'
            : [
                if (owe > 0) 'Sisa utang ${m.tight(owe)}',
                if (lend > 0) 'piutang ${m.tight(lend)}',
              ].join(', '),
        r.debts.isEmpty
            ? const EmptyLine(
                icon: 'handcoins',
                text: 'Catat pinjaman supaya jatuh temponya diingatkan',
              )
            : const Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DebtSummary(),
                  SizedBox(height: 8),
                  DebtList(max: 5),
                ],
              ),
        progress: oweAll > 0 ? 1 - owe / oweAll : null,
        color: c.income,
        live: r.debts.isNotEmpty,
        onAdd: () => showPanel(context, (_) => const DebtEditor()),
      ),
      _Section(
        'Gaji dicicil',
        'coins',
        0xFF0CA678,
        r.salaries.isEmpty
            ? 'Pantau gaji yang dibayar bertahap'
            : pays.isEmpty
            ? 'Semua sudah dibayar'
            : 'Dibayar ${m.tight(payPaid)}, sisa ${m.tight(payLeft)}',
        const Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [SalaryCards(max: 4), _AllSalaries()],
        ),
        progress: pays.isEmpty ? null : payPaid / (payPaid + payLeft),
        color: c.income,
        live: pays.isNotEmpty,
        onAdd: () => openSalaryEditor(context),
      ),
      if (!simple) ...[
        _Section(
          'Kendaraan',
          'motor',
          0xFF1C7ED6,
          r.vehicles.isEmpty
              ? 'Pajak, STNK, dan servis tidak lupa'
              : alerts.isEmpty
              ? '${r.vehicles.length} kendaraan, belum ada yang jatuh tempo'
              : '${r.vehicles.length} kendaraan, ${alertText(alerts.first).toLowerCase()}',
          const VehicleList(),
          alert: alerts.any((a) => a.overdue),
          live: r.vehicles.isNotEmpty,
          onAdd: () => showPanel(context, (_) => const VehicleEditor()),
        ),
        _Section(
          'Tantangan & lencana',
          'trophy',
          0xFFF59F00,
          gameSummary(r, now),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ChallengesView(),
              SizedBox(height: 16),
              AchievementsView(),
            ],
          ),
        ),
      ],
      _Section(
        'Reimburse',
        'receipt',
        0xFF7048E8,
        reimb > 0
            ? '${m.tight(reimb)} menunggu diganti'
            : 'Tidak ada yang menunggu',
        const ReimburseView(),
        live: reimb > 0,
      ),
    ];
  }
}

/// Tautan ke daftar lengkap, bila tidak semua gaji muat di bagian ini.
class _AllSalaries extends StatelessWidget {
  const _AllSalaries();
  @override
  Widget build(BuildContext context) => context.repo.salaries.length > 4
      ? LinkRow(
          child: LinkButton(
            'Lihat semua gaji',
            onPressed: () => openSalaries(context),
          ),
        )
      : const SizedBox.shrink();
}

/// Satu daftar bertanggal untuk semua yang harus dibayar.
class _ScheduleCard extends StatefulWidget {
  const _ScheduleCard(this.due);
  final List<DueItem> due;
  @override
  State<_ScheduleCard> createState() => _ScheduleCardState();
}

class _ScheduleCardState extends State<_ScheduleCard> {
  static const _first = 6;
  bool all = false;

  @override
  Widget build(BuildContext context) {
    final due = widget.due;
    final now = DateTime.now();
    // Yang lewat tempo tidak pernah terlipat.
    final late = due.where((d) => d.lateAt(now)).length;
    final n = late > _first ? late : _first;
    final fold = due.length > n + 1;
    return SectionCard(
      title: 'Jadwal uang',
      trailing: LinkButton(
        'Tambah',
        icon: PhB.plus,
        onPressed: () => showPanel(context, (_) => const RecurringEditor()),
      ),
      footer: LinkButton(
        'Tagihan & langganan',
        onPressed: () => openBills(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (due.isEmpty)
            const EmptyLine(
              icon: 'calcheck',
              text: 'Sewa, cicilan, dan tagihan akan berurutan di sini',
            ),
          for (final d in fold && !all ? due.take(n) : due) DueRow(d, now),
          if (fold)
            LinkRow(
              child: LinkButton(
                all ? 'Ringkas' : '${due.length - n} lainnya',
                onPressed: () => setState(() => all = !all),
              ),
            ),
        ],
      ),
    );
  }
}

class _Section {
  const _Section(
    this.title,
    this.icon,
    this.tone,
    this.summary,
    this.child, {
    this.progress,
    this.color,
    this.alert = false,
    this.live = false,
    this.onAdd,
  });

  /// Ada isinya untuk ditampilkan.
  final bool live;
  final String title, icon, summary;
  final int tone;
  final Widget child;
  final double? progress;
  final Color? color;

  /// Ringkasannya perlu perhatian.
  final bool alert;
  final VoidCallback? onAdd;
}

/// Baris ringkas yang membuka isinya di tempat.
class _FoldRow extends StatelessWidget {
  const _FoldRow(this.x, {required this.open, required this.onToggle});
  final _Section x;
  final bool open;
  final VoidCallback onToggle;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            borderRadius: context.look.small,
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  IconTile(icon: x.icon, color: x.tone, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          x.title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          x.summary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: x.alert ? c.expense : c.mute,
                          ),
                        ),
                        if (x.progress != null)
                          Reveal(
                            open: !open,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: ProgressBar(
                                value: x.progress!,
                                color: x.color ?? c.brand,
                                height: 6,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  FoldCaret(PhB.caretDown, open: open, color: c.mute),
                ],
              ),
            ),
          ),
        ),
        Reveal(
          open: open,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                x.child,
                if (x.onAdd != null) ...[
                  const SizedBox(height: 4),
                  LinkRow(
                    child: LinkButton(
                      'Tambah',
                      icon: PhB.plus,
                      onPressed: x.onAdd!,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
