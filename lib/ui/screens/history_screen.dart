import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/txn_links.dart';
import '../../domain/calc.dart';
import '../../domain/txn_filter.dart';
import '../sheets/guard_sheet.dart';
import '../sheets/txn_sheets.dart' show chooseAccount;
import '../sheets/form_parts.dart' show choose, panelBody, parseAmount;
import '../sheets/pickers.dart';
import '../sheets/input_parts.dart' show fmtInput, moneyField;
import '../sheets/trash_sheet.dart';
import '../widgets/common.dart';
import '../widgets/grid.dart';
import '../widgets/txn_list.dart';

/// Buka riwayat lengkap, langsung dengan saringan [filter] bila ada.
Future<void> openHistory(
  BuildContext context, {
  TxnFilter filter = const TxnFilter(),
  bool find = false,
}) =>
    pushScreen<void>(context, (_) => HistoryScreen(filter: filter, find: find));

/// Riwayat semua catatan: cari di semua waktu, saring, dan ubah atau hapus
/// banyak sekaligus. Barisnya dibangun saat terlihat, jadi puluhan ribu
/// catatan tetap lancar digulir.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    this.filter = const TxnFilter(),
    this.find = false,
  });
  final TxnFilter filter;

  /// Langsung siap mengetik di kolom cari.
  final bool find;
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

/// Isi daftar: kepala hari atau satu catatan beserta posisinya di kartu.
class _Day {
  _Day(this.date);
  final DateTime date;
  int count = 0, income = 0, expense = 0;
}

class _Row {
  const _Row(this.t, {required this.first, required this.last});
  final Txn t;
  final bool first, last;
}

class _HistoryScreenState extends State<HistoryScreen> {
  late TxnFilter f = widget.filter;
  late final search = TextEditingController(text: f.query);

  /// Daftar baru disaring setelah berhenti mengetik sejenak, supaya mengetik
  /// tetap lancar dengan ribuan catatan.
  Timer? _typing;
  final picked = <String>{};
  bool picking = false;

  @override
  void dispose() {
    _typing?.cancel();
    search.dispose();
    super.dispose();
  }

  void stopPicking() => setState(() {
    picking = false;
    picked.clear();
  });

  void toggle(Txn t) {
    if (t.foreign) {
      return toast(context, 'Catatan ini milik ${t.byName}');
    }
    haptic(context);
    setState(() {
      picking = true;
      if (!picked.remove(t.id)) picked.add(t.id);
    });
  }

  final _moves = RowMoves();

  static List<Object> _rows(List<Txn> list, Set<String> gone) {
    final out = <Object>[];
    _Day? day;
    for (var i = 0; i < list.length; i++) {
      final t = list[i], d = dayOf(t.occurredAt);
      final first = day == null || day.date != d;
      if (first) out.add(day = _Day(d));
      final last = i == list.length - 1 || dayOf(list[i + 1].occurredAt) != d;
      out.add(_Row(t, first: first, last: last));
      if (gone.contains(t.id)) continue;
      day.count++;
      if (t.kind == TxKind.income) day.income += t.amount;
      if (t.kind == TxKind.expense) day.expense += t.amount;
    }
    return out;
  }

  // -------------------------------------------------------------- saringan

  Future<void> _pickKind() async {
    final v = await choose<TxKind?>(context, 'Jenis catatan', const [
      (TxKind.expense, 'Pengeluaran'),
      (TxKind.income, 'Pemasukan'),
      (TxKind.transfer, 'Transfer'),
    ], f.kind);
    if (v != null && mounted) {
      // Kategori dari jenis lain tidak akan pernah cocok.
      final cat = context.repo.category(f.categoryId);
      setState(
        () => f = f.copyWith(
          kind: () => v,
          categoryId: cat == null || cat.kind == v ? null : () => null,
        ),
      );
    }
  }

  Future<void> _pickCategory() async {
    final c = await pickCategory(
      context,
      'Saring kategori',
      kind: f.kind == TxKind.transfer ? null : f.kind,
    );
    if (c != null && mounted) {
      setState(() => f = f.copyWith(categoryId: () => c.id));
    }
  }

