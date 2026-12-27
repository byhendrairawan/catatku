import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/game.dart';
import '../widgets/common.dart';
import '../widgets/fx.dart';
import 'managers.dart';
import 'plans.dart';

/// Kategori tantangan beserta subkategorinya.
Set<String>? challengeCats(Repository r, Challenge c) => c.categoryId == null
    ? null
    : {c.categoryId!, for (final s in r.childrenOf(c.categoryId)) s.id};

/// Transaksi yang dinilai tantangan: tanpa buku usaha, supaya belanja stok
/// atau penjualan toko tidak dihitung sebagai belanja/tabungan pribadi.
List<Txn> challengeTxns(Repository r) {
  final biz = {for (final b in r.businessBooks) b.id};
  return biz.isEmpty
      ? r.allTxns
      : r.allTxns.where((t) => !biz.contains(t.bookId)).toList();
}

ChallengeState challengeState(BuildContext context, Challenge c) {
  final r = context.repo;
  return evaluateChallenge(
    c,
    challengeTxns(r),
    DateTime.now(),
    money: moneyOf(context).call,
    categoryIds: challengeCats(r, c),
  );
}

Map<String, (int, int)> badgeProgressOf(Repository r) {
  final now = DateTime.now();
  return r.memo(
    'badges:${ymd(now)}',
    () => badgeProgress(
      txns: r.allTxns,
      goals: r.goals,
      debts: r.debts,
      challenges: r.challenges,
      now: now,
      challengeCats: (c) => challengeCats(r, c),
      challengeTxns: challengeTxns(r),
    ),
  );
}

/// Rangkaian hari mencatat (disimpan sampai data atau tanggal berubah).
Streak streakOf(Repository r) {
  final now = DateTime.now();
  return r.memo('streak:${ymd(now)}', () => recordStreak(r.allTxns, now));
}

// ================================================================ pencapaian

/// Kartu Pencapaian: rangkaian hari mencatat dan lencana.
class AchievementsView extends StatelessWidget {
  const AchievementsView({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final s = streakOf(r);
    final prog = badgeProgressOf(r);
    final got = badges.where((b) {
      final p = prog[b.id]!;
      return p.$1 >= p.$2;
    }).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Pencapaian',
          subtitle: '$got dari ${badges.length} lencana',
        ),
        const SizedBox(height: 8),
        StreakBanner(streak: s),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, box) {
            final cols = (box.maxWidth / 92).floor().clamp(3, 6);
            final w = (box.maxWidth - (cols - 1) * 8) / cols;
            return Wrap(
              spacing: 8,
              runSpacing: 10,
              children: [
                for (final b in badges)
                  SizedBox(width: w, child: BadgeTile(b, prog[b.id]!)),
              ],
            );
          },
        ),
      ],
    );
  }
}

