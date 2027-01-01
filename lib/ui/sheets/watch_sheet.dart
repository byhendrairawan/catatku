import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../domain/budget_forecast.dart';
import '../../domain/price_watch.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/calc.dart';
import '../../domain/spend_watch.dart';
import '../../domain/txn_filter.dart';
import '../screens/history_screen.dart' show openHistory;
import '../widgets/common.dart';
import '../widgets/sum_row.dart';
import 'budget_sheets.dart' show openBudgets;
import 'form_parts.dart' show panelBody;

/// Peringatan belanja: yang terlalu tinggi bulan ini dan batas tiap jenisnya.
Future<void> openWatch(BuildContext c) =>
    showPanel(c, (_) => const WatchSheet());

/// Peringatan yang belum ditutup di Beranda. Yang makin parah muncul lagi.
List<WatchItem> freshWarnings(BuildContext context, DateTime now) {
  final closed = context.repo.settings.watchClosed;
  return [
    for (final x in watchWarnings(context.repo, now))
      if (!closed.contains(x.key)) x,
  ];
}

/// Kartu di Beranda, hanya ada bila memang ada yang terlalu tinggi.
class WatchCard extends StatelessWidget {
  const WatchCard({super.key, required this.items});
  final List<WatchItem> items;

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final more = items.length - 2;
    return SectionCard(
      title: 'Peringatan belanja',
      trailing: LinkButton(
        'Tutup',
        onPressed: () {
          final r = context.repo;
          r.settings.watchClosed = [for (final x in items) x.key];
          r.saveSettings();
        },
      ),
      footer: LinkButton(
        more > 0 ? 'Lihat saran dan $more lainnya' : 'Lihat saran',
        onPressed: () => openWatch(context),
      ),
      child: Column(
        children: [
          for (final (i, x) in items.take(2).indexed) ...[
            if (i > 0) const SizedBox(height: 16),
            _Row(x, m),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.x, this.m, {this.below = const []});
  final WatchItem x;
  final Money m;
  final List<Widget> below;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      IconTile(icon: x.group.icon, color: x.group.color, size: 40),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              x.title,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
            ),
            const SizedBox(height: 2),
            Text(
              x.why(m.tight),
              style: TextStyle(
                color: context.c.mute,
                fontSize: 13,
                fontFeatures: moneyFeatures,
              ),
            ),
            ...below,
          ],
        ),
      ),
    ],
  );
}

