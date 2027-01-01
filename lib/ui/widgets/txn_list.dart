import 'guard.dart' show unlockBook;

import 'dart:math' as math;

import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/invest_ops.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/statement_ops.dart' show accountDelta;
import '../../domain/invest.dart' show fmtUnits;
import '../sheets/txn_detail.dart';
import '../sheets/txn_editor.dart';
import 'common.dart';

class TxnTile extends StatelessWidget {
  const TxnTile(
    this.t, {
    super.key,
    this.showDate = false,
    this.showTime = true,
    this.onTap,
    this.onLongPress,
    this.selected,
    this.wallet,
  });
  final Txn t;
  final bool showDate;

  /// Dilihat dari satu dompet: transfer ditampilkan sebagai uang masuk atau
  /// keluar dompet itu.
  final String? wallet;

  /// Pengganti aksi bawaan (membuka rincian).
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Mode pilih banyak: true/false menampilkan centang di ikon.
  final bool? selected;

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
        : (isTr ? transferName(t) : (cat?.name ?? 'Tanpa kategori'));
    String subOf({required bool tight}) => [
      // Di baris sempit status reimburse pindah ke keterangan supaya
      // label dan judul tidak sama-sama terpotong.
      if (tight && t.archived) 'Arsip',
      if (tight && t.reimburse == 1) 'Reimburse',
      if (tight && t.reimburse == 2) 'Diganti',
      if (t.reimburse == 1) ...[
        ?t.reimburseFrom,
        if (r.reimbursementsOf(t.id).isNotEmpty)
          'sisa ${m.tight(r.reimburseLeft(t))}',
      ],
      if (t.splits.isNotEmpty)
        'Split ${t.splits.length} kategori'
      else if (t.memo.isNotEmpty && !(isTr && transferName(t) == 'Transfer'))
        // Kata "Transfer" sudah terwakili ikon dan rutenya.
        isTr ? transferName(t) : (cat?.name ?? 'Tanpa kategori'),
      if (t.fxCurrency != null) '${t.fxCurrency} ${fmtUnits(t.fxAmount ?? 0)}',
      if (t.foreign)
        'oleh ${t.byName}'
      else
        isTr ? transferRoute(r, t) : (r.account(t.accountId)?.name ?? '—'),
    ].join(' · ');
    final side = wallet == null ? 0 : accountDelta(t, wallet!);
    final when = showDate
        ? fshort(t.occurredAt)
        : showTime
        ? ftime(t.occurredAt)
        : null;
    // Status dan mata uang asing butuh tempat: keterangannya boleh dua baris.
    final marked = t.archived || t.reimburse > 0 || t.fxCurrency != null;
    final tile = InkWell(
      borderRadius: context.look.small,
      onTap: onTap ?? () => openTxnDetail(context, t),
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: LayoutBuilder(
          builder: (context, box) {
            // Bertumpuk juga saat baris berbagi tempat dengan tombol lain.
            final big = isBigText(context) || box.maxWidth < 260;
            final tight = big || box.maxWidth < 480;
            final sub = subOf(tight: tight);
            final title = Row(
              children: [
                Flexible(
                  flex: 3,
                  child: Text(
                    name,
                    maxLines: big ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                ),
                if (t.bookmarked) _mark(PhF.star, context.c.gold),
                if (t.archived && !tight) _mark(PhR.archive, context.c.mute),
                if (t.hasPhoto) _mark(PhB.paperclip, context.c.mute),
                if (!tight && (t.reimburse == 1 || t.reimburse == 2))
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: t.reimburse == 1
                          ? Pill('Reimburse', color: context.c.gold)
                          : Pill('Diganti', color: context.c.income),
                    ),
                  ),
              ],
            );
            // Nominal besar: angka diperkecil, tidak terpotong.
            final amount = FittedBox(
              fit: BoxFit.scaleDown,
              alignment: big ? Alignment.centerLeft : Alignment.centerRight,
              child: Text(
                side != 0
                    ? m(side.abs(), sign: side < 0 ? '-' : '+')
                    : isTr
                    ? m(t.amount)
                    : m(t.amount, sign: t.kind == TxKind.expense ? '-' : '+'),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                  color: t.kind == TxKind.income || side > 0
                      ? context.c.income
                      : context.c.ink,
                  fontFeatures: moneyFeatures,
                ),
              ),
            );
            return Row(
              children: [
                if (selected ?? false)
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: context.c.brand,
                      borderRadius: context.look.small,
                    ),
                    child: Icon(PhB.check, size: 20, color: context.c.onBrand),
                  )
                else
                  IconTile(
                    icon: isTr
                        ? (t.investId == null ? 'swap' : 'invest')
                        : (cat?.icon ?? 'dots'),
                    color: isTr
                        ? (t.investId == null ? 0xFF6366F1 : 0xFF0CA678)
                        : (cat?.color ?? 0xFF94A3B8),
                    size: 40,
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Huruf besar: nominal turun ke baris sendiri supaya
                      // nama tidak terjepit.
                      if (big)
                        title
                      else
                        Row(
                          children: [
                            Expanded(child: title),
                            const SizedBox(width: 10),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: box.maxWidth * .42,
                              ),
                              child: amount,
                            ),
                          ],
                        ),
                      const SizedBox(height: 2),
                      // Keterangan memakai lebar penuh di bawah nominal.
                      // Jamnya selalu utuh; yang mengalah nama dompet.
                      DefaultTextStyle.merge(
                        style: TextStyle(fontSize: 13, color: context.c.mute),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Flexible(
                              child: Text(
                                sub,
                                maxLines: big || (tight && marked) ? 2 : 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (when != null) Text(' · $when', maxLines: 1),
                          ],
                        ),
                      ),
                      if (big) ...[const SizedBox(height: 2), amount],
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
    return selected == null ? tile : Semantics(selected: selected, child: tile);
  }

  static Widget _mark(IconData icon, Color color) => Padding(
    padding: const EdgeInsets.only(left: 6),
    child: Icon(icon, size: 13, color: color),
  );
}