class StreakBanner extends StatelessWidget {
  const StreakBanner({super.key, required this.streak});
  final Streak streak;
  @override
  Widget build(BuildContext context) {
    final s = streak;
    final on = s.current > 0;
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: on
              ? [const Color(0xFFFFA94D), const Color(0xFFF76707)]
              : [c.soft, c.soft],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: context.look.card,
      ),
      child: Row(
        children: [
          Icon(PhF.fire, size: 38, color: on ? Colors.white : c.faint),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  on ? '${s.current} hari berturut-turut' : 'Mulai rangkaianmu',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: on ? Colors.white : c.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  s.today
                      ? 'Hari ini sudah mencatat. Terbaikmu ${s.best} hari.'
                      : on
                      ? 'Catat satu transaksi hari ini supaya tidak putus.'
                      : 'Catat setiap hari untuk menyalakan api.',
                  style: TextStyle(
                    fontSize: 13,
                    color: on ? Colors.white.withValues(alpha: .92) : c.mute,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class BadgeTile extends StatelessWidget {
  const BadgeTile(this.b, this.p, {super.key});
  final BadgeDef b;
  final (int, int) p;
  @override
  Widget build(BuildContext context) {
    final got = p.$1 >= p.$2;
    return InkWell(
      borderRadius: context.look.small,
      onTap: () => showPanel(context, (_) => BadgeDetail(b, p)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            Opacity(
              opacity: got ? 1 : .35,
              child: IconTile(
                icon: b.icon,
                color: got ? b.color : 0xFF868E96,
                size: 46,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              b.title,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: got ? context.c.ink : context.c.faint,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BadgeDetail extends StatelessWidget {
  const BadgeDetail(this.b, this.p, {super.key});
  final BadgeDef b;
  final (int, int) p;
  @override
  Widget build(BuildContext context) {
    final got = p.$1 >= p.$2;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(b.title, subtitle: got ? 'Sudah didapat' : 'Belum didapat'),
        panelBody([
          Center(
            child: Opacity(
              opacity: got ? 1 : .4,
              child: IconTile(
                icon: b.icon,
                color: got ? b.color : 0xFF868E96,
                size: 72,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(b.desc, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          if (!got) ...[
            ProgressBar(
              value: p.$2 == 0 ? 0 : p.$1 / p.$2,
              color: Color(b.color),
            ),
            const SizedBox(height: 6),
            Text(
              '${p.$1.clamp(0, p.$2)} / ${p.$2}',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.c.mute, fontSize: 13),
            ),
          ],
        ]),
      ],
    );
  }
}

// ================================================================ tantangan

class ChallengesView extends StatelessWidget {
  const ChallengesView({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final now = DateTime.now();
    // Tampilkan yang berjalan, lalu yang selesai dalam 14 hari terakhir.
    final list = [
      for (final c in r.challenges)
        if (!now.isAfter(c.end.add(const Duration(days: 15)))) c,
    ];
    final states = {for (final c in list) c.id: challengeState(context, c)};
    list.sort((a, b) {
      int rank(Challenge c) =>
          states[c.id]!.status == ChallengeStatus.active ? 0 : 1;
      final k = rank(a).compareTo(rank(b));
      return k != 0 ? k : b.start.compareTo(a.start);
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Tantangan hemat',
          trailing: LinkButton(
            'Mulai',
            icon: PhB.plus,
            onPressed: () => openChallengePicker(context),
          ),
        ),
        if (list.isEmpty)
          const EmptyLine(
            icon: 'trophy',
            text: 'Coba yang kecil dulu, misalnya 3 hari tanpa belanja',
          ),
        for (final c in list) ChallengeRow(c, states[c.id]!),
      ],
    );
  }
}

/// Satu kalimat untuk tantangan dan lencana, dipakai di baris Rencana.
String gameSummary(Repository r, DateTime now) {
  final streak = streakOf(r).current;
  final prog = badgeProgressOf(r);
  final got = prog.values.where((p) => p.$1 >= p.$2).length;
  final running = r.challenges
      .where((c) => !now.isBefore(c.start) && !dayOf(now).isAfter(c.end))
      .length;
  return [
    if (running > 0) '$running tantangan berjalan',
    if (streak > 0) '$streak hari berturut-turut',
    '$got dari ${badges.length} lencana',
  ].take(2).join(', ');
}

ChallengeTemplate templateOf(Challenge c) => challengeTemplates.firstWhere(
  (t) =>
      t.kind == c.kind && (t.kind != ChallengeKind.nospend || t.days == c.days),
  orElse: () => challengeTemplates.firstWhere((t) => t.kind == c.kind),
);

(String, Color) statusLabel(BuildContext context, ChallengeState s) =>
    switch (s.status) {
      ChallengeStatus.active => ('Berjalan', context.c.brand),
      ChallengeStatus.won => ('Berhasil', context.c.income),
      ChallengeStatus.lost => ('Gagal', context.c.expense),
      ChallengeStatus.upcoming => ('Belum mulai', context.c.mute),
    };

class ChallengeRow extends StatelessWidget {
  const ChallengeRow(this.c, this.s, {super.key});
  final Challenge c;
  final ChallengeState s;
  @override
  Widget build(BuildContext context) {
    final t = templateOf(c);
    final (label, color) = statusLabel(context, s);
    return InkWell(
      borderRadius: context.look.small,
      onTap: () => showPanel(context, (_) => ChallengeDetail(c.id)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            IconTile(icon: t.icon, color: t.color, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          c.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Pill(label, color: color),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ProgressBar(
                    value: s.progress,
                    color: s.status == ChallengeStatus.lost
                        ? context.c.expense
                        : Color(t.color),
                    height: 6,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.status == ChallengeStatus.active
                        ? '${s.detail} · hari ${s.dayIndex} dari ${c.days}'
                        : s.detail,
                    style: TextStyle(color: context.c.mute, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ChallengeDetail extends StatelessWidget {
  const ChallengeDetail(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final c = r.byId(tChallenges, id) as Challenge?;
    if (c == null || c.deleted) return const SizedBox.shrink();
    final s = challengeState(context, c);
    final t = templateOf(c);
    final (label, color) = statusLabel(context, s);
    final cat = r.category(c.categoryId);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(c.title, subtitle: t.desc),
        panelBody([
          Row(
            children: [
              IconTile(icon: t.icon, color: t.color, size: 52),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Pill(label, color: color),
                    const SizedBox(height: 6),
                    Text(
                      '${fdate(c.start)} – ${fdate(c.end)}',
                      style: TextStyle(color: context.c.mute, fontSize: 13),
                    ),
                    if (cat != null)
                      Text(
                        'Kategori: ${cat.name}',
                        style: TextStyle(color: context.c.mute, fontSize: 13),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ProgressBar(value: s.progress, color: Color(t.color), height: 10),
          const SizedBox(height: 8),
          Text(s.detail, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 18),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: context.c.expense),
            onPressed: () async {
              c.deleted = true;
              await r.upsert(c);
              if (context.mounted) {
                Navigator.pop(context);
                toast(context, 'Tantangan dihapus');
              }
            },
            icon: const Icon(PhB.trash),
            label: Text(
              s.status == ChallengeStatus.active
                  ? 'Hentikan tantangan'
                  : 'Hapus',
            ),
          ),
        ]),
      ],
    );
  }
}

Future<void> openChallengePicker(BuildContext context) =>
    showPanel(context, (_) => const ChallengePicker());

class ChallengePicker extends StatelessWidget {
  const ChallengePicker({super.key});
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader(
        'Pilih tantangan',
        subtitle: 'Mulai hari ini, kemajuannya dihitung dari catatanmu',
      ),
      panelBody([
        for (final t in challengeTemplates)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 2),
            leading: IconTile(icon: t.icon, color: t.color, size: 42),
            title: Text(
              t.title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(t.desc),
            trailing: Icon(PhB.caretRight, size: 16, color: context.c.faint),
            onTap: () {
              Navigator.pop(context);
              showPanel(context, (_) => ChallengeSetup(t));
            },
          ),
      ]),
    ],
  );
}

class ChallengeSetup extends StatefulWidget {
  const ChallengeSetup(this.t, {super.key});
  final ChallengeTemplate t;
  @override
  State<ChallengeSetup> createState() => _ChallengeSetupState();
}

class _ChallengeSetupState extends State<ChallengeSetup> {
  late int days = widget.t.days;
  String? catId;
  final amount = TextEditingController();

  ChallengeKind get kind => widget.t.kind;

  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final r = context.repo;
    if (kind == ChallengeKind.catcap) {
      final roots = r.rootsOf(TxKind.expense);
      // Bawaan: kategori dengan belanja terbanyak 4 minggu terakhir.
      var best = -1;
      for (final c in roots) {
        final v = suggestCap(
          challengeTxns(r),
          {c.id, for (final s in r.childrenOf(c.id)) s.id},
          7,
          DateTime.now(),
        );
        if (v > best) {
          best = v;
          catId = c.id;
        }
      }
    }
    _suggest();
  }

  void _suggest() {
    final r = context.repo;
    final now = DateTime.now();
    final v = switch (kind) {
      ChallengeKind.catcap => suggestCap(
        challengeTxns(r),
        {?catId, for (final s in r.childrenOf(catId)) s.id},
        days,
        now,
      ),
      ChallengeKind.dailycap => suggestCap(challengeTxns(r), null, 1, now),
      ChallengeKind.save => () {
        // 10% dari pemasukan rata-rata per periode, minimal Rp100.000.
        final from = now.subtract(Duration(days: days * 3));
        final inc = challengeTxns(r)
            .where(
              (t) =>
                  t.kind == TxKind.income &&
                  t.personal &&
                  t.occurredAt.isAfter(from),
            )
            .fold<int>(0, (a, t) => a + t.amount);
        final v = (inc / 3 * .1 / 10000).round() * 10000;
        return v < 100000 ? 100000 : v;
      }(),
      ChallengeKind.nospend => 0,
    };
    amount.text = fmtInput(v);
  }

  String get title {
    // Judul ikut tersimpan, jadi nominalnya tidak boleh ikut disembunyikan.
    final m = moneyOf(context).plain;
    final a = parseAmount(amount.text);
    return switch (kind) {
      ChallengeKind.nospend => widget.t.title,
      ChallengeKind.catcap =>
        '${context.repo.category(catId)?.name ?? 'Kategori'} maks ${m(a)} · $days hari',
      ChallengeKind.dailycap => 'Belanja maks ${m(a)}/hari · $days hari',
      ChallengeKind.save => 'Sisihkan ${m(a)} dalam $days hari',
    };
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final hint = switch (kind) {
      ChallengeKind.catcap =>
        'Saran: 80% dari rata-rata belanjamu di kategori ini.',
      ChallengeKind.dailycap => 'Saran: 80% dari rata-rata belanja harianmu.',
      ChallengeKind.save => 'Pemasukan dikurangi pengeluaran selama tantangan.',
      ChallengeKind.nospend => widget.t.desc,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(widget.t.title, subtitle: 'Mulai hari ini'),
        panelBody([
          if (kind == ChallengeKind.catcap) ...[
            DropdownButtonFormField<String>(
              isExpanded: true,
              icon: const Icon(PhB.caretDown, size: 16),
              initialValue: catId,
              decoration: const InputDecoration(labelText: 'Kategori'),
              items: [
                for (final c in r.rootsOf(TxKind.expense))
                  DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              onChanged: (v) => setState(() {
                catId = v;
                _suggest();
              }),
            ),
            const SizedBox(height: 12),
          ],
          if (kind != ChallengeKind.nospend) ...[
            moneyField(context, amount, switch (kind) {
              ChallengeKind.save => 'Target disisihkan',
              ChallengeKind.dailycap => 'Batas per hari',
              _ => 'Batas belanja',
            }),
            const SizedBox(height: 6),
          ],
          Text(hint, style: TextStyle(color: context.c.mute, fontSize: 13)),
          if (kind != ChallengeKind.nospend) ...[
            const SizedBox(height: 14),
            Text('Lama', style: TextStyle(color: context.c.mute, fontSize: 13)),
            const SizedBox(height: 6),
            Segmented<int>(
              segments: const [
                ButtonSegment(value: 7, label: Text('7 hari')),
                ButtonSegment(value: 14, label: Text('14 hari')),
                ButtonSegment(value: 30, label: Text('30 hari')),
              ],
              selected: {days},
              onSelectionChanged: (v) => setState(() {
                days = v.first;
                if (kind != ChallengeKind.dailycap) _suggest();
              }),
            ),
          ],
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: () => once(context, () async {
              final a = parseAmount(amount.text);
              if (kind != ChallengeKind.nospend && a <= 0) {
                return toast(context, 'Isi jumlahnya dulu');
              }
              if (kind == ChallengeKind.catcap && catId == null) {
                return toast(context, 'Pilih kategori');
              }
              final now = DateTime.now();
              await r.upsert(
                Challenge(
                  id: newId(),
                  kind: kind,
                  title: title,
                  start: DateTime(now.year, now.month, now.day),
                  days: days,
                  amount: a,
                  target: widget.t.target,
                  categoryId: kind == ChallengeKind.catcap ? catId : null,
                )..since = now,
              );
              if (context.mounted) {
                Navigator.pop(context);
                toast(context, 'Tantangan dimulai. Semangat!');
              }
            }),
            icon: const Icon(PhB.flag),
            label: const Text('Mulai tantangan'),
          ),
        ]),
      ],
    );
  }
}

// ================================================================ perayaan

/// Merayakan lencana baru dan tantangan yang berhasil (sekali saja).
/// Pada pemakaian pertama, pencapaian lama dicatat diam-diam.
void checkAchievements(BuildContext context) {
  if (holdCelebrations > 0) return;
  final r = context.repo;
  final s = r.settings;
  final now = DateTime.now();
  final prog = badgeProgressOf(r);
  final earned = [
    for (final b in badges)
      if (prog[b.id]!.$1 >= prog[b.id]!.$2) b,
  ];
  final won = [
    for (final c in r.challenges)
      if (evaluateChallenge(
            c,
            challengeTxns(r),
            now,
            categoryIds: challengeCats(r, c),
          ).status ==
          ChallengeStatus.won)
        c,
  ];
  final seen = Map<String, dynamic>.from(s.extra['badges'] as Map? ?? {});
  final seenWon = List<String>.from(s.extra['wonChallenges'] as List? ?? []);
  final first = s.extra['badges'] == null;
  final newBadges = earned.where((b) => !seen.containsKey(b.id)).toList();
  final newWins = won.where((c) => !seenWon.contains(c.id)).toList();
  if (newBadges.isEmpty && newWins.isEmpty && !first) return;
  for (final b in newBadges) {
    seen[b.id] = ymd(now);
  }
  s.extra['badges'] = seen;
  s.extra['wonChallenges'] = [...seenWon, ...newWins.map((c) => c.id)];
  r.saveSettings();
  if (first) return;
  if (newWins.isNotEmpty) {
    showCelebration(
      context,
      'Tantangan berhasil!',
      subtitle: newWins.first.title,
    );
  } else if (newBadges.isNotEmpty) {
    showCelebration(
      context,
      'Lencana baru: ${newBadges.first.title}',
      subtitle: newBadges.first.desc,
    );
  }
}