  Future<void> _pickAccount() async {
    final a = await chooseAccount(
      context,
      'Saring dompet',
      context.repo.accounts,
    );
    if (a != null && mounted) {
      setState(() => f = f.copyWith(accountId: () => a.id));
    }
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final s = context.repo.settings;
    DateRange per(PeriodType p, int off) => periodRange(
      p,
      off,
      now,
      monthStart: s.monthStart,
      weekStart: s.weekStart,
    );
    final month = per(PeriodType.month, 0);
    final first = context.repo.txns.lastOrNull?.occurredAt.year ?? now.year;
    final v = await choose<Object?>(context, 'Rentang tanggal', [
      (month, 'Bulan ini'),
      (per(PeriodType.month, -1), 'Bulan lalu'),
      (
        DateRange(per(PeriodType.month, -2).start, month.end),
        '3 bulan terakhir',
      ),
      (per(PeriodType.year, 0), 'Tahun ini'),
      (per(PeriodType.year, -1), 'Tahun lalu'),
      // Langsung ke tahun yang jauh, tanpa menggulir ribuan catatan.
      for (var y = now.year - 2; y >= first && y > now.year - 30; y--)
        (DateRange(DateTime(y), DateTime(y, 12, 31)), 'Tahun $y'),
      ('custom', 'Pilih tanggal sendiri'),
    ], f.range);
    if (!mounted || v == null) return;
    if (v is DateRange) {
      setState(() => f = f.copyWith(range: () => v));
      return;
    }
    final p = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: f.range == null
          ? null
          : DateTimeRange(start: f.range!.start, end: f.range!.end),
    );
    if (p == null || !mounted) return;
    setState(
      () =>
          f = f.copyWith(range: () => DateRange(dayOf(p.start), dayOf(p.end))),
    );
  }

  Future<void> _pickAmount() async {
    final v = await showPanel<(int, int)>(
      context,
      maxWidth: 420,
      (_) => _AmountRange(min: f.min ?? 0, max: f.max ?? 0),
    );
    if (v == null || !mounted) return;
    // Terbalik (terkecil lebih besar dari terbesar) diluruskan.
    var (lo, hi) = v;
    if (hi > 0 && lo > hi) (lo, hi) = (hi, lo);
    setState(
      () => f = f.copyWith(
        min: () => lo > 0 ? lo : null,
        max: () => hi > 0 ? hi : null,
      ),
    );
  }

  String _rangeLabel(DateRange r) {
    final a = r.start, b = r.end;
    if (a == b) return fdate(a);
    return a.year == b.year
        ? '${fshort(a)} sampai ${fdate(b)}'
        : '${fdate(a)} sampai ${fdate(b)}';
  }

  String _amountLabel(Money m) => f.min != null && f.max != null
      ? '${m.short(f.min!)} sampai ${m.short(f.max!)}'
      : f.min != null
      ? 'Mulai ${m.short(f.min!)}'
      : 'Paling banyak ${m.short(f.max!)}';

  /// [wrap]: beberapa baris di panel kiri, bukan sebaris yang digulir.
  Widget _chips(Repository r, Money m, {bool wrap = false}) {
    Widget chip(
      String label,
      String? value,
      VoidCallback pick,
      VoidCallback x,
    ) {
      final on = value != null;
      return Padding(
        padding: EdgeInsets.only(right: wrap ? 0 : 8),
        child: InputChip(
          label: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Text(value ?? label, overflow: TextOverflow.ellipsis),
          ),
          selected: on,
          showCheckmark: false,
          onPressed: pick,
          onDeleted: on ? x : null,
          deleteIcon: const Icon(PhB.x, size: 14),
          deleteButtonTooltipMessage: 'Hapus saringan $label',
        ),
      );
    }

    final chips = [
      chip(
        'Jenis',
        switch (f.kind) {
          TxKind.expense => 'Pengeluaran',
          TxKind.income => 'Pemasukan',
          TxKind.transfer => 'Transfer',
          null => null,
        },
        _pickKind,
        () => setState(() => f = f.copyWith(kind: () => null)),
      ),
      chip(
        'Kategori',
        f.categoryId == null ? null : r.catLabel(f.categoryId),
        _pickCategory,
        () => setState(() => f = f.copyWith(categoryId: () => null)),
      ),
      chip(
        'Dompet',
        f.accountId == null
            ? null
            : (r.account(f.accountId)?.name ?? 'Dompet dihapus'),
        _pickAccount,
        () => setState(() => f = f.copyWith(accountId: () => null)),
      ),
      chip(
        'Tanggal',
        f.range == null ? null : _rangeLabel(f.range!),
        _pickRange,
        () => setState(() => f = f.copyWith(range: () => null)),
      ),
      chip(
        'Jumlah',
        f.min == null && f.max == null ? null : _amountLabel(m),
        _pickAmount,
        () => setState(() => f = f.copyWith(min: () => null, max: () => null)),
      ),
      if (f.active)
        TextButton(
          onPressed: () => setState(() => f = TxnFilter(query: f.query)),
          child: const Text('Reset'),
        ),
    ];
    if (wrap) return Wrap(spacing: 8, runSpacing: 8, children: chips);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: chips),
    );
  }

  // -------------------------------------------------------------- aksi massal

  void _done(Repository r, TxnSnapshot snap, String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          action: snap.isEmpty
              ? null
              : SnackBarAction(
                  label: 'Batalkan',
                  onPressed: () => restoreTxns(r, snap),
                ),
        ),
      );
    stopPicking();
  }

  /// Pesan hasil: berapa yang berubah dan berapa yang dilewati.
  String _msg(int changed, int total, String done, String skipped) {
    final skip = total - changed;
    if (changed == 0) return 'Tidak ada yang diubah. $skipped';
    return '$changed catatan $done${skip > 0 ? ', $skip dilewati' : ''}';
  }

  Future<void> _delete(List<Txn> sel) async {
    final r = context.repo;
    final linked = sel.any(
      (t) => t.reimburseOf != null || r.reimbursementsOf(t.id).isNotEmpty,
    );
    final ok = await showPop<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus ${sel.length} catatan?'),
        content: Text(
          'Catatan masuk ke Tempat sampah dan bisa dikembalikan selama 90 hari.'
          '${linked ? ' Pasangan reimburse-nya ikut disesuaikan.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ctx.c.expense),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    sfx(context, Sfx.pop);
    final snap = await deleteTxnsLinked(r, sel);
    if (mounted) _done(r, snap, '${sel.length} catatan dihapus');
  }

  Future<void> _category(List<Txn> sel) async {
    final r = context.repo;
    final kinds = {
      for (final t in sel)
        if (t.kind != TxKind.transfer) t.kind,
    };
    if (kinds.length != 1) {
      toast(
        context,
        kinds.isEmpty
            ? 'Transfer tidak punya kategori'
            : 'Pilih pengeluaran saja atau pemasukan saja',
      );
      return;
    }
    final c = await pickCategory(
      context,
      'Pindahkan ke kategori',
      kind: kinds.first,
    );
    if (c == null || !mounted) return;
    final snap = await editTxns(r, sel, (t) => setCategory(t, c.kind, c.id));
    if (!mounted) return;
    _done(
      r,
      snap,
      _msg(
        snap.length,
        sel.length,
        'dipindah ke ${c.name}',
        'Transfer dan catatan split dilewati.',
      ),
    );
  }

  Future<void> _account(List<Txn> sel) async {
    final r = context.repo;
    final a = await chooseAccount(context, 'Pindahkan ke dompet', r.accounts);
    if (a == null || !mounted) return;
    final snap = await editTxns(r, sel, (t) => setAccount(t, a.id));
    if (!mounted) return;
    _done(
      r,
      snap,
      _msg(
        snap.length,
        sel.length,
        'dipindah ke ${a.name}',
        'Transfer dilewati.',
      ),
    );
  }

  Future<void> _tag(List<Txn> sel) async {
    final r = context.repo;
    final tag = await showPanel<String>(
      context,
      maxWidth: 420,
      (_) => const _TagInput(),
    );
    if (tag == null || tag.isEmpty || !mounted) return;
    final snap = await editTxns(r, sel, (t) => addTag(t, tag));
    if (!mounted) return;
    _done(
      r,
      snap,
      _msg(
        snap.length,
        sel.length,
        'diberi #$tag',
        'Semuanya sudah punya tag ini.',
      ),
    );
  }

  // -------------------------------------------------------------- tampilan

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    // Disimpan sampai datanya atau saringannya berubah: memilih catatan atau
    // menggulir tidak perlu menyaring puluhan ribu catatan lagi.
    final (list, income, expense, own) = r.memo(
      'history:${r.settings.selectedBookId}:${f.query}:${f.kind}:'
      '${f.categoryId}:${f.accountId}:${f.range?.start}:${f.range?.end}:'
      '${f.min}:${f.max}',
      () {
        final list = f.apply(r, r.txns);
        var income = 0, expense = 0, own = 0;
        for (final t in list) {
          if (t.kind == TxKind.income) income += t.amount;
          if (t.kind == TxKind.expense) expense += t.amount;
          if (!t.foreign) own++;
        }
        return (list, income, expense, own);
      },
    );
    final rows = _rows(
      _moves.track(list, still: MediaQuery.disableAnimationsOf(context)),
      _moves.gone,
    );
    final sel = picking
        ? [
            for (final t in list)
              if (picked.contains(t.id)) t,
          ]
        : const <Txn>[];
    // Catatan anggota lain di buku bersama tidak bisa dipilih ([own]).
    final filtering = f.active || f.query.trim().isNotEmpty;
    final pad = context.wide ? 28.0 : 16.0;

    // Layar lebar: pencarian dan saringan menetap di kiri, daftar di kanan.
    final split = context.twoCol && !isBigText(context);
    const max = 1200.0, panel = 340.0;
    final edge = math.max(pad, (MediaQuery.sizeOf(context).width - max) / 2);

    Widget center(Widget child) => split
        ? Padding(
            padding: EdgeInsets.only(right: edge),
            child: child,
          )
        : Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: child,
              ),
            ),
          );

    final find = TextField(
      autofocus: widget.find,
      controller: search,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        prefixIcon: const Icon(PhR.magnifyingGlass),
        hintText: split
            ? 'Cari catatan atau jumlah'
            : 'Cari catatan, kategori, dompet, atau jumlah',
        suffixIcon: f.query.isEmpty
            ? null
            : IconButton(
                tooltip: 'Hapus pencarian',
                icon: const Icon(PhB.x, size: 16),
                onPressed: () {
                  _typing?.cancel();
                  search.clear();
                  setState(() => f = f.copyWith(query: ''));
                },
              ),
      ),
      onChanged: (v) {
        _typing?.cancel();
        _typing = Timer(const Duration(milliseconds: 150), () {
          if (mounted) setState(() => f = f.copyWith(query: v));
        });
      },
    );
    final odd = !filtering && !picking && oddNotes(r).isNotEmpty
        ? LinkButton(
            '${oddNotes(r).length} hal perlu dicek',
            onPage: !split,
            onPressed: () => openGuard(context),
          )
        : null;
    final listing = CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        if (!split)
          SliverToBoxAdapter(
            child: center(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 4),
                  find,
                  const SizedBox(height: 8),
                  _chips(r, m),
                  if (list.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _Summary(
                      count: list.length,
                      income: income,
                      expense: expense,
                    ),
                  ],
                  if (odd != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: LinkRow(child: odd),
                    ),
                ],
              ),
            ),
          ),
        if (list.isEmpty)
          SliverToBoxAdapter(
            child: center(
              Padding(
                padding: const EdgeInsets.only(top: 32),
                child: EmptyState(
                  icon: filtering ? 'scan' : 'list',
                  mood: filtering ? Mood.think : Mood.wave,
                  title: filtering
                      ? 'Tidak ada yang cocok'
                      : 'Belum ada catatan',
                  subtitle: filtering
                      ? 'Coba kata lain atau kurangi saringannya'
                      : 'Catatan yang kamu buat muncul di sini',
                  action: filtering
                      ? OutlinedButton(
                          onPressed: () {
                            search.clear();
                            setState(() => f = const TxnFilter());
                          },
                          child: const Text('Hapus semua saringan'),
                        )
                      : null,
                ),
              ),
            ),
          )
        else
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) => switch (rows[i]) {
              final _Day d => center(
                Reveal(
                  key: ValueKey(d.date),
                  open: d.count > 0,
                  child: _DayTop(
                    inCard: split,
                    top: split ? (i == 0 ? 8 : gridGap) : 20,
                    child: DayHeader(
                      day: d.date,
                      count: d.count,
                      onPage: !split,
                      totals: dayTotals(context, d.income, d.expense),
                    ),
                  ),
                ),
              ),
              final _Row x => center(
                Reveal(
                  key: ValueKey('baris:${x.t.id}'),
                  open: !_moves.gone.contains(x.t.id),
                  appear: _moves.fresh.contains(x.t.id),
                  onClosed: () => setState(() => _moves.done(x.t.id)),
                  child: _CardRow(
                    first: x.first && !split,
                    last: x.last,
                    selected: picking && picked.contains(x.t.id),
                    child: picking
                        ? TxnTile(
                            x.t,
                            key: ValueKey(x.t.id),
                            selected: picked.contains(x.t.id),
                            onTap: () => toggle(x.t),
                            onLongPress: () => toggle(x.t),
                          )
                        : SwipeTxn(
                            x.t,
                            key: ValueKey(x.t.id),
                            child: TxnTile(x.t, onLongPress: () => toggle(x.t)),
                          ),
                  ),
                ),
              ),
              _ => null,
            },
          ),
        SliverToBoxAdapter(
          child: SizedBox(height: 32 + MediaQuery.paddingOf(context).bottom),
        ),
      ],
    );
    Widget sideBySide(Widget listing) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: edge + panel,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(edge, 8, 0, 32),
            child: AppCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  find,
                  const SizedBox(height: 12),
                  _chips(r, m, wrap: true),
                  if (list.isNotEmpty) ...[
                    Divider(height: 24, color: c.line),
                    _Summary(
                      count: list.length,
                      income: income,
                      expense: expense,
                      rows: true,
                    ),
                  ],
                  if (odd != null) LinkRow(child: odd),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: gridGap),
        Expanded(child: listing),
      ],
    );

    return PopScope(
      canPop: !picking,
      onPopInvokedWithResult: (did, _) {
        if (!did) stopPicking();
      },
      child: Scaffold(
        appBar: PageBar(
          max: split ? max : 820 - pad * 2,
          picking
              ? AppBar(
                  backgroundColor: c.brandSoft,
                  leading: IconButton(
                    tooltip: 'Batal memilih',
                    icon: const Icon(PhB.x),
                    onPressed: stopPicking,
                  ),
                  title: Text('${sel.length} dipilih'),
                  actions: [
                    TextButton(
                      onPressed: () => setState(() {
                        sel.length == own
                            ? picked.clear()
                            : picked.addAll([
                                for (final t in list)
                                  if (!t.foreign) t.id,
                              ]);
                      }),
                      child: Text(
                        sel.length == own ? 'Kosongkan' : 'Pilih semua',
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                )
              : AppBar(
                  title: const Text('Riwayat'),
                  actions: [
                    if (list.isNotEmpty)
                      TextButton(
                        onPressed: () => setState(() => picking = true),
                        child: const Text('Pilih'),
                      ),
                    IconButton(
                      tooltip: 'Tempat sampah',
                      icon: Icon(PhR.trash, color: c.mute),
                      onPressed: () => openTrash(context),
                    ),
                    const SizedBox(width: 8),
                  ],
                ),
        ),
        bottomNavigationBar: !picking
            ? null
            : _BulkBar(
                enabled: sel.isNotEmpty,
                onCategory: () => _category(sel),
                onAccount: () => _account(sel),
                onTag: () => _tag(sel),
                onDelete: () => _delete(sel),
              ),
        body: split ? sideBySide(listing) : listing,
      ),
    );
  }
}

/// Satu baris di dalam kartu harian: sudut membulat hanya di ujung.
/// Kepala hari. Di layar lebar ia menjadi bagian atas kartunya, jadi
/// tulisannya tidak menimpa gambar latar.
class _DayTop extends StatelessWidget {
  const _DayTop({required this.inCard, required this.top, required this.child});
  final bool inCard;
  final double top;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (!inCard) {
      return Padding(
        // Total hari sejajar dengan kolom nominal di kartunya.
        padding: EdgeInsets.fromLTRB(4, top, 16, 8),
        child: child,
      );
    }
    final r = context.look.card;
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.c.surface,
          borderRadius: BorderRadius.only(
            topLeft: r.topLeft,
            topRight: r.topRight,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: child,
        ),
      ),
    );
  }
}