/// Baris catatan yang bisa digeser di layar sentuh: ke kanan untuk mengubah, ke
/// kiri untuk menghapus. Aksi yang sama tetap ada di rincian catatannya.
class SwipeTxn extends StatelessWidget {
  const SwipeTxn(this.t, {super.key, required this.child});
  final Txn t;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final touch = switch (Theme.of(context).platform) {
      TargetPlatform.android || TargetPlatform.iOS => true,
      _ => false,
    };
    if (!touch || t.foreign) return child;
    final c = context.c;
    Widget back(String label, IconData icon, Color color, Alignment at) =>
        Container(
          alignment: at,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .14),
            borderRadius: context.look.small,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: onTint(context, color, .14),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        );
    return Dismissible(
      key: ValueKey('geser:${t.id}'),
      // Barisnya hilang karena datanya berubah, bukan karena digeser: catatan
      // yang dibatalkan hapusnya muncul lagi di tempatnya.
      confirmDismiss: (way) async {
        haptic(context);
        if (way == DismissDirection.startToEnd) {
          await openTxnEditor(context, existing: t);
        } else {
          await swipeDeleteTxn(context, t);
        }
        return false;
      },
      background: back('Ubah', PhR.pencilSimple, c.brand, Alignment.centerLeft),
      secondaryBackground: back(
        'Hapus',
        PhR.trash,
        c.expense,
        Alignment.centerRight,
      ),
      child: child,
    );
  }
}

/// Mencatat baris yang baru hilang atau baru muncul di antara dua gambar,
/// supaya yang dihapus melipat pelan dan yang ditambah membuka tempatnya.
/// Perubahan besar (mis. mengganti saringan) langsung ditampilkan.
class RowMoves {
  static const _most = 3;
  List<Txn>? _before;
  final _gone = <String, (int, Txn)>{};

  /// Baris yang sudah tidak ada datanya tetapi masih melipat.
  Set<String> get gone => _gone.keys.toSet();
  final fresh = <String>{};

