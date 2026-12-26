import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/compare.dart';
import '../widgets/common.dart';
import 'managers.dart' show panelBody;

/// Bandingkan bulan: kategori mana yang naik dan turun.
Future<void> openCompare(BuildContext c, {int offset = 0}) =>
    showPanel(c, (_) => CompareSheet(offset: offset));

class CompareSheet extends StatefulWidget {
  const CompareSheet({super.key, this.offset = 0});

  /// Bulan yang dibuka pertama: 0 bulan ini, -1 bulan lalu.
  final int offset;
  @override
  State<CompareSheet> createState() => _CompareSheetState();
}

class _CompareSheetState extends State<CompareSheet> {
  late int offset = widget.offset;
  CompareWith against = CompareWith.previous;
  TxKind kind = TxKind.expense;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    final x = compareMonths(r, offset, against, DateTime.now(), kind: kind);
    final spend = kind == TxKind.expense;
    final month =
        '${bulanPanjang[x.range.start.month - 1]} ${x.range.start.year}';
    final other = switch (against) {
      CompareWith.previous => 'bulan sebelumnya',
      CompareWith.average => 'rata-rata 3 bulan',
      CompareWith.lastYear => 'tahun lalu',
    };
    // Belanja naik atau pemasukan turun sama-sama perlu perhatian.
    Color tone(int d) => d == 0
        ? c.mute
        : (d > 0) == spend
        ? c.expense
        : c.income;
    final top = [x.now, x.before, 1].reduce((a, b) => a > b ? a : b);
    Widget bar(String label, int v, Color color) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label, style: TextStyle(color: c.mute)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    m(v),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontFeatures: moneyFeatures,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ProgressBar(value: v / top, color: color, height: 10),
        ],
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Bandingkan bulan',
          subtitle: 'Kategori mana yang naik dan mana yang turun',
        ),
        panelBody([
          Segmented<TxKind>(
            segments: const [
              ButtonSegment(value: TxKind.expense, label: Text('Pengeluaran')),
              ButtonSegment(value: TxKind.income, label: Text('Pemasukan')),
            ],
            selected: {kind},
            onSelectionChanged: (v) => setState(() => kind = v.first),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(
                tooltip: 'Bulan sebelumnya',
                onPressed: () => setState(() => offset--),
                icon: const Icon(PhB.caretLeft, size: 18),
              ),
              Expanded(
                child: Text(
                  month,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              IconButton(
                tooltip: 'Bulan berikutnya',
                onPressed: offset >= 0 ? null : () => setState(() => offset++),
                icon: const Icon(PhB.caretRight, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Segmented<CompareWith>(
            segments: const [
              ButtonSegment(
                value: CompareWith.previous,
                label: Text('Sebelumnya'),
              ),
              ButtonSegment(
                value: CompareWith.average,
                label: Text('Rata-rata'),
              ),
              ButtonSegment(
                value: CompareWith.lastYear,
                label: Text('Tahun lalu'),
              ),
            ],
            selected: {against},
            onSelectionChanged: (v) => setState(() => against = v.first),
          ),
          if (!x.hasBefore)
            EmptyState(
              icon: 'chart',
              mood: Mood.think,
              title: 'Belum ada pembanding',
              subtitle: 'Belum ada catatan dari $other',
            )
          else ...[
            bar(month, x.now, c.brand),
            bar(
              '${other[0].toUpperCase()}${other.substring(1)}',
              x.before,
              c.faint,
            ),
            const SizedBox(height: 12),
            Text(
              x.diff == 0
                  ? 'Sama dengan $other.'
                  : '${x.diff > 0 ? 'Naik' : 'Turun'} ${m(x.diff.abs())} dari $other.',
              style: TextStyle(
                color: tone(x.diff),
                fontWeight: FontWeight.w600,
              ),
            ),
            if (x.days > 0)
              Text(
                'Bulan ini belum selesai, jadi keduanya dihitung ${x.days} hari pertama.',
                style: TextStyle(color: c.mute, fontSize: 13),
              ),
            const SizedBox(height: 8),
            for (final e in x.rows)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: IconTile(
                  icon: r.category(e.categoryId)?.icon ?? 'dots',
                  color: r.category(e.categoryId)?.color ?? 0xFF64748B,
                ),
                title: Text(
                  r.category(e.categoryId)?.name ?? 'Tanpa kategori',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  // Spasi tak terputus: "Rp" tidak terpisah dari angkanya.
                  '${m(e.now).replaceAll(' ', '\u00A0')}, sebelumnya '
                  '${m(e.before).replaceAll(' ', '\u00A0')}',
                ),
                trailing: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * .3,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      e.diff == 0
                          ? 'Tetap'
                          : '${e.diff > 0 ? '+' : '−'}${m(e.diff.abs())}',
                      style: TextStyle(
                        color: tone(e.diff),
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        fontFeatures: moneyFeatures,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ]),
      ],
    );
  }
}
