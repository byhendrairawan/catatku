/// Cerita mingguan Cipi, kenangan, "worth it", celengan receh, dan surat untuk
/// diri sendiri. Hitungannya ada di domain/reflect.dart.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/reflect.dart';
import '../../platform/attach.dart' show receiptImage;
import '../widgets/common.dart';
import '../widgets/fx.dart';
import '../widgets/paper.dart';
import '../widgets/sum_row.dart';
import 'form_parts.dart' show choose, panelBody;
import 'txn_detail.dart' show TxnDetail;

/// Ajakan di Beranda dengan Cipi atau foto kecil di kirinya.
class Nudge extends StatelessWidget {
  const Nudge({
    super.key,
    required this.lead,
    required this.eyebrow,
    required this.title,
    this.line,
    this.onTap,
    this.onClose,
    this.actions = const [],
  });
  final Widget lead;
  final String eyebrow, title;
  final String? line;
  final VoidCallback? onTap, onClose;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AppCard(
      padding: EdgeInsets.fromLTRB(14, 12, onClose == null ? 14 : 4, 12),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              lead,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      eyebrow,
                      style: TextStyle(color: c.mute, fontSize: 13),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    if (line != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        line!,
                        style: TextStyle(color: c.mute, fontSize: 13),
                      ),
                    ],
                  ],
                ),
              ),
              if (onClose != null)
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: onClose,
                  icon: Icon(PhB.x, size: 16, color: c.mute),
                ),
            ],
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        ],
      ),
    );
  }
}

// ================================================================ cerita mingguan

Future<void> openWeekStory(BuildContext context, {int offset = 0}) =>
    showPanel(context, (_) => WeekStorySheet(offset: offset));

/// Null di luar akhir pekan, sudah ditutup, atau catatannya terlalu sedikit.
Widget? weekStoryBanner(BuildContext context, DateTime now) {
  final r = context.repo;
  final s = r.settings;
  final offset = storySeason(now, weekStart: s.weekStart);
  if (offset == null) return null;
  final x = r.memo(
    'story:$offset:${ymd(now)}',
    () => weekStory(r, offset, now),
  );
  final key = ymd(x.range.start);
  if (!x.ready || s.extra['story_hidden'] == key) return null;
  return Nudge(
    lead: const Mascot(mood: Mood.wave, size: 56),
    eyebrow: 'Cerita mingguan',
    title: weekHeadline(x),
    line: 'Ketuk untuk membacanya',
    onTap: () => openWeekStory(context, offset: offset),
    onClose: () {
      s.extra['story_hidden'] = key;
      r.saveSettings();
    },
  );
}

/// Kalimat pembuka Cipi.
String weekHeadline(WeekStory x) {
  final b = x.before;
  if (x.spent == 0) return 'Seminggu tanpa belanja sama sekali!';
  if (b != null && b > 0) {
    final d = ((x.spent - b) / b * 100).round();
    if (d <= -5) return 'Belanjamu turun ${-d}% dari minggu sebelumnya';
    if (d >= 5 && d <= 300) return 'Belanjamu naik $d% dari minggu sebelumnya';
    if (d > 300) return 'Minggu ini jauh lebih ramai dari biasanya';
    return 'Belanjamu setenang minggu sebelumnya';
  }
  return x.days >= 7
      ? 'Tujuh hari penuh kamu mencatat'
      : 'Kamu mencatat di ${x.days} hari';
}

class WeekStorySheet extends StatefulWidget {
  const WeekStorySheet({super.key, this.offset = 0});
  final int offset;
  @override
  State<WeekStorySheet> createState() => _WeekStorySheetState();
}

class _WeekStorySheetState extends State<WeekStorySheet> {
  late int offset = widget.offset;