  /// Daftar [now] ditambah baris yang masih melipat, di tempat semula.
  List<Txn> track(List<Txn> now, {required bool still}) {
    final old = _before;
    _before = now;
    if (still || old == null) {
      _gone.clear();
      return now;
    }
    // Daftar panjang dibandingkan isinya hanya bila panjangnya berubah sedikit.
    final by = (old.length - now.length).abs();
    if (by <= _most && (by > 0 || now.length <= 200)) {
      final has = {for (final t in now) t.id},
          had = {for (final t in old) t.id};
      final left = [
        for (final (i, t) in old.indexed)
          if (!has.contains(t.id)) (i, t),
      ];
      final came = [
        for (final id in has)
          if (!had.contains(id)) id,
      ];
      if (left.length <= _most && came.length <= _most) {
        for (final x in left) {
          _gone[x.$2.id] = x;
        }
        fresh.addAll(came);
      } else {
        _gone.clear();
      }
      _gone.removeWhere((id, _) => has.contains(id));
    } else if (by > 0) {
      _gone.clear();
    }
    if (_gone.isEmpty) return now;
    final all = [...now];
    for (final (i, t) in _gone.values.toList()..sort((a, b) => a.$1 - b.$1)) {
      all.insert(math.min(i, all.length), t);
    }
    return all;
  }

  void done(String id) => _gone.remove(id);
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
  final _moves = RowMoves();

