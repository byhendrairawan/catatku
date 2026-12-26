import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/asset.dart';
import '../sheets/asset_sheets.dart';
import '../sheets/extras.dart' show NetWorthCard;
import '../sheets/managers.dart' show AccountEditor;
import '../sheets/plans.dart' show DebtEditor, openDebts;
import '../sheets/tax_sheet.dart' show openTaxRecap;
import '../sheets/wealth_sheet.dart';
import '../widgets/common.dart';
import 'invest_screen.dart';

Future<void> openAssets(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const AssetsScreen()));

/// Neraca pribadi: semua yang dimiliki dan semua yang harus dibayar.
class AssetsScreen extends StatelessWidget {
  const AssetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    final now = DateTime.now();
    final n = netWorth(r, now);
    final value = {for (final a in r.assets) a: assetValue(a, now)};
    final held = [
      for (final a in r.assets)
        if (a.endedAt == null) a,
    ]..sort((a, b) => value[b]!.compareTo(value[a]!));
    final gone = [
      for (final a in r.assets)
        if (a.endedAt != null) a,
    ]..sort((a, b) => b.endedAt!.compareTo(a.endedAt!));
    final monthly = held.fold(0, (s, a) => s + monthlyChange(a, now));

    final hero = HeroCard(
      motif: Motif.megamendung,
      label: 'Kekayaan bersih',
      amount: n.net,
      stats: [
        HeroStat(
          label: 'Total aset',
          value: m(n.assets),
          icon: 'vault',
          color: 0xFF0CA678,
        ),
        HeroStat(
          label: 'Total liabilitas',
          value: m(n.debts),
          icon: 'card',
          color: 0xFFE5484D,
        ),
      ],
    );

    final kinds = <AssetKind, int>{};
    for (final a in held) {
      kinds.update(
        assetKindOf(a.kind),
        (v) => v + value[a]!,
        ifAbsent: () => value[a]!,
      );
    }
    final slices = [
      for (final e in kinds.entries)
        if (e.value > 0) Slice(e.key.label, e.value, e.key.color),
    ]..sort((a, b) => b.value.compareTo(a.value));

    final goods = SectionCard(
      title: 'Barang & properti',
      subtitle: held.isEmpty
          ? null
          : [m(n.goods), ?changeText(m, monthly)].join(', '),
      trailing: LinkButton(
        'Tambah',
        icon: PhB.plus,
        onPressed: () => openAssetEditor(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (held.isEmpty)
            const EmptyLine(
              icon: 'package',
              text: 'Catat HP, laptop, sepeda, motor, rumah, atau barang lain. Penyusutannya dihitung otomatis.',
            ),
          if (slices.length > 1) ...[
            StackedBar(slices: slices),
            const SizedBox(height: 12),
            Legend(slices: slices, max: 5),
            const SizedBox(height: 8),
          ],
          for (final a in held) _GoodsRow(a, value[a]!),
          if (gone.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text(
                'Sudah tidak dimiliki',
                style: TextStyle(
                  color: c.mute,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
            for (final a in gone) _GoodsRow(a, 0),
          ],
        ],
      ),
    );

    final others = SectionCard(
      title: 'Aset lain',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Row(
            icon: 'wallet',
            color: 0xFF0F5C4D,
            title: 'Uang di dompet',
            line: 'Tunai, bank, dan e-wallet',
            value: m(n.cash),
          ),
          _Row(
            icon: 'invest',
            color: 0xFF0CA678,
            title: 'Investasi',
            line: 'Emas, reksa dana, saham, deposito',
            value: m(n.invest),
            onTap: () => openInvestments(context),
          ),
          _Row(
            icon: 'handcoins',
            color: 0xFFF08C1E,
            title: 'Piutang',
            line: 'Uangmu yang dipinjam orang',
            value: m(n.lent),
            onTap: () => openDebts(context),
          ),
        ],
      ),
    );

    List<Widget> owed(bool long) {
      final list = n.liabilities.where((l) => l.long == long).toList();
      if (list.isEmpty) return const [];
      return [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(
            '${long ? 'Jangka panjang' : 'Jangka pendek'}, ${m(list.fold(0, (a, l) => a + l.value))}',
            style: TextStyle(
              color: c.mute,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ),
        for (final l in list)
          _Row(
            icon: l.icon,
            color: 0xFFE8590C,
            title: l.name,
            line: l.label,
            value: m(l.value),
            onTap: () => showPanel(
              context,
              (_) => l.debt != null
                  ? DebtEditor(existing: l.debt)
                  : AccountEditor(existing: l.account),
            ),
          ),
      ];
    }

    final debts = SectionCard(
      title: 'Liabilitas',
      subtitle: 'Yang masih harus kamu bayar',
      trailing: LinkButton(
        'Tambah',
        icon: PhB.plus,
        onPressed: () => showPanel(context, (_) => const DebtEditor()),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (n.liabilities.isEmpty)
            const EmptyLine(
              icon: 'handcoins',
              text: 'Tidak ada utang. Catat KPR, kredit kendaraan, atau pinjaman di sini.',
            ),
          ...owed(false),
          ...owed(true),
        ],
      ),
    );