  String _advice(WeekStory x, String Function(int) m) {
    final b = x.before ?? 0;
    if (b > 0 && x.spent < b) {
      return 'Ada ${m(b - x.spent)} yang tidak jadi keluar. Mau disisihkan ke '
          'target tabungan?';
    }
    if (x.named && x.spent > 0 && x.topAmount * 2 > x.spent) {
      return 'Lebih dari separuhnya untuk ${x.top}. Kalau mau hemat, mulai '
          'dari situ.';
    }
    return x.days >= 5
        ? 'Catatanmu rapi. Teruskan ya.'
        : 'Minggu depan coba catat lebih sering, supaya ceritanya lengkap.';
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    final now = DateTime.now();
    final x = weekStory(r, offset, now);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Cerita mingguan', subtitle: 'Diceritakan oleh Cipi'),
        panelBody([
          Row(
            children: [
              IconButton(
                tooltip: 'Minggu sebelumnya',
                icon: const Icon(PhB.caretLeft, size: 18),
                onPressed: () => setState(() => offset--),
              ),
              Expanded(
                child: Text(
                  '${fshort(x.range.start)} sampai ${fshort(x.range.end)}',
                  textAlign: TextAlign.center,
                  style: context.heading,
                ),
              ),
              IconButton(
                tooltip: 'Minggu berikutnya',
                icon: const Icon(PhB.caretRight, size: 18),
                onPressed: offset >= 0 ? null : () => setState(() => offset++),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Ganti minggu: ceritanya berganti pelan di tempat yang sama.
          SwapView(
            id: offset,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!x.ready)
                  const EmptyState(
                    icon: 'cal',
                    mood: Mood.sleep,
                    title: 'Belum ada ceritanya',
                    subtitle: 'Cipi butuh minimal 3 catatan dalam seminggu',
                  )
                else ...[
                  Center(
                    child: Mascot(
                      mood: x.spent <= (x.before ?? x.spent)
                          ? Mood.celebrate
                          : Mood.think,
                      size: 110,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    weekHeadline(x),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 18),
                  Histogram(
                    values: x.daily,
                    labels: [
                      for (var i = 0; i < 7; i++)
                        hariPendek[(x.range.start.weekday - 1 + i) % 7],
                    ],
                    color: c.brand,
                    height: 84,
                  ),
                  const SizedBox(height: 18),
                  SumRow('Belanja', m(x.spent)),
                  if (x.before != null)
                    SumRow('Minggu sebelumnya', m(x.before!)),
                  if (x.income > 0) SumRow('Pemasukan', m(x.income)),
                  if (x.top != null) SumRow('Paling banyak', x.top!),
                  if (x.biggest case final t?)
                    SumRow(
                      'Terbesar',
                      '${t.memo.isEmpty ? r.category(t.categoryId)?.name ?? 'Belanja' : t.memo}, '
                          '${m.tight(t.amount)}',
                    ),
                  SumRow('Hari mencatat', '${x.days} dari 7'),
                  if (x.free > 0) SumRow('Hari tanpa belanja', '${x.free}'),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: c.brandSoft,
                      borderRadius: context.look.small,
                    ),
                    child: Text(
                      _advice(x, m.tight),
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ]),
      ],
    );
  }
}

// ================================================================ worth it

/// Menanyakan satu belanja besar beberapa hari setelahnya.
Widget? worthBanner(BuildContext context, DateTime now) {
  final r = context.repo;
  final s = r.settings;
  // Paling banyak satu pertanyaan sehari.
  if (s.extra['worth_day'] == ymd(now)) return null;
  final t = r.memo('worth:${ymd(now)}', () => (askWorth(r, now),)).$1;
  if (t == null) return null;
  final m = moneyOf(context);
  final name = t.memo.isNotEmpty
      ? t.memo
      : r.category(t.categoryId)?.name ?? 'Belanja';
  Future<void> answer(Worth w) => once('worth:${t.id}', () async {
    final live = r.txn(t.id);
    if (live == null || live.deleted) return;
    live.extra['worth'] = w.id;
    s.extra['worth_day'] = ymd(now);
    await r.saveSettings();
    await r.upsert(live);
    if (context.mounted && w != Worth.skip) {
      toast(
        context,
        w == Worth.yes
            ? 'Senang mendengarnya!'
            : 'Dicatat. Rekapnya ada di Level belanja.',
      );
    }
  });
  return Nudge(
    lead: const Mascot(mood: Mood.think, size: 56),
    eyebrow: '${m(t.amount)}, ${fshort(t.occurredAt)}',
    title: '$name, puas dengan belanja ini?',
    onTap: () => showPanel(context, (_) => TxnDetail(id: t.id)),
    actions: [
      OutlinedButton(
        onPressed: () => answer(Worth.yes),
        child: const Text('Puas'),
      ),
      OutlinedButton(
        onPressed: () => answer(Worth.no),
        child: const Text('Menyesal'),
      ),
      TextButton(
        onPressed: () => answer(Worth.skip),
        child: const Text('Lewati'),
      ),
    ],
  );
}

// ================================================================ kenangan

Widget? memoryBanner(BuildContext context, DateTime now) {
  final r = context.repo;
  final s = r.settings;
  if (s.extra['memory_hidden'] == ymd(now) || s.extra['memory_off'] == true) {
    return null;
  }
  final x = r.memo('memory:${ymd(now)}', () => (memoryOf(r, now),)).$1;
  if (x == null) return null;
  final m = moneyOf(context);
  final t = x.txn;
  final cat = r.category(t.categoryId);
  return Nudge(
    lead: t.attachment == null
        ? IconTile(
            icon: cat?.icon ?? 'heart',
            color: cat?.color ?? 0xFFE64980,
            size: 52,
          )
        : ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 56,
              height: 56,
              child: receiptImage(t.attachment!),
            ),
          ),
    eyebrow: '${x.when} hari ini',
    title: t.memo.isEmpty ? cat?.name ?? 'Belanja' : t.memo,
    line: m(t.amount),
    onTap: () => showPanel(context, (_) => TxnDetail(id: t.id)),
    onClose: () {
      s.extra['memory_hidden'] = ymd(now);
      r.saveSettings();
    },
  );
}

// ================================================================ celengan receh

/// Celengan receh di rincian target.
class CoinJarCard extends StatelessWidget {
  const CoinJarCard(this.g, {super.key});
  final Goal g;