  @override
  Widget build(BuildContext context) {
    final list = _moves.track(
      widget.list,
      still: MediaQuery.disableAnimationsOf(context),
    );
    final gone = _moves.gone;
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
    // Daftar dari Repository sudah urut terbaru dulu; mengurutkan ulang
    // puluhan ribu catatan di setiap gambar ulang membuat layar tersendat.
    final sorted = _newestFirst(list)
        ? list
        : ([...list]..sort((a, b) => b.occurredAt.compareTo(a.occurredAt)));
    final total = math.min(widget.limit + gone.length, sorted.length);
    final visible = sorted.take(math.min(shown + gone.length, total)).toList();
    final more = total - visible.length;
    final groups = <String, List<Txn>>{};
    for (final t in visible) {
      groups.putIfAbsent(ymd(t.occurredAt), () => []).add(t);
    }
    final order = {for (final (n, t) in visible.indexed) t.id: n};
    return LayoutBuilder(
      builder: (context, box) =>
          _build(context, m, r, c, groups, order, more, box.maxWidth, gone),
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
    Set<String> gone,
  ) {
    List<Txn> live(List<Txn> l) => [
      for (final t in l)
        if (!gone.contains(t.id)) t,
    ];
    final top = groups.entries
        .where((g) => live(g.value).isNotEmpty)
        .firstOrNull
        ?.key;
    // Di layar sempit kolom jam dilepas (jam pindah ke baris keterangan)
    // supaya judul transaksi tidak terpotong.
    final compact = width < 400;
    final timeW = compact ? 0.0 : 42.0;
    const railW = 20.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (gi, g) in groups.entries.indexed) ...[
          Reveal(
            key: ValueKey('hari:${g.key}'),
            open: live(g.value).isNotEmpty,
            appear: g.value.every((t) => _moves.fresh.contains(t.id)),
            child: AnimatedPadding(
              duration: Motion.of(context, Motion.base),
              curve: Motion.curve,
              padding: EdgeInsets.fromLTRB(
                0,
                gi == 0 || g.key == top ? 0 : 16,
                4,
                8,
              ),
              child: DayHeader(
                day: parseYmd(g.key),
                count: live(g.value).length,
                // Satu transaksi: totalnya sama dengan barisnya, tidak
                // diulang.
                totals: live(g.value).length > 1
                    ? _dayTotal(context, m, live(g.value))
                    : const SizedBox.shrink(),
              ),
            ),
          ),
          for (final (i, t) in g.value.indexed)
            Reveal(
              key: ValueKey(t.id),
              open: !gone.contains(t.id),
              appear: _moves.fresh.contains(t.id),
              onClosed: () => setState(() => _moves.done(t.id)),
              child: _stagger(
                context,
                order[t.id] ?? 0,
                still: _moves.fresh.contains(t.id),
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
                                fontSize: 12,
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
                        Expanded(
                          child: SwipeTxn(
                            t,
                            child: TxnTile(t, showTime: compact),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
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

  /// Baris muncul berurutan (hanya ~8 baris pertama yang diberi jeda agar
  /// daftar panjang tidak terasa lambat).
  Widget _stagger(
    BuildContext context,
    int n, {
    required bool still,
    required Widget child,
  }) {
    if (still || MediaQuery.disableAnimationsOf(context)) return child;
    return child
        .animate(delay: (math.min(n, 8) * 24).ms)
        .fadeIn(duration: 200.ms, curve: Curves.easeOut)
        .moveY(begin: 10, end: 0, duration: 320.ms, curve: Motion.curve);
  }

  Widget _dayTotal(BuildContext c, Money m, List<Txn> l) =>
      dayTotals(c, _sum(l, TxKind.income), _sum(l, TxKind.expense));
}

int _sum(List<Txn> l, TxKind k) =>
    l.fold(0, (a, t) => t.kind == k ? a + t.amount : a);

/// Total masuk dan keluar satu hari untuk [DayHeader].
Widget dayTotals(BuildContext c, int income, int expense) {
  final m = moneyOf(c);
  final st = TextStyle(
    fontWeight: FontWeight.w600,
    fontSize: 13,
    color: c.c.mute,
    fontFeatures: moneyFeatures,
  );
  return Column(
    crossAxisAlignment: isBigText(c)
        ? CrossAxisAlignment.start
        : CrossAxisAlignment.end,
    children: [
      if (income > 0)
        Text(
          m(income, sign: '+'),
          style: st.copyWith(color: c.c.income),
        ),
      if (expense > 0) Text(m(expense, sign: '-'), style: st),
    ],
  );
}

/// Kepala satu hari: kotak tanggal, nama hari, dan totalnya.
class DayHeader extends StatelessWidget {
  const DayHeader({
    super.key,
    required this.day,
    required this.count,
    required this.totals,
    this.onPage = false,
  });
  final DateTime day;
  final int count;
  final Widget totals;

  /// Dipasang langsung di latar halaman, bukan di dalam kartu.
  final bool onPage;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final big = isBigText(context);
    final now = DateTime.now();
    final isToday = ymd(day) == ymd(now);
    final rel = relDay(day);
    final title = rel.contains(',') ? hariPanjang[day.weekday - 1] : rel;
    return Row(
      children: [
        _DayLeaf(day: day, today: isToday, onPage: onPage),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
              Text(
                '$count transaksi${day.year != now.year ? ' · ${day.year}' : ''}',
                style: TextStyle(fontSize: 12, color: c.mute),
              ),
              if (big) totals,
            ],
          ),
        ),
        if (!big) totals,
      ],
    );
  }
}

/// Tanggal sebagai lembar kalender sobek: bulan di pita atas, angka di
/// bawah. Hari ini memakai pita warna merek.
class _DayLeaf extends StatelessWidget {
  const _DayLeaf({
    required this.day,
    required this.today,
    required this.onPage,
  });
  final DateTime day;
  final bool today, onPage;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      width: 44,
      height: 48,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: onPage || c.dark ? c.surface : c.bg,
        borderRadius: context.look.small,
        border: Border.all(color: today ? c.brand : c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 17,
            alignment: Alignment.center,
            color: today ? c.brand : c.brandSoft,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                bulan[day.month - 1],
                style: TextStyle(
                  fontSize: 12,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                  color: today ? c.onBrand : c.brand,
                ),
              ),
            ),
          ),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${day.day}',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: c.ink,
                  fontFeatures: moneyFeatures,
                ),
              ),
            ),
          ),
        ],
      ),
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
    final sel = r.book(r.settings.selectedBookId);
    // Buku berkunci yang belum dibuka tampil sebagai Semua buku.
    final b = sel != null && r.hiddenBooks.contains(sel.id) ? null : sel;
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
            onPressed: () async {
              if (x.locked && !r.unlockedBooks.contains(x.id)) {
                if (!await unlockBook(context, x)) return;
              }
              r.settings.selectedBookId = x.id;
              await r.saveSettings();
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(x.name),
                if (x.locked) ...[
                  const SizedBox(width: 6),
                  Icon(PhB.lockKey, size: 14, color: context.c.mute),
                ],
              ],
            ),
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

bool _newestFirst(List<Txn> list) {
  for (var i = 1; i < list.length; i++) {
    if (list[i].occurredAt.isAfter(list[i - 1].occurredAt)) return false;
  }
  return true;
}