    List<Widget> spaced(List<Widget> xs) => [
      for (final (i, x) in xs.indexed) ...[
        if (i > 0) const SizedBox(height: 16),
        x,
      ],
    ];
    Widget col(List<Widget> xs) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: spaced(xs),
    );
    final pad = context.wide ? 28.0 : 16.0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Aset & liabilitas'),
        actions: [
          TextButton(
            onPressed: () => openTaxRecap(context),
            child: const Text('Rekap SPT'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(pad, 8, pad, 32),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1144),
                child: context.twoCol
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: col([hero, goods, _HealthCard(n)])),
                          const SizedBox(width: 16),
                          Expanded(
                            child: col([
                              const WealthCard(),
                              others,
                              debts,
                              const NetWorthCard(),
                            ]),
                          ),
                        ],
                      )
                    : col([
                        hero,
                        const WealthCard(),
                        goods,
                        others,
                        debts,
                        _HealthCard(n),
                        const NetWorthCard(),
                      ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Seberapa aman neracanya, dan apa yang berubah sejak akhir tahun lalu.
class _HealthCard extends StatelessWidget {
  const _HealthCard(this.n);
  final NetWorth n;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    final now = DateTime.now();
    final close = DateTime(now.year - 1, 12, 31);
    // Tanpa catatan dari tahun lalu, saldonya belum bisa dibandingkan.
    final old = r.allTxns.any((t) => !dayOf(t.occurredAt).isAfter(close))
        ? r.memo('neraca:${ymd(now)}', () => (balanceAt(r, close, now),)).$1
        : null;
    if (n.assets == 0 && n.debts == 0) return const SizedBox.shrink();
    final soon = n.liabilities
        .where((l) => !l.long)
        .fold<int>(0, (a, l) => a + l.value);
    final share = n.assets > 0 ? n.debts / n.assets : null;

    Widget line(String label, String value, {String? note, Color? color}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label),
                    if (note != null)
                      Text(note, style: TextStyle(color: c.mute, fontSize: 13)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 168),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: color,
                      fontFeatures: moneyFeatures,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

    /// Liabilitas yang naik itu kabar buruk, jadi warnanya dibalik.
    Widget change(String label, int before, int after, {bool owed = false}) {
      final d = after - before;
      return line(
        label,
        d == 0 ? 'Tetap' : '${d > 0 ? '+' : '-'}${m(d.abs())}',
        color: d == 0
            ? c.mute
            : (d > 0) != owed
            ? c.income
            : c.spend,
      );
    }

    return SectionCard(
      title: 'Kesehatan neraca',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          line(
            'Utang dibanding aset',
            share == null ? 'Belum ada aset' : fmtPercent(share),
            note: share == null
                ? null
                : share <= .35
                ? 'Aman, masih di bawah 35%'
                : share <= .5
                ? 'Agak tinggi, usahakan di bawah 35%'
                : 'Tinggi, lebih dari separuh asetmu dari utang',
            color: share == null || share > .5 ? c.spend : null,
          ),
          if (soon > 0)
            line(
              'Uang untuk utang jangka pendek',
              n.cash >= soon ? 'Cukup' : 'Kurang ${m(soon - n.cash)}',
              note: '${m(n.cash)} di dompet, utangnya ${m(soon)}',
              color: n.cash >= soon ? null : c.spend,
            ),
          if (old != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text(
                'Sejak akhir ${close.year}',
                style: TextStyle(
                  color: c.mute,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
            change('Uang di dompet', old.cash, n.cash),
            change('Investasi', old.invest, n.invest),
            change('Piutang', old.lent, n.lent),
            change('Barang & properti', old.goods, n.goods),
            change('Liabilitas', old.debts, n.debts, owed: true),
          ],
        ],
      ),
    );
  }
}

/// Satu barang: nilai sekarang dan seberapa jauh turun dari harga beli.
class _GoodsRow extends StatelessWidget {
  const _GoodsRow(this.a, this.value);
  final OwnedAsset a;
  final int value;
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final k = assetKindOf(a.kind);
    final gone = a.endedAt != null;
    final diff = value - a.cost;
    return _Row(
      icon: k.icon,
      color: k.color,
      title: a.name,
      line: gone
          ? '${a.soldFor == null ? 'Dilepas' : 'Dijual'} ${fdate(a.endedAt!)}'
          : 'Beli ${m.short(a.cost)}, ${a.boughtAt.year}',
      value: gone ? (a.soldFor == null ? '' : m(a.soldFor!)) : m(value),
      note: gone || diff == 0
          ? null
          : '${diff < 0 ? 'turun' : 'naik'} ${fmtPercent(diff.abs() / a.cost)}',
      onTap: () => openAsset(context, a),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.color,
    required this.title,
    required this.line,
    required this.value,
    this.note,
    this.onTap,
  });
  final String icon, title, line, value;
  final String? note;
  final int color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final big = isBigText(context);
    final mute = TextStyle(color: context.c.mute, fontSize: 13);
    final figures = Column(
      crossAxisAlignment: big
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 15,
              fontFeatures: moneyFeatures,
            ),
          ),
        ),
        if (note != null) Text(note!, style: mute),
      ],
    );
    return InkWell(
      borderRadius: context.look.small,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            IconTile(icon: icon, color: color, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: big ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  Text(
                    line,
                    maxLines: big ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: mute,
                  ),
                  if (big) figures,
                ],
              ),
            ),
            if (!big) ...[
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 168),
                child: figures,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Pintu ke neraca di tab Dompet.
class AssetsCard extends StatelessWidget {
  const AssetsCard({super.key});
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final now = DateTime.now();
    final held = context.repo.assets.where((a) => ownedAt(a, now)).toList();
    return AppCard(
      padding: const EdgeInsets.all(16),
      onTap: () => openAssets(context),
      child: Row(
        children: [
          const IconTile(icon: 'home', color: 0xFF7048E8, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Aset & liabilitas',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  held.isEmpty
                      ? 'Catat HP, laptop, motor, rumah, dan penyusutannya'
                      : '${held.length} barang, ${m(belongings(held, now))}',
                  style: TextStyle(
                    color: context.c.mute,
                    fontSize: 13,
                    fontFeatures: moneyFeatures,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(PhB.caretRight, size: 16, color: context.c.faint),
        ],
      ),
    );
  }
}
