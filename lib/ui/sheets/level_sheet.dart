import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/reflect.dart';
import '../../domain/spend_level.dart';
import '../widgets/common.dart';
import '../widgets/level_badge.dart';
import '../widgets/sum_row.dart';
import 'compare_sheet.dart' show openCompare;
import 'form_parts.dart' show panelBody;

/// Level belanja: laporan sebulan, boros atau hemat, beserta julukannya.
Future<void> openSpendLevel(BuildContext c, {int offset = 0}) =>
    showPanel(c, (_) => LevelSheet(offset: offset));

SpendReport _report(Repository r, int offset, DateTime now) =>
    r.memo('level:$offset:${ymd(now)}', () => spendReport(r, offset, now));

String _month(SpendReport x) => bulanPanjang[x.range.start.month - 1];

/// Alasan levelnya dalam satu kalimat.
String _why(SpendReport x) {
  final part = fmtPercent(x.ratio).replaceAll(',0%', '%');
  if (x.basis == SpendBasis.average) {
    return 'Belanjamu $part dari rata-rata bulan sebelumnya';
  }
  return x.ratio > 1
      ? 'Belanjamu melebihi pemasukan, yaitu $part'
      : '$part pemasukan terpakai';
}

/// Laporan akhir bulan di Beranda. Null di luar musimnya, sudah ditutup, atau
/// catatannya belum cukup.
Widget? levelBanner(BuildContext context, DateTime now) {
  final r = context.repo;
  final s = r.settings;
  final offset = spendReportSeason(now, monthStart: s.monthStart);
  if (offset == null) return null;
  final x = _report(r, offset, now);
  final l = x.level;
  if (l == null || s.levelHidden == ymd(x.range.start)) return null;
  return LevelCard(
    icon: l.icon,
    color: l.color,
    step: l.step,
    steps: SpendLevel.values.length,
    eyebrow: 'Laporan ${_month(x)}: ${l.label.toLowerCase()}',
    title: l.nick,
    line: _why(x),
    onTap: () => openSpendLevel(context, offset: offset),
    onClose: () {
      s.levelHidden = ymd(x.range.start);
      r.saveSettings();
    },
  );
}

class LevelSheet extends StatefulWidget {
  const LevelSheet({super.key, this.offset = 0});

  /// Bulan yang dibuka pertama: 0 bulan ini, -1 bulan lalu.
  final int offset;
  @override
  State<LevelSheet> createState() => _LevelSheetState();
}

class _LevelSheetState extends State<LevelSheet> {
  late int offset = widget.offset;

  String _cheer(SpendLevel l) => switch (l) {
    SpendLevel.master =>
      'Luar biasa. Sisanya bisa ditabung atau diinvestasikan.',
    SpendLevel.saver => 'Mantap, uangmu terkendali.',
    SpendLevel.balanced => 'Cukup aman, tapi sisanya masih tipis.',
    SpendLevel.spender => 'Hampir semuanya terpakai. Coba rem jajan kecilnya.',
    SpendLevel.leaking => 'Uang keluar lebih banyak dari yang seharusnya.',
  };

