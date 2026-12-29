/// Tantangan berdua di buku bersama.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';

import '../../domain/duel.dart';
import '../../platform/sync.dart';
import '../widgets/common.dart';
import 'form_parts.dart' show choose, panelBody, parseAmount;
import 'input_parts.dart' show moneyField;

String _who(String name) => name.isEmpty ? 'Kamu' : name;

/// "Kamu unggul 4 hari", "Berhasil", dan seterusnya.
String duelLine(Duel d, DuelState s, String Function(int) m) {
  if (d.kind == DuelKind.hemat) {
    final left = d.amount - s.spent;
    if (left < 0) return 'Batasnya terlewati ${m(-left)}';
    return s.done
        ? 'Berhasil! Masih tersisa ${m(left)}'
        : 'Masih bisa belanja ${m(left)} bersama';
  }
  final w = s.winner;
  if (s.scores.first.$2 == 0) {
    return s.done ? 'Tidak ada yang mencatat' : 'Belum ada yang mencatat';
  }
  if (w == null) return s.done ? 'Seri! Sama-sama rajin' : 'Masih seri';
  return s.done ? '${_who(w)} menang!' : '${_who(w)} memimpin';
}

class DuelCard extends StatelessWidget {
  const DuelCard(this.bookId, {super.key});
  final String bookId;

  Future<void> _save(BuildContext context, Duel d) async {
    final r = context.repo;
    final b = r.book(bookId);
    if (b == null) return;
    final live = r.live(b);
    setDuel(live, d);
    await r.upsert(live);
    unawaited(SyncService.instance?.syncNow());
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final b = r.book(bookId);
    if (b?.share == null) return const SizedBox.shrink();
    final m = moneyOf(context);
    final c = context.c;
    final now = DateTime.now();
    final d = duelOf(b!, now);
    Future<void> start() => once(context, () async {
      final v = await showPanel<Duel>(context, (_) => const DuelSetup());
      if (v != null && context.mounted) await _save(context, v);
    });
    if (d == null) {
      return SectionCard(
        title: 'Tantangan bersama',
        child: Row(
          children: [
            const Mascot(mood: Mood.wave, size: 52),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Adu rajin mencatat, atau berhemat bareng selama seminggu.',
                style: TextStyle(color: c.mute, fontSize: 14),
              ),
            ),
            TextButton(onPressed: start, child: const Text('Mulai')),
          ],
        ),
      );
    }
    final s = duelState(r, b, d, now);
    final most = s.scores.fold(1, (a, e) => e.$2 > a ? e.$2 : a);
    return SectionCard(
      title: d.kind == DuelKind.rajin ? 'Adu rajin mencatat' : 'Hemat bareng',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Mascot(mood: s.done ? Mood.celebrate : Mood.happy, size: 52),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      duelLine(d, s, m.tight),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      s.done
                          ? 'Selesai ${fshort(d.end)}'
                          : s.day == 0
                          ? 'Mulai ${fshort(d.start)}'
                          : 'Hari ${s.day} dari ${d.days}, sampai '
                                '${fshort(d.end)}',
                      style: TextStyle(color: c.mute, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (d.kind == DuelKind.hemat) ...[
            ProgressBar(
              value: (s.spent / d.amount).clamp(0, 1).toDouble(),
              color: s.spent > d.amount ? c.expense : c.brand,
            ),
            const SizedBox(height: 6),
            Text(
              'Terpakai ${m.tight(s.spent)} dari ${m.tight(d.amount)}',
              style: TextStyle(color: c.mute, fontSize: 13),
            ),
          ] else
            for (final (who, n) in s.scores)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _who(who),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '$n hari',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ProgressBar(
                      value: n / most,
                      color: who.isEmpty ? c.brand : c.gold,
                      height: 6,
                    ),
                  ],
                ),
              ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: s.done
                  ? start
                  : () => once(context, () async {
                      final ok = await choose<bool>(
                        context,
                        'Hentikan tantangan untuk semua anggota?',
                        [(true, 'Hentikan'), (false, 'Lanjutkan')],
                        false,
                      );
                      if (ok != true || !context.mounted) return;
                      await _save(
                        context,
                        Duel(
                          kind: d.kind,
                          start: d.start,
                          days: d.days,
                          amount: d.amount,
                          at: DateTime.now().toUtc(),
                          off: true,
                        ),
                      );
                    }),
              child: Text(s.done ? 'Mulai lagi' : 'Hentikan'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Memilih jenis, lama, dan batas tantangan.
class DuelSetup extends StatefulWidget {
  const DuelSetup({super.key});
  @override
  State<DuelSetup> createState() => _DuelSetupState();
}

class _DuelSetupState extends State<DuelSetup> {
  DuelKind kind = DuelKind.rajin;
  int days = 7;
  final limit = TextEditingController();

  @override
  void initState() {
    super.initState();
    limit.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    limit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final amount = parseAmount(limit.text);
    final ok = kind == DuelKind.rajin || amount > 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Tantangan bersama'),
        panelBody([
          Segmented<DuelKind>(
            segments: const [
              ButtonSegment(value: DuelKind.rajin, label: Text('Adu rajin')),
              ButtonSegment(value: DuelKind.hemat, label: Text('Hemat bareng')),
            ],
            selected: {kind},
            onSelectionChanged: (v) => setState(() => kind = v.first),
          ),
          const SizedBox(height: 12),
          Text(
            kind == DuelKind.rajin
                ? 'Yang mencatat di buku ini pada hari terbanyak menang.'
                : 'Belanja semua anggota di buku ini dijaga di bawah batas.',
            style: TextStyle(color: context.c.mute, fontSize: 14),
          ),
          const SizedBox(height: 16),
          Segmented<int>(
            segments: [
              for (final n in const [7, 14, 30])
                ButtonSegment(value: n, label: Text('$n hari')),
            ],
            selected: {days},
            onSelectionChanged: (v) => setState(() => days = v.first),
          ),
          if (kind == DuelKind.hemat) ...[
            const SizedBox(height: 16),
            moneyField(context, limit, 'Batas belanja bersama'),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: !ok
                ? null
                : () => Navigator.pop(
                    context,
                    Duel(
                      kind: kind,
                      start: dayOf(DateTime.now()),
                      days: days,
                      amount: kind == DuelKind.hemat ? amount : 0,
                      at: DateTime.now().toUtc(),
                    ),
                  ),
            child: const Text('Mulai hari ini'),
          ),
        ]),
      ],
    );
  }
}