class _CardRow extends StatelessWidget {
  const _CardRow({
    required this.child,
    required this.first,
    required this.last,
    required this.selected,
  });
  final Widget child;
  final bool first, last, selected;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final r = context.look.card;
    return Material(
      color: selected ? c.brandSoft : c.surface,
      borderRadius: BorderRadius.only(
        topLeft: first ? r.topLeft : Radius.zero,
        topRight: first ? r.topRight : Radius.zero,
        bottomLeft: last ? r.bottomLeft : Radius.zero,
        bottomRight: last ? r.bottomRight : Radius.zero,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(12, first ? 4 : 0, 12, last ? 4 : 0),
            child: child,
          ),
          if (!last)
            Divider(
              height: 1,
              thickness: 1,
              indent: 68,
              color: c.line.withValues(alpha: .7),
            ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.count,
    required this.income,
    required this.expense,
    this.rows = false,
  });
  final int count, income, expense;

  /// Satu angka per baris, untuk panel di layar lebar.
  final bool rows;
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final c = context.c;
    if (rows) {
      return Column(
        children: [
          for (final (label, v, col) in [
            ('Catatan', fmtQty(count), c.ink),
            if (income > 0) ('Masuk', m(income), c.income),
            if (expense > 0) ('Keluar', m(expense), c.ink),
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Text(label, style: TextStyle(color: c.mute, fontSize: 14)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        v,
                        style: TextStyle(
                          color: col,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          fontFeatures: moneyFeatures,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }
    Widget num(String label, String v, Color col) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: c.mute, fontSize: 13)),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            v,
            style: TextStyle(
              color: col,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              fontFeatures: moneyFeatures,
            ),
          ),
        ),
      ],
    );
    final cells = [
      (2, num('Catatan', fmtQty(count), c.ink)),
      if (income > 0) (3, num('Masuk', m(income), c.income)),
      if (expense > 0) (3, num('Keluar', m(expense), c.ink)),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: isBigText(context)
          ? Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [for (final (_, w) in cells) w],
            )
          : Row(
              children: [
                for (final (i, (n, w)) in cells.indexed) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(flex: n, child: w),
                ],
              ],
            ),
    );
  }
}

