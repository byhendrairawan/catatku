import 'dart:math' as math;

import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../sheets/txn_detail.dart';
import '../sheets/txn_editor.dart';
import 'common.dart';

class TxnTile extends StatelessWidget {
  const TxnTile(
    this.t, {
    super.key,
    this.showDate = false,
    this.showTime = true,
  });
  final Txn t;
  final bool showDate;

  /// Di linimasa jam sudah tampil di kolom kiri.
  final bool showTime;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final cat = r.category(t.categoryId);
    final isTr = t.kind == TxKind.transfer;
    final name = t.memo.isNotEmpty
        ? t.memo
        : (isTr ? 'Transfer' : (cat?.name ?? 'Tanpa kategori'));
    String subOf({required bool tight}) => [
      // Di baris sempit status reimburse pindah ke keterangan supaya
      // label dan judul tidak sama-sama terpotong.
      if (tight && t.reimburse == 1) 'Reimburse',
      if (tight && t.reimburse == 2) 'Diganti',
      if (t.splits.isNotEmpty)
        'Split ${t.splits.length} kategori'
      else if (t.memo.isNotEmpty)
        isTr ? 'Transfer' : (cat?.name ?? 'Tanpa kategori'),
      if (t.fxCurrency != null) '${t.fxCurrency} ${t.fxAmount}',
      isTr
          ? '${r.account(t.accountId)?.name ?? '—'} → ${r.account(t.toAccountId)?.name ?? '—'}'
          : (r.account(t.accountId)?.name ?? '—'),
      if (showDate) fshort(t.occurredAt) else if (showTime) ftime(t.occurredAt),
    ].join(' · ');
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => openTxnDetail(context, t),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: LayoutBuilder(
          builder: (context, box) {
            final tight = box.maxWidth < 360;
            final sub = subOf(tight: tight);
            return Row(
              children: [
                IconTile(
                  icon: isTr ? 'swap' : (cat?.icon ?? 'dots'),
                  color: isTr ? 0xFF6366F1 : (cat?.color ?? 0xFF94A3B8),
                  size: 40,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            flex: 3,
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
                          if (t.reimburse == 1 && !tight)
                            Flexible(
                              child: Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: Pill('Reimburse', color: context.c.gold),
                              ),
                            ),
                          if (t.reimburse == 2 && !tight)
                            Flexible(
                              child: Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: Pill('Diganti', color: context.c.income),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: context.c.mute),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                // Nominal besar atau huruf besar: angka diperkecil, tidak terpotong.
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * .38),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      isTr
                          ? m(t.amount)
                          : m(
                              t.amount,
                              sign: t.kind == TxKind.expense ? '-' : '+',
                            ),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        color: t.kind == TxKind.income
                            ? context.c.income
                            : context.c.ink,
                        fontFeatures: moneyFeatures,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Daftar transaksi per hari dalam bentuk linimasa: kepala hari dengan
/// tanggal besar dan total, lalu jam di kiri, garis waktu, dan transaksi di kanan.
class TxnList extends StatefulWidget {
  const TxnList(this.list, {super.key, this.limit = 100000, this.page = 60});
  final List<Txn> list;

  /// Batas keras jumlah baris (mis. 25 di Beranda).
  final int limit;

  /// Jumlah baris per halaman; sisanya muncul lewat tombol "Tampilkan lagi"
  /// supaya daftar ribuan transaksi tidak dibangun sekaligus.
  final int page;

  @override
  State<TxnList> createState() => _TxnListState();
}

class _TxnListState extends State<TxnList> {
  late int shown = math.min(widget.limit, widget.page);

  @override
  Widget build(BuildContext context) {
    final list = widget.list;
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
    final r = context.repo;
    final c = context.c;
    final sorted = [...list]
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    final total = math.min(widget.limit, sorted.length);
    final visible = sorted.take(math.min(shown, total)).toList();
    final more = total - visible.length;
    final groups = <String, List<Txn>>{};
    for (final t in visible) {
      groups.putIfAbsent(ymd(t.occurredAt), () => []).add(t);
    }
    final order = {for (final (n, t) in visible.indexed) t.id: n};
    return LayoutBuilder(
      builder: (context, box) =>
          _build(context, m, r, c, groups, order, more, box.maxWidth),
    );
  }

  Widget _build(
    BuildContext context,
    Money m,
    Repository r,
    AppColors c,
    Map<String, List<Txn>> groups,
    Map<String, int> order,
    int more,
    double width,
  ) {
    // Di layar sempit kolom jam dilepas (jam pindah ke baris keterangan)
    // supaya judul transaksi tidak terpotong.
    final compact = width < 400;
    final timeW = compact ? 0.0 : 42.0;
    const railW = 20.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (gi, g) in groups.entries.indexed) ...[
          Padding(
            padding: EdgeInsets.fromLTRB(0, gi == 0 ? 0 : 16, 4, 8),
            child: _DayHeader(
              day: parseYmd(g.key),
              count: g.value.length,
              // Satu transaksi: totalnya sama dengan barisnya, tidak diulang.
              totals: g.value.length > 1
                  ? _dayTotal(context, m, g.value)
                  : const SizedBox.shrink(),
            ),
          ),
          for (final (i, t) in g.value.indexed)
            _stagger(
              context,
              order[t.id] ?? 0,
              key: ValueKey(t.id),
              child: Stack(
                children: [
                  // Garis waktu: separuh atas & bawah dari titik di tengah baris,
                  // mengikuti tinggi baris sebenarnya (catatan/tag bisa membuat
                  // baris lebih tinggi).
                  if (g.value.length > 1)
                    Positioned(
                      left: timeW + railW / 2 - 1,
                      top: 0,
                      bottom: 0,
                      width: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: i == 0
                                ? const SizedBox.shrink()
                                : ColoredBox(color: c.line),
                          ),
                          Expanded(
                            child: i == g.value.length - 1
                                ? const SizedBox.shrink()
                                : ColoredBox(color: c.line),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      if (!compact)
                        SizedBox(
                          width: timeW,
                          child: Text(
                            ftime(t.occurredAt),
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: c.faint,
                              fontFeatures: moneyFeatures,
                            ),
                          ),
                        ),
                      SizedBox(
                        width: railW,
                        child: Center(
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: c.surface,
                              shape: BoxShape.circle,
                              border: Border.all(
                                width: 2.5,
                                color: t.kind == TxKind.transfer
                                    ? toneOf(0xFF6366F1, dark: c.dark)
                                    : toneOf(
                                        r.category(t.categoryId)?.color ??
                                            0xFF94A3B8,
                                        dark: c.dark,
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(child: TxnTile(t, showTime: compact)),
                    ],
                  ),
                ],
              ),
            ),
        ],
        if (more > 0)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Center(
              child: OutlinedButton.icon(
                onPressed: () => setState(() => shown += widget.page * 2),
                icon: const Icon(PhB.caretDown, size: 16),
                label: Text('Tampilkan lagi ($more transaksi)'),
              ),
            ),
          ),
      ],
    );
  }

  /// Baris muncul berurutan (hanya ~12 baris pertama yang diberi jeda agar
  /// daftar panjang tidak terasa lambat).
  Widget _stagger(
    BuildContext context,
    int n, {
    required Key key,
    required Widget child,
  }) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return KeyedSubtree(key: key, child: child);
    }
    return child
        .animate(key: key, delay: (math.min(n, 12) * 35).ms)
        .fadeIn(duration: 260.ms)
        .slideX(
          begin: .05,
          end: 0,
          duration: 320.ms,
          curve: Curves.easeOutCubic,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (i > 0)
          Text(
            m(i, sign: '+'),
            style: st.copyWith(color: c.c.income),
          ),
        if (e > 0) Text(m(e, sign: '-'), style: st),
      ],
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({
    required this.day,
    required this.count,
    required this.totals,
  });
  final DateTime day;
  final int count;
  final Widget totals;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final now = DateTime.now();
    final isToday = ymd(day) == ymd(now);
    final rel = relDay(day);
    final title = rel.contains(',') ? hariPanjang[day.weekday - 1] : rel;
    return Row(
      children: [
        Container(
          width: 44,
          height: 46,
          decoration: BoxDecoration(
            color: isToday ? c.brand : c.soft,
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${day.day}',
                  style: TextStyle(
                    fontSize: 17,
                    height: 1.05,
                    fontWeight: FontWeight.w600,
                    color: isToday ? c.onBrand : c.ink,
                  ),
                ),
                Text(
                  bulan[day.month - 1],
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: isToday ? c.onBrand.withValues(alpha: .8) : c.mute,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14.5,
                ),
              ),
              Text(
                '$count transaksi${day.year != now.year ? ' · ${day.year}' : ''}',
                style: TextStyle(fontSize: 12, color: c.mute),
              ),
            ],
          ),
        ),
        totals,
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
