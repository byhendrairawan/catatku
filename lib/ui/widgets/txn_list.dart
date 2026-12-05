import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../sheets/txn_editor.dart';
import 'common.dart';

class TxnTile extends StatelessWidget {
  const TxnTile(this.t, {super.key});
  final Txn t;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final cat = r.category(t.categoryId);
    final isTr = t.kind == TxKind.transfer;
    final name = isTr ? 'Transfer' : (cat?.name ?? 'Tanpa kategori');
    final sub = isTr
        ? '${r.account(t.accountId)?.name ?? '—'} → ${r.account(t.toAccountId)?.name ?? '—'}'
        : [r.account(t.accountId)?.name ?? '—', if (t.memo.isNotEmpty) t.memo].join(' · ');
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => openTxnEditor(context, existing: t),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(children: [
          IconTile(icon: isTr ? 'swap' : (cat?.icon ?? 'dots'), color: isTr ? 0xFFE3D3FB : (cat?.color ?? 0xFFE5E5E5), size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                if (t.bookmarked) const _Tag('★'),
                if (t.reimburse == 1) const _Tag('reimburse'),
                if (t.reimburse == 2) const _Tag('diganti'),
              ]),
              Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: context.c.mute)),
            ]),
          ),
          const SizedBox(width: 8),
          Text(isTr ? m(t.amount) : m(t.amount, sign: t.kind == TxKind.expense ? '-' : '+'),
              style: TextStyle(fontWeight: FontWeight.w900, color: kindColor(context, t.kind), fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(color: context.c.soft, borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: context.c.mute)),
      );
}

/// Daftar transaksi dikelompokkan per hari (terbaru di atas).
class TxnList extends StatelessWidget {
  const TxnList(this.list, {super.key, this.limit = 100000});
  final List<Txn> list;
  final int limit;
  @override
  Widget build(BuildContext context) {
    if (list.isEmpty) return const EmptyState(title: 'Belum ada catatan', subtitle: 'Catat pemasukan dan pengeluaran kapan saja');
    final m = moneyOf(context);
    final sorted = [...list]..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    final groups = <String, List<Txn>>{};
    for (final t in sorted.take(limit)) {
      groups.putIfAbsent(ymd(t.occurredAt), () => []).add(t);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final g in groups.entries) ...[
        Container(
          margin: const EdgeInsets.only(top: 10, bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: context.c.soft, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Expanded(child: Text(fday(parseYmd(g.key)), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: context.c.mute))),
            _dayTotal(context, m, g.value, TxKind.expense),
            const SizedBox(width: 6),
            _dayTotal(context, m, g.value, TxKind.income),
          ]),
        ),
        for (final t in g.value) TxnTile(t),
      ],
    ]);
  }

  Widget _dayTotal(BuildContext c, Money m, List<Txn> l, TxKind k) {
    final s = l.where((t) => t.kind == k).fold<int>(0, (a, t) => a + t.amount);
    if (s == 0) return const SizedBox.shrink();
    return Text(m(s, sign: k == TxKind.expense ? '-' : '+'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: kindColor(c, k)));
  }
}

/// Pita ringkasan di atas setiap tab (mirip header pada aplikasi referensi).
class SummaryBand extends StatelessWidget {
  const SummaryBand({super.key, required this.left, required this.right, required this.label1, required this.value1, required this.label2, required this.value2, this.sub, this.value1Color});
  final Widget left, right;
  final String label1, value1, label2, value2;
  final String? sub;
  final Color? value1Color;
  @override
  Widget build(BuildContext context) {
    final big = TextStyle(fontWeight: FontWeight.w900, fontSize: context.wide ? 34 : 24, height: 1.1);
    final lab = TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: context.c.mute);
    return Container(
      color: context.c.band,
      padding: EdgeInsets.fromLTRB(context.wide ? 32 : 16, 14, context.wide ? 32 : 16, 40),
      child: Stack(clipBehavior: Clip.none, children: [
        // gelembung dekoratif lembut
        Positioned(right: context.wide ? 160 : 70, top: -30, child: _Bubble(90, Colors.white.withValues(alpha: .25))),
        Positioned(right: context.wide ? 60 : -20, top: 30, child: _Bubble(54, Colors.white.withValues(alpha: .2))),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [left, const Spacer(), right]),
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label1, style: lab),
                  FittedBox(fit: BoxFit.scaleDown, child: Text(value1, style: big.copyWith(color: value1Color ?? context.c.expense))),
                  if (sub != null) Text(sub!, style: lab),
                ]),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label2, style: lab),
                  FittedBox(fit: BoxFit.scaleDown, child: Text(value2, style: big)),
                ]),
              ),
            ]),
          ),
        ]),
        Positioned(right: context.wide ? 24 : 0, bottom: -44, child: Mascot(size: context.wide ? 120 : 76)),
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.size, this.color);
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => IgnorePointer(child: Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle)));
}

class Chip2 extends StatelessWidget {
  const Chip2({super.key, required this.icon, required this.color, required this.label, this.onTap});
  final String icon;
  final int color;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: context.c.surface,
        elevation: 0,
        shadowColor: Colors.black12,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              IconTile(icon: icon, color: color, size: 34),
              const SizedBox(width: 8),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 120), child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, height: 1.15))),
            ]),
          ),
        ),
      );
}

/// Pemilih buku besar (Semua buku / tiap buku / Kelola).
class BookChip extends StatelessWidget {
  const BookChip({super.key, required this.onManage});
  final VoidCallback onManage;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final b = r.book(r.settings.selectedBookId);
    return MenuAnchor(
      builder: (ctx, ctl, _) => Chip2(icon: b?.icon ?? 'layers', color: b?.color ?? 0xFFFFD9A8, label: b?.name ?? 'Semua buku', onTap: () => ctl.isOpen ? ctl.close() : ctl.open()),
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.layers_rounded),
          trailingIcon: b == null ? const Icon(Icons.check_rounded) : null,
          onPressed: () {
            r.settings.selectedBookId = null;
            r.saveSettings();
          },
          child: const Text('Semua buku'),
        ),
        for (final x in r.activeBooks)
          MenuItemButton(
            leadingIcon: IconTile(icon: x.icon, color: x.color, size: 28),
            trailingIcon: b?.id == x.id ? const Icon(Icons.check_rounded) : null,
            onPressed: () {
              r.settings.selectedBookId = x.id;
              r.saveSettings();
            },
            child: Text(x.name),
          ),
        MenuItemButton(leadingIcon: const Icon(Icons.settings_rounded), onPressed: onManage, child: const Text('Kelola buku')),
      ],
    );
  }
}
