import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../sheets/vehicles.dart';
import '../widgets/common.dart';
import '../widgets/grid.dart';
import '../widgets/painting.dart';

/// Angka kecil di sebelah kotak "Perlu diurus".
typedef MosaicStat = ({String label, String value, String icon, int color});

/// Jarak antar kotak Beranda.
const mosaicGap = 12.0;

/// Mozaik di atas Beranda: sampul, yang paling mendesak, dan dua angka kunci
/// terlihat bersama tanpa menggulir. Di layar lebar semuanya sebaris.
class HomeMosaic extends StatefulWidget {
  const HomeMosaic({
    super.key,
    required this.hero,
    required this.stats,
    this.showDue = true,
    this.quick,
    this.week,
  });

  /// Tombol cepat dan belanja sepekan, ikut di sini hanya bila kisinya tiga
  /// kolom.
  final Widget? quick, week;
  final Widget hero;
  final List<MosaicStat> stats;

  /// Mengikuti pilihan "Perlu diurus" di Atur Beranda.
  final bool showDue;
  @override
  State<HomeMosaic> createState() => _HomeMosaicState();
}

class _HomeMosaicState extends State<HomeMosaic> {
  /// Hanya yang paling mendesak yang tampil sampai dibuka.
  bool all = false;

  @override
  Widget build(BuildContext context) {
    final due = widget.showDue ? urgentItems(context) : const <UrgentItem>[];
    final big = isBigText(context);
    // Huruf besar: kotak separuh lebar terlalu sempit, jadi daftar biasa.
    final open = due.isNotEmpty && ((all && due.length > 1) || big);
    final first = due.isEmpty || open ? null : due.first;
    final list = !open
        ? null
        : UrgentListCard(
            items: all ? due : due.take(1).toList(),
            onFold: all && due.length > 1
                ? () => setState(() => all = false)
                : null,
          );
    final more = due.length > 1 && !all
        ? _MoreTile(
            count: due.length - 1,
            onTap: () => setState(() => all = true),
          )
        : null;
    final stats = [for (final s in widget.stats) _StatTile(s)];

    if (context.twoCol && !big) {
      // Daftar pendek terbuka di tempat kotaknya; yang panjang di bawah.
      final cell = context.cols == 3 && due.length <= 5 ? list : null;
      return _stack([
        _wide(context, first, stats, more, cell),
        if (cell == null) ?list,
      ], gridGap);
    }
    return _stack([
      FadeIn(child: widget.hero),
      if (big) ...[
        ?list,
        ?more,
        ...stats,
      ] else if (first == null) ...[
        IntrinsicHeight(child: _row(stats)),
        ?list,
      ] else
        IntrinsicHeight(
          child: _row([
            _UrgentTile(first),
            _column([...stats, ?more]),
          ]),
        ),
    ]);
  }

  /// Layar lebar: kotaknya jatuh tepat di kolom kisi halaman, jadi segaris
  /// dengan kartu di bawahnya.
  Widget _wide(
    BuildContext context,
    UrgentItem? first,
    List<Widget> stats,
    _MoreTile? more,
    Widget? list,
  ) {
    final hero = FadeIn(child: widget.hero);
    if (context.cols == 2) {
      final side = CardGrid.column(even: true, children: [...stats, ?more]);
      return CardGrid.row(
        cols: 4,
        drop: coverRing,
        spans: first == null ? const [2, 2] : const [2, 1, 1],
        children: [hero, if (first != null) _UrgentTile(first), side],
      );
    }
    final middle = CardGrid.column(
      even: true,
      children: [
        CardGrid.row(cols: 2, spans: const [1, 1], children: stats),
        ?widget.quick,
      ],
    );
    final last = first != null
        ? _UrgentTile(
            first,
            more: more == null
                ? null
                : LinkButton('${more.count} lainnya', onPressed: more.onTap),
          )
        : list ?? widget.week;
    return CardGrid.row(
      cols: 3,
      drop: coverRing,
      spans: last == null ? const [2, 1] : const [1, 1, 1],
      children: [hero, middle, ?last],
    );
  }