  Future<void> _set(BuildContext context) async {
    final r = context.repo;
    final m = moneyOf(context);
    final old = CoinJar.of(g);
    final v = await choose<int>(context, 'Bulatkan belanja ke', [
      for (final s in CoinJar.steps) (s, 'Kelipatan ${m.plain(s)}'),
      if (old != null) (0, 'Matikan celengan receh'),
    ], old?.to ?? -1);
    if (v == null || v == old?.to) return;
    final now = r.live(g);
    if (now.deleted) return;
    // Receh yang belum dipindahkan ikut terbawa saat kelipatannya diganti.
    final kept = CoinJar.of(now)?.waiting(r) ?? 0;
    v == 0
        ? now.extra.remove('receh')
        : CoinJar(to: v, since: DateTime.now()).saveTo(now);
    // Belanja hari ini yang sudah lewat tidak ikut dibulatkan.
    if (CoinJar.of(now) case final j?) {
      j
        ..taken = j.waiting(r) - kept
        ..saveTo(now);
    }
    await r.upsert(now);
  }

  Future<void> _move(BuildContext context) async {
    final r = context.repo;
    final m = moneyOf(context);
    final now = r.live(g);
    final j = CoinJar.of(now);
    if (j == null || now.deleted) return;
    final v = j.waiting(r);
    if (v <= 0) return;
    final account = now.deposits.reversed
        .map((d) => d.accountId)
        .where((id) => r.accounts.any((a) => a.id == id))
        .firstOrNull;
    final wasDone = now.done;
    j
      ..taken += v
      ..saveTo(now);
    now
      ..saved += v
      ..deposits.add(
        GoalDeposit(DateTime.now(), v, accountId: account ?? r.mainAccount?.id),
      );
    await r.upsert(now);
    if (!context.mounted) return;
    sfx(context, Sfx.coin);
    if (!wasDone && now.done) {
      showCelebration(
        context,
        'Target tercapai!',
        subtitle: '"${now.name}" sudah terkumpul penuh. Hebat!',
      );
    } else {
      toast(context, '${m(v)} receh masuk ke ${now.name}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    final j = CoinJar.of(g);
    if (j == null) {
      if (g.done) return const SizedBox.shrink();
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => once(context, () => _set(context)),
          icon: const Icon(PhB.plus, size: 18),
          label: const Text('Isi dari receh belanja'),
        ),
      );
    }
    final v = j.waiting(r);
    if (g.done && v == 0) return const SizedBox.shrink();
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Mascot(mood: Mood.coin, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${m(v)} receh terkumpul',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      'Selisih belanja ke kelipatan ${m.tight(j.to)}. '
                      'Pindahkan juga uang aslinya.',
                      style: TextStyle(color: c.mute, fontSize: 13),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Atur celengan receh',
                onPressed: () => once(context, () => _set(context)),
                icon: Icon(PhR.gearSix, size: 20, color: c.mute),
              ),
            ],
          ),
          if (v > 0)
            Padding(
              padding: const EdgeInsets.only(top: 10, right: 8),
              child: FilledButton.tonal(
                onPressed: () => once('receh:${g.id}', () => _move(context)),
                child: const Text('Masukkan ke target'),
              ),
            ),
        ],
      ),
    );
  }
}

// ================================================================ surat

/// Surat untuk diri sendiri: tersegel sampai targetnya tercapai.
class LetterCard extends StatelessWidget {
  const LetterCard(this.g, {super.key});
  final Goal g;
  @override
  Widget build(BuildContext context) {
    final text = '${g.extra['surat'] ?? ''}'.trim();
    if (text.isEmpty) return const SizedBox.shrink();
    final c = context.c;
    if (!g.done) {
      return Row(
        children: [
          ArtIcon('amplop', size: 26, color: c.brand),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Suratmu tersegel. Terbuka saat target ini tercapai.',
              style: TextStyle(color: c.mute, fontSize: 13),
            ),
          ),
        ],
      );
    }
    return CustomPaint(
      painter: PaperPainter(
        color: c.surface,
        shadow: const Color(0x1F101828),
        line: c.dark ? c.line : null,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 26, 20, 26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Surat dari dirimu yang dulu',
              style: TextStyle(color: c.mute, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Text(text, style: const TextStyle(fontSize: 16, height: 1.5)),
          ],
        ),
      ),
    );
  }
}
