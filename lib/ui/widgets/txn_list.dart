import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../sheets/txn_detail.dart';
import '../sheets/txn_editor.dart';
import 'common.dart';

class TxnTile extends StatelessWidget {
  const TxnTile(this.t, {super.key, this.showDate = false});
  final Txn t;
  final bool showDate;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final cat = r.category(t.categoryId);
    final isTr = t.kind == TxKind.transfer;
    final name = t.memo.isNotEmpty
        ? t.memo
        : (isTr ? 'Transfer' : (cat?.name ?? 'Tanpa kategori'));
    final sub = [
      if (t.splits.isNotEmpty)
        'Split ${t.splits.length} kategori'
      else if (t.memo.isNotEmpty)
        isTr ? 'Transfer' : (cat?.name ?? 'Tanpa kategori'),
      if (t.fxCurrency != null) '${t.fxCurrency} ${t.fxAmount}',
      isTr
          ? '${r.account(t.accountId)?.name ?? '—'} → ${r.account(t.toAccountId)?.name ?? '—'}'
          : (r.account(t.accountId)?.name ?? '—'),
      showDate ? fshort(t.occurredAt) : ftime(t.occurredAt),
    ].join(' · ');
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => openTxnDetail(context, t),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
        child: Row(
          children: [
            IconTile(
              icon: isTr ? 'swap' : (cat?.icon ?? 'dots'),
              color: isTr ? 0xFF6366F1 : (cat?.color ?? 0xFF94A3B8),
              size: 44,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      if (t.bookmarked)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Icon(
                            PhF.star,
                            size: 13,
                            color: context.c.gold,
                          ),
                        ),
                      if (t.archived)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Icon(
                            PhR.archive,
                            size: 13,
                            color: context.c.mute,
                          ),
                        ),
                      if (t.attachment != null)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Icon(
                            PhB.paperclip,
                            size: 13,
                            color: context.c.mute,
                          ),
                        ),
                      if (t.reimburse == 1)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Pill('Reimburse', color: context.c.gold),
                        ),
                      if (t.reimburse == 2)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Pill('Diganti', color: context.c.income),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: context.c.mute,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              isTr
                  ? m(t.amount)
                  : m(t.amount, sign: t.kind == TxKind.expense ? '-' : '+'),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: t.kind == TxKind.income
                    ? context.c.income
                    : context.c.ink,
                fontFeatures: moneyFeatures,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Daftar transaksi dikelompokkan per hari (terbaru di atas).
class TxnList extends StatelessWidget {
  const TxnList(this.list, {super.key, this.limit = 100000});
  final List<Txn> list;
  final int limit;
  @override
  Widget build(BuildContext context) {
    if (list.isEmpty) {
      return EmptyState(
        icon: 'list',
        title: 'Belum ada catatan',
        subtitle: 'Catat pemasukan dan pengeluaran pertamamu',
        action: FilledButton.icon(
          onPressed: () => openTxnEditor(context),
          icon: const Icon(PhB.plus, size: 18),
          label: const Text('Catat sekarang'),
        ),
      );
    }
    final m = moneyOf(context);
    final sorted = [...list]
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    final groups = <String, List<Txn>>{};
    for (final t in sorted.take(limit)) {
      groups.putIfAbsent(ymd(t.occurredAt), () => []).add(t);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (gi, g) in groups.entries.indexed) ...[
          Padding(
            padding: EdgeInsets.fromLTRB(4, gi == 0 ? 0 : 14, 4, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    relDay(parseYmd(g.key)),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: context.c.mute,
                      letterSpacing: .2,
                    ),
                  ),
                ),
                _dayTotal(context, m, g.value),
              ],
            ),
          ),
          for (final t in g.value) TxnTile(t),
        ],
      ],
    );
  }

  Widget _dayTotal(BuildContext c, Money m, List<Txn> l) {
    final e = l
        .where((t) => t.kind == TxKind.expense)
        .fold<int>(0, (a, t) => a + t.amount);
    final i = l
        .where((t) => t.kind == TxKind.income)
        .fold<int>(0, (a, t) => a + t.amount);
    final st = TextStyle(
      fontWeight: FontWeight.w600,
      fontSize: 12.5,
      color: c.c.mute,
      fontFeatures: moneyFeatures,
    );
    return Row(
      children: [
        if (i > 0)
          Text(
            m(i, sign: '+'),
            style: st.copyWith(color: c.c.income),
          ),
        if (i > 0 && e > 0) const SizedBox(width: 8),
        if (e > 0) Text(m(e, sign: '-'), style: st),
      ],
    );
  }
}

/// Pemilih buku (Semua buku / tiap buku / Kelola) dalam bentuk tombol kaca.
class BookChip extends StatelessWidget {
  const BookChip({super.key, required this.onManage});
  final VoidCallback onManage;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final b = r.book(r.settings.selectedBookId);
    return MenuAnchor(
      builder: (ctx, ctl, _) => GlassButton(
        icon: PhB.notebook,
        trailing: PhB.caretDown,
        label: b?.name ?? 'Semua buku',
        onTap: () => ctl.isOpen ? ctl.close() : ctl.open(),
      ),
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Glyph('layers', size: 20),
          trailingIcon: b == null
              ? Icon(PhB.check, size: 16, color: context.c.brand)
              : null,
          onPressed: () {
            r.settings.selectedBookId = null;
            r.saveSettings();
          },
          child: const Text('Semua buku'),
        ),
        for (final x in r.activeBooks)
          MenuItemButton(
            leadingIcon: IconTile(icon: x.icon, color: x.color, size: 28),
            trailingIcon: b?.id == x.id
                ? Icon(PhB.check, size: 16, color: context.c.brand)
                : null,
            onPressed: () {
              r.settings.selectedBookId = x.id;
              r.saveSettings();
            },
            child: Text(x.name),
          ),
        const Divider(height: 8),
        MenuItemButton(
          leadingIcon: const Glyph('gear', size: 20),
          onPressed: onManage,
          child: const Text('Kelola buku'),
        ),
      ],
    );
  }
}