  static Widget _stack(List<Widget> children, [double gap = mosaicGap]) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, x) in children.indexed) ...[
            if (i > 0) SizedBox(height: gap),
            x,
          ],
        ],
      );

  /// Dibagi rata setinggi kotak di sebelahnya.
  static Widget _column(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, x) in children.indexed) ...[
        if (i > 0) const SizedBox(height: mosaicGap),
        Expanded(child: x),
      ],
    ],
  );

  static Widget _row(List<Widget> children) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, x) in children.indexed) ...[
        if (i > 0) const SizedBox(width: mosaicGap),
        Expanded(child: x),
      ],
    ],
  );
}

/// Yang paling mendesak, dengan tombol Bayar bila bisa dibayar dari sini.
class _UrgentTile extends StatelessWidget {
  const _UrgentTile(this.item, {this.more});
  final UrgentItem item;

  /// Tombol "N lainnya" di pojok, bila tidak punya kotak sendiri.
  final Widget? more;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fill = Color.lerp(c.surface, item.tone, c.dark ? .16 : .09)!;
    final status = item.status;
    return AppCard(
      color: fill,
      onTap: item.open,
      padding: EdgeInsets.all(context.cols == 3 ? 20 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              IconTile(icon: item.icon, color: item.color, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${status[0].toUpperCase()}${status.substring(1)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: readableOn(item.tone, fill, dark: c.dark),
                    fontSize: 13,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (more != null)
                // Tulisannya rata dengan tepi tombol di bawahnya.
                Transform.translate(
                  offset: const Offset(LinkButton.inset, 0),
                  child: more,
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.3,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (item.amount case final a?)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      a,
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        fontFeatures: moneyFeatures,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (item.pay case final pay?)
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: pay,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: Text('Bayar', semanticsLabel: 'Bayar ${item.title}'),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile(this.stat);
  final MosaicStat stat;
  @override
  Widget build(BuildContext context) {
    const pad = EdgeInsets.symmetric(horizontal: 12, vertical: 10);
    final c = context.c;
    return AppCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: context.look.card,
        child: CustomPaint(
          painter: cornerPainter(c, jewelOf(stat.color)),
          child: Padding(
            padding: pad,
            child: Align(
              alignment: Alignment.centerLeft,
              heightFactor: 1,
              child: _row(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context) => Row(
    children: [
      // Layar sangat sempit: angka lebih penting daripada ikonnya.
      if (MediaQuery.sizeOf(context).width >= 350) ...[
        IconTile(icon: stat.icon, color: stat.color, size: 34),
        const SizedBox(width: 10),
      ],
      Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              stat.label,
              maxLines: isBigText(context) ? 2 : 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: context.c.mute, fontSize: 12),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                stat.value,
                maxLines: 1,
                softWrap: false,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  fontFeatures: moneyFeatures,
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

/// Membuka daftar lengkap yang perlu diurus.
class _MoreTile extends StatelessWidget {
  const _MoreTile({required this.count, required this.onTap});
  final int count;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AppCard(
    color: context.c.brandSoft,
    onTap: onTap,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 28),
      child: Center(
        child: Text(
          '$count lainnya',
          semanticsLabel: '$count lainnya perlu diurus',
          style: TextStyle(
            color: context.c.brand,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
  );
}

/// Belanja pribadi 7 hari terakhir, hari ini paling kanan.
class WeekCard extends StatelessWidget {
  const WeekCard({super.key, required this.values, required this.labels});
  final List<int> values;
  final List<String> labels;
  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'Belanja 7 hari',
    child: Histogram(
      values: values,
      labels: labels,
      color: context.c.brand,
      highlight: values.length - 1,
      height: 84,
    ),
  );
}