class _BulkBar extends StatelessWidget {
  const _BulkBar({
    required this.enabled,
    required this.onCategory,
    required this.onAccount,
    required this.onTag,
    required this.onDelete,
  });
  final bool enabled;
  final VoidCallback onCategory, onAccount, onTag, onDelete;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget act(IconData icon, String label, VoidCallback on, [Color? color]) =>
        Expanded(
          child: TextButton(
            style: TextButton.styleFrom(
              foregroundColor: color ?? c.ink,
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            ),
            onPressed: enabled ? on : null,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 22),
                const SizedBox(height: 4),
                FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
              ],
            ),
          ),
        );
    return Material(
      color: c.surface,
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  act(PhR.chartPieSlice, 'Kategori', onCategory),
                  act(PhR.wallet, 'Dompet', onAccount),
                  act(PhR.pencilSimple, 'Tag', onTag),
                  act(PhR.trash, 'Hapus', onDelete, c.expense),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AmountRange extends StatefulWidget {
  const _AmountRange({required this.min, required this.max});
  final int min, max;
  @override
  State<_AmountRange> createState() => _AmountRangeState();
}

class _AmountRangeState extends State<_AmountRange> {
  late final lo = TextEditingController(text: fmtInput(widget.min));
  late final hi = TextEditingController(text: fmtInput(widget.max));
  @override
  void dispose() {
    lo.dispose();
    hi.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader('Rentang jumlah'),
      panelBody([
        moneyField(context, lo, 'Paling sedikit', autofocus: true),
        const SizedBox(height: 12),
        moneyField(context, hi, 'Paling banyak'),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.pop(context, (
            parseAmount(lo.text),
            parseAmount(hi.text),
          )),
          child: const Text('Terapkan'),
        ),
      ]),
    ],
  );
}

class _TagInput extends StatefulWidget {
  const _TagInput();
  @override
  State<_TagInput> createState() => _TagInputState();
}

class _TagInputState extends State<_TagInput> {
  final text = TextEditingController();
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  void save([String? v]) => Navigator.pop(
    context,
    (v ?? text.text).replaceAll(RegExp(r'[^\p{L}\p{N}_-]', unicode: true), ''),
  );

  @override
  Widget build(BuildContext context) {
    final used = {for (final t in context.repo.txns) ...t.tags}.take(12);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Tambah tag'),
        panelBody([
          TextField(
            controller: text,
            autofocus: true,
            maxLength: 30,
            decoration: const InputDecoration(
              prefixText: '#',
              hintText: 'liburan',
              counterText: '',
            ),
            onSubmitted: save,
          ),
          if (used.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in used)
                  ActionChip(label: Text('#$t'), onPressed: () => save(t)),
              ],
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(onPressed: save, child: const Text('Tambahkan')),
        ]),
      ],
    );
  }
}