class WatchSheet extends StatelessWidget {
  const WatchSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    final text = Theme.of(context).textTheme;
    final all = spendWatch(r, DateTime.now());
    final warn = [
      for (final x in all)
        if (x.warn) x,
    ];
    final rest = [
      for (final x in all)
        if (!x.warn) x,
    ];
    final income = all.first.income;
    final range = periodRange(
      PeriodType.month,
      0,
      DateTime.now(),
      monthStart: r.settings.monthStart,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Peringatan belanja',
          subtitle: 'Yang terlalu tinggi untuk pemasukanmu bulan ini',
        ),
        panelBody([
          if (income > 0)
            SumRow('Patokan pemasukan sebulan', m(income))
          else
            Text(
              'Pemasukanmu belum cukup tercatat, jadi belanja baru dibandingkan '
              'dengan kebiasaanmu. Catat gaji atau uang masuk supaya lebih pas.',
              style: TextStyle(color: c.mute),
            ),
          const SizedBox(height: 12),
          if (warn.isEmpty)
            const EmptyState(
              icon: 'leaf',
              title: 'Tidak ada yang berlebihan',
              subtitle: 'Kalau ada belanja yang terlalu tinggi, muncul di sini',
            ),
          for (final x in warn) ...[
            AppCard(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: _Row(
                x,
                m,
                below: [
                  const SizedBox(height: 8),
                  Text(
                    x.tip(m.tight),
                    style: const TextStyle(fontFeatures: moneyFeatures),
                  ),
                  // Digeser supaya tulisannya segaris dengan teks di atasnya.
                  Transform.translate(
                    offset: const Offset(-LinkButton.inset, 0),
                    child: Wrap(
                      children: [
                        if (x.categoryId case final id?)
                          LinkButton(
                            'Lihat catatannya',
                            onPressed: () => openHistory(
                              context,
                              filter: TxnFilter(
                                kind: TxKind.expense,
                                categoryId: id,
                                range: range,
                              ),
                            ),
                          ),
                        LinkButton(
                          'Ubah batas',
                          onPressed: () => openWatchLimit(context, x.group),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if ([
                for (final f in budgetForecasts(r, DateTime.now()))
                  if (f.tight) f,
              ]
              case final soon when soon.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Anggaran yang kemungkinan habis', style: text.titleSmall),
            const SizedBox(height: 4),
            Text(
              'Dari kecepatan belanjamu sejak awal periode.',
              style: TextStyle(color: c.mute, fontSize: 13),
            ),
            const SizedBox(height: 8),
            MenuCard(
              children: [
                for (final f in soon)
                  MenuRow(
                    icon: 'pie',
                    color: 0xFFD92D20,
                    title: f.budget.name,
                    line: f.spent >= f.cap
                        ? 'Sudah habis: ${m.tight(f.spent)} dari ${m.tight(f.cap)}'
                        : 'Kemungkinan habis ${fshort(f.runOut!)}, '
                              'sebelum ${fshort(f.end)}'
                              '${f.season > 1.15 ? '. Tahun lalu bulan ini juga lebih boros' : ''}',
                    onTap: () => openBudgets(context),
                  ),
              ],
            ),
          ],
          if (priceRises(r, DateTime.now()) case final up
              when up.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Harga barang naik', style: text.titleSmall),
            const SizedBox(height: 4),
            Text(
              'Dari barang di struk, dibanding harga biasanya sebelum bulan ini.',
              style: TextStyle(color: c.mute, fontSize: 13),
            ),
            const SizedBox(height: 8),
            MenuCard(
              children: [
                for (final x in up)
                  MenuRow(
                    icon: 'trend',
                    color: 0xFFE8590C,
                    title: x.name,
                    line:
                        'Naik ${x.percent}%: ${m.tight(x.now)}, biasanya '
                        '${m.tight(x.before)}',
                    onTap: () => openHistory(
                      context,
                      filter: TxnFilter(kind: TxKind.expense, query: x.name),
                    ),
                  ),
              ],
            ),
          ],
          if (rest.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Masih wajar', style: text.titleSmall),
            const SizedBox(height: 8),
            MenuCard(
              children: [
                for (final x in rest)
                  MenuRow(
                    icon: x.group.icon,
                    color: x.group.color,
                    title: x.group.label,
                    line: x.percent == 0
                        ? 'Tidak diawasi'
                        : x.spent == 0
                        ? 'Belum ada bulan ini, batas ${x.percent}%'
                        : income > 0
                        ? '${m.tight(x.spent)}, ${watchPercent(x.share)} dari '
                              'pemasukan, batas ${x.percent}%'
                        : m.tight(x.spent),
                    onTap: () => openWatchLimit(context, x.group),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Text(
            'Batas kos dan cicilan 30% adalah patokan umum. Batas lainnya saran '
            'awal, ketuk untuk menyesuaikan dengan keadaanmu. Belanja yang '
            'melonjak 1,5 kali dari kebiasaan juga diperingatkan. Buku usaha '
            'dan reimburse tidak ikut.',
            style: TextStyle(color: c.mute, fontSize: 13),
          ),
        ]),
      ],
    );
  }
}

Future<void> openWatchLimit(BuildContext c, WatchGroup g) =>
    showPanel(c, (_) => WatchLimitSheet(g));

/// Batas satu jenis belanja, langsung tersimpan saat dipilih.
class WatchLimitSheet extends StatelessWidget {
  const WatchLimitSheet(this.group, {super.key});
  final WatchGroup group;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final s = r.settings;
    final m = moneyOf(context);
    final c = context.c;
    final text = Theme.of(context).textTheme;
    final x = spendWatch(r, DateTime.now()).firstWhere((x) => x.group == group);
    Widget chip(String label, bool on, VoidCallback set) => ChoiceChip(
      label: Text(label),
      selected: on,
      showCheckmark: false,
      onSelected: (_) {
        set();
        r.saveSettings();
      },
    );
    void limit(int v) {
      final l = {...s.watchLimits};
      v == group.percent ? l.remove(group.name) : l[group.name] = v;
      s.watchLimits = l;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(group.label, subtitle: 'Kapan kamu mau diperingatkan'),
        panelBody([
          Text('Paling banyak dari pemasukan', style: text.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final v in const [3, 5, 10, 15, 20, 25, 30, 35, 40, 50])
                chip(
                  v == group.percent ? '$v% (saran)' : '$v%',
                  x.percent == v,
                  () => limit(v),
                ),
              chip('Jangan diawasi', x.percent == 0, () => limit(0)),
            ],
          ),
          if (x.income > 0 && x.percent > 0) ...[
            const SizedBox(height: 12),
            Text(
              'Sekitar ${m.tight(x.limit)} sebulan',
              style: TextStyle(color: c.mute, fontFeatures: moneyFeatures),
            ),
          ],
          if (group == WatchGroup.rent) ...[
            const SizedBox(height: 24),
            Text('Sekali bayar untuk', style: text.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (v, l) in const [
                  (0, 'Otomatis'),
                  (1, '1 bulan'),
                  (3, '3 bulan'),
                  (6, '6 bulan'),
                  (12, '1 tahun'),
                ])
                  chip(l, s.rentMonths == v, () => s.rentMonths = v),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Sewa yang dibayar sekaligus dibagi rata per bulan sebelum '
              'dibandingkan.',
              style: TextStyle(color: c.mute, fontSize: 13),
            ),
          ],
        ]),
      ],
    );
  }
}