  String _rangeText(SpendLevel l, SpendBasis b) {
    final lim = spendLimits(b);
    final of = b == SpendBasis.income ? 'pemasukan' : 'rata-rata';
    String p(double v) => '${(v * 100).round()}%';
    final i = 4 - l.index;
    if (i == 0) return 'Sampai ${p(lim[0])} $of';
    if (i == 4) return 'Di atas ${p(lim[3])} $of';
    return '${p(lim[i - 1])} sampai ${p(lim[i])} $of';
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();
    final x = _report(r, offset, now);
    final l = x.level;
    final month = '${_month(x)} ${x.range.start.year}';
    final saved = x.income - x.spent;
    final worth = worthSum(r, x.range);
    String cat(String? id) => r.category(id)?.name ?? 'Tanpa kategori';

    // Langkah berikutnya: sisa ruang untuk bulan yang berjalan, atau yang
    // perlu dikurangi untuk naik level.
    final up = x.toClimb, room = x.room;
    final next = l == null
        ? null
        : x.running && room != null
        ? 'Masih bisa belanja ${m.tight(room)} lagi sebelum turun ke '
              '${SpendLevel.values[l.index - 1].nick}.'
        : up != null
        ? 'Belanja ${m.tight(up)} lebih sedikit akan membawamu ke '
              '${SpendLevel.values[l.index + 1].nick}.'
        : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Level belanja',
          subtitle: 'Boros atau hemat, dilihat tiap bulan',
        ),
        panelBody([
          Row(
            children: [
              IconButton(
                tooltip: 'Bulan sebelumnya',
                icon: const Icon(PhB.caretLeft, size: 18),
                onPressed: () => setState(() => offset--),
              ),
              Expanded(
                child: Text(
                  month,
                  textAlign: TextAlign.center,
                  style: context.heading,
                ),
              ),
              IconButton(
                tooltip: 'Bulan berikutnya',
                icon: const Icon(PhB.caretRight, size: 18),
                onPressed: offset >= 0 ? null : () => setState(() => offset++),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (l == null)
            EmptyState(
              icon: 'medal',
              mood: Mood.think,
              title: 'Belum bisa dinilai',
              subtitle: x.count < minSpendNotes
                  ? 'Perlu minimal $minSpendNotes catatan belanja di $month, '
                        'sekarang baru ${x.count}'
                  : 'Catat pemasukan $month supaya ada patokannya',
            )
          else ...[
            Center(
              child: LevelBadge(
                icon: l.icon,
                color: l.color,
                step: l.step,
                steps: SpendLevel.values.length,
                size: 88,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l.nick,
              textAlign: TextAlign.center,
              style: text.headlineSmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Pill(l.label, color: toneOf(l.color, dark: c.dark)),
                if (x.running) const Pill('Sementara, bulan belum selesai'),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${_why(x)}. ${_cheer(l)}',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.mute),
            ),
            const SizedBox(height: 20),
            if (x.income > 0) SumRow('Pemasukan', m(x.income)),
            if (x.basis == SpendBasis.average)
              SumRow('Rata-rata belanja sebelumnya', m(x.base)),
            SumRow('Pengeluaran', m(x.spent)),
            if (x.income > 0)
              SumRow(
                saved < 0 ? 'Tekor' : 'Tersisa',
                m(saved.abs()),
                bold: true,
              ),
            if (worth.yes + worth.no > 0) ...[
              const SizedBox(height: 12),
              Text('Kata hatimu', style: text.titleSmall),
              const SizedBox(height: 4),
              SumRow('Belanja yang memuaskan', m(worth.yes)),
              SumRow('Belanja yang disesali', m(worth.no)),
            ],
            if (next != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: c.brandSoft,
                  borderRadius: context.look.small,
                ),
                child: Text(
                  next,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
            ],
            if (l == SpendLevel.leaking && x.basis == SpendBasis.income) ...[
              const SizedBox(height: 8),
              Text(
                'Ada pemasukan yang belum dicatat? Catat dulu supaya levelnya '
                'pas.',
                style: TextStyle(color: c.mute, fontSize: 13),
              ),
            ],
            if (x.top.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text('Paling banyak untuk', style: text.titleSmall),
              const SizedBox(height: 4),
              for (final (id, v) in x.top)
                SumRow(
                  cat(id),
                  '${m.tight(v)} (${(v / x.spent * 100).round()}%)',
                ),
            ],
            if (x.changes.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text(
                x.spent == x.prevSpent
                    ? 'Sama dengan bulan sebelumnya'
                    : '${x.spent > x.prevSpent ? 'Naik' : 'Turun'} '
                          '${m.tight((x.spent - x.prevSpent).abs())} dari bulan sebelumnya',
                style: text.titleSmall,
              ),
              const SizedBox(height: 4),
              for (final e in x.changes)
                SumRow(
                  cat(e.categoryId),
                  '${e.diff > 0 ? '+' : '−'}${m.tight(e.diff.abs())}',
                ),
              LinkRow(
                child: LinkButton(
                  'Bandingkan bulan',
                  onPressed: () => openCompare(context, offset: offset),
                ),
              ),
            ],
          ],
          const SizedBox(height: 24),
          Text('Enam bulan terakhir', style: text.titleSmall),
          const SizedBox(height: 12),
          _History(
            now: now,
            selected: offset,
            onPick: (o) => setState(() => offset = o),
          ),
          const SizedBox(height: 24),
          Text('Semua level', style: text.titleSmall),
          const SizedBox(height: 8),
          for (final v in SpendLevel.values.reversed)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: v == l
                  ? BoxDecoration(
                      color: c.brandSoft,
                      borderRadius: context.look.small,
                    )
                  : null,
              child: Row(
                children: [
                  IconTile(icon: v.icon, color: v.color, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          v.nick,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '${v.label}. ${_rangeText(v, x.basis)}',
                          style: TextStyle(color: c.mute, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Text(
            'Dihitung dari semua buku pribadi. Transfer, investasi, buku usaha, '
            'dan reimburse tidak ikut. Bulan tanpa pemasukan dibandingkan '
            'dengan rata-rata belanja bulan sebelumnya.',
            style: TextStyle(color: c.mute, fontSize: 13),
          ),
        ]),
      ],
    );
  }
}

/// Lencana enam bulan terakhir; ketuk untuk membuka bulannya.
class _History extends StatelessWidget {
  const _History({
    required this.now,
    required this.selected,
    required this.onPick,
  });
  final DateTime now;
  final int selected;
  final void Function(int) onPick;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final c = context.c;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var o = -5; o <= 0; o++)
          Expanded(
            child: Builder(
              builder: (context) {
                final x = _report(r, o, now);
                final l = x.level;
                return Semantics(
                  button: true,
                  selected: o == selected,
                  label: '${_month(x)}: ${l?.nick ?? 'belum bisa dinilai'}',
                  excludeSemantics: true,
                  child: Pressable(
                    onTap: () => onPick(o),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 56,
                          child: l == null
                              ? Align(
                                  alignment: Alignment.topCenter,
                                  child: Container(
                                    width: 40,
                                    height: 40,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: c.soft,
                                      borderRadius: context.look.small,
                                    ),
                                    child: Text(
                                      '-',
                                      style: TextStyle(color: c.mute),
                                    ),
                                  ),
                                )
                              : LevelBadge(
                                  icon: l.icon,
                                  color: l.color,
                                  step: l.step,
                                  steps: SpendLevel.values.length,
                                  size: 40,
                                ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            bulan[x.range.start.month - 1],
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 12,
                              color: o == selected ? c.ink : c.mute,
                              fontWeight: o == selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
