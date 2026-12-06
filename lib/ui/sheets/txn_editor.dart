import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/calc.dart';
import '../../domain/extras.dart';
import '../../domain/receipt.dart';
import '../../platform/attach.dart';
import '../../platform/ocr.dart';
import '../widgets/common.dart';
import 'vehicles.dart';
import '../../domain/vehicle.dart';
import 'extras.dart';

Future<void> openTxnEditor(
  BuildContext context, {
  Txn? existing,
  TxKind? kind,
  DateTime? date,
  String? bookId,
}) => showPanel(
  context,
  (ctx) => TxnEditor(
    existing: existing,
    presetKind: kind,
    presetDate: date,
    presetBook: bookId,
  ),
);

class TxnEditor extends StatefulWidget {
  const TxnEditor({
    super.key,
    this.existing,
    this.presetKind,
    this.presetDate,
    this.presetBook,
  });
  final Txn? existing;
  final String? presetBook;
  final TxKind? presetKind;
  final DateTime? presetDate;
  @override
  State<TxnEditor> createState() => _TxnEditorState();
}

class _TxnEditorState extends State<TxnEditor> {
  late Txn d;
  String expr = '';
  final memo = TextEditingController();
  final focus = FocusNode();
  bool get isNew => widget.existing == null;

  @override
  void initState() {
    super.initState();
    final r = context.repo;
    final e = widget.existing;
    if (e != null) {
      d = Txn.fromJson(e.toJson());
      expr = '${e.amount}';
    } else {
      final now = DateTime.now();
      final pd = widget.presetDate;
      final books = r.activeBooks;
      d = Txn(
        id: newId(),
        bookId:
            widget.presetBook ??
            r.settings.selectedBookId ??
            (books.isNotEmpty ? books.first.id : r.books.first.id),
        kind: widget.presetKind ?? TxKind.expense,
        amount: 0,
        accountId: r.accounts.isNotEmpty ? r.accounts.first.id : null,
        toAccountId: r.accounts.length > 1 ? r.accounts[1].id : null,
        occurredAt: pd == null
            ? now
            : DateTime(pd.year, pd.month, pd.day, now.hour, now.minute),
      );
    }
    memo.text = d.memo;
    _fixCategory();
  }

  void _fixCategory() {
    if (d.kind == TxKind.transfer) return;
    final r = context.repo;
    final cs = r.categoriesOf(d.kind);
    if (!cs.any((c) => c.id == d.categoryId)) {
      final roots = r.rootsOf(d.kind);
      d.categoryId = roots.isEmpty ? null : roots.first.id;
    }
  }

  void press(String k) {
    haptic(context);
    setState(() {
      if (k == '⌫') {
        if (expr.isNotEmpty) expr = expr.substring(0, expr.length - 1);
      } else if ('+−×÷'.contains(k)) {
        final op = k == '−' ? '-' : k;
        if (expr.isEmpty) return;
        if (RegExp(r'[+\-×÷]$').hasMatch(expr)) {
          expr = expr.substring(0, expr.length - 1);
        }
        expr += op;
      } else {
        if (expr.replaceAll(RegExp(r'\D'), '').length > 15) return;
        expr += k;
      }
    });
  }

  bool scanning = false;

  /// Foto struk → baca teks di perangkat → isi jumlah, tanggal, toko, dan kategori.
  Future<void> _scan() async {
    final src = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(PhB.camera),
              title: const Text('Foto struk sekarang'),
              onTap: () => Navigator.pop(ctx, true),
            ),
            ListTile(
              leading: const Icon(PhB.image),
              title: const Text('Pilih foto dari galeri'),
              onTap: () => Navigator.pop(ctx, false),
            ),
          ],
        ),
      ),
    );
    if (src == null) return;
    setState(() => scanning = true);
    try {
      final ref = await pickReceipt(d.id, camera: src);
      if (ref == null) return;
      final text = await recognizeText(ref);
      if (!mounted) return;
      final g = parseReceipt(text ?? '');
      final r = context.repo;
      setState(() {
        d.attachment = ref;
        if (g.total != null) expr = '${g.total}';
        if (g.date != null) {
          d.occurredAt = DateTime(
            g.date!.year,
            g.date!.month,
            g.date!.day,
            d.occurredAt.hour,
            d.occurredAt.minute,
          );
        }
        if (g.merchant.isNotEmpty && memo.text.trim().isEmpty) {
          memo.text = g.merchant;
        }
        final guess = parseQuick('${g.merchant} ${text ?? ''} 1', r.categories);
        if (guess?.kind == TxKind.expense && guess?.categoryId != null) {
          d.categoryId = guess!.categoryId;
        }
      });
      toast(
        context,
        g.total == null
            ? 'Total tidak terbaca. Foto tetap dilampirkan, isi jumlah manual.'
            : 'Terbaca ${moneyOf(context)(g.total!)}${g.merchant.isEmpty ? '' : ' · ${g.merchant}'}. Periksa lagi sebelum simpan.',
      );
    } catch (e) {
      if (mounted) toast(context, 'Gagal membaca struk: $e');
    } finally {
      if (mounted) setState(() => scanning = false);
    }
  }

  Future<void> _attach() async {
    final cam = canUseCamera;
    final src = !cam
        ? false
        : await showModalBottomSheet<bool>(
            context: context,
            builder: (ctx) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(PhB.camera),
                    title: const Text('Ambil foto'),
                    onTap: () => Navigator.pop(ctx, true),
                  ),
                  ListTile(
                    leading: const Icon(PhB.image),
                    title: const Text('Pilih dari galeri'),
                    onTap: () => Navigator.pop(ctx, false),
                  ),
                ],
              ),
            ),
          );
    if (src == null) return;
    try {
      final ref = await pickReceipt(d.id, camera: src);
      if (ref != null) setState(() => d.attachment = ref);
    } catch (e) {
      if (mounted) toast(context, 'Foto tidak bisa diambil: $e');
    }
  }

  Future<void> save() async {
    final r = context.repo;
    final v = evalExpression(expr);
    if (v <= 0) return toast(context, 'Masukkan jumlah lebih dari 0');
    if (d.kind == TxKind.transfer && d.accountId == d.toAccountId) {
      return toast(context, 'Akun asal dan tujuan harus berbeda');
    }
    d
      ..amount = v
      ..memo = memo.text.trim();
    if (d.kind == TxKind.transfer) {
      d.categoryId = null;
    } else {
      d.toAccountId = null;
    }
    if (d.kind != TxKind.expense) {
      d.reimburse = 0;
      d.splits = [];
    }
    if (d.kind == TxKind.transfer) d.setFx(null, null);
    final sp = d.splits;
    if (sp.isNotEmpty) {
      final sum = sp.fold(0, (a, x) => a + x.amount);
      if (sum != v) {
        return toast(
          context,
          'Total split (${moneyOf(context)(sum)}) belum sama dengan jumlah',
        );
      }
      d.categoryId = sp.first.categoryId;
    }
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await r.upsert(d);
    final veh = r.vehicle(d.vehicleId);
    if (isNew && veh != null && d.kind == TxKind.expense) {
      final name = r.category(d.categoryId)?.name.toLowerCase();
      final cost = switch (name) {
        'servis' => VehicleCost.service,
        'pajak kendaraan' => VehicleCost.tax,
        _ => null,
      };
      if (cost != null) {
        applyVehicleCost(veh, cost, d.occurredAt, null);
        await r.upsert(veh);
      }
    }
    nav.pop();
    final warn = _budgetWarning(r, d);
    messenger.showSnackBar(
      SnackBar(content: Text(warn ?? (isNew ? 'Tersimpan' : 'Diperbarui'))),
    );
  }

  String? _budgetWarning(Repository r, Txn t) {
    if (t.kind != TxKind.expense) return null;
    for (final b in r.budgets) {
      final ids = b.items.map((e) => e.categoryId);
      if (ids.isNotEmpty &&
          !ids.contains(t.categoryId) &&
          !ids.contains(r.parentMap[t.categoryId])) {
        continue;
      }
      final u = budgetUsage(
        b,
        r.allTxns,
        DateTime.now(),
        monthStart: r.settings.monthStart,
        weekStart: r.settings.weekStart,
        parents: r.parentMap,
      );
      if (!u.range.contains(t.occurredAt)) continue;
      final p = (u.ratio(b.limit) * 100).round();
      if (p >= 100) return 'Anggaran "${b.name}" terlampaui ($p%)';
      if (p >= 80) return 'Anggaran "${b.name}" sudah $p%';
    }
    return null;
  }

  Future<void> delete() async {
    final nav = Navigator.of(context);
    await context.repo.remove(widget.existing!);
    nav.pop();
  }

  KeyEventResult onKey(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    // Jangan menangkap ketikan saat kolom teks (catatan) sedang fokus.
    if (FocusManager.instance.primaryFocus?.context?.widget is EditableText) {
      return KeyEventResult.ignored;
    }
    final ch = e.character;
    if (ch != null && RegExp(r'^[0-9]$').hasMatch(ch)) {
      press(ch);
    } else if (e.logicalKey == LogicalKeyboardKey.backspace) {
      press('⌫');
    } else if (ch == '+') {
      press('+');
    } else if (ch == '-') {
      press('−');
    } else if (ch == '*') {
      press('×');
    } else if (ch == '/') {
      press('÷');
    } else if (e.logicalKey == LogicalKeyboardKey.enter ||
        e.logicalKey == LogicalKeyboardKey.numpadEnter) {
      save();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final cats = r.rootsOf(d.kind);
    final selRoot = r.rootId(d.categoryId);
    final subs = r.childrenOf(selRoot);
    Widget accountPicker(
      String label,
      String? value,
      ValueChanged<String?> on,
    ) => DropdownButtonFormField<String>(
      initialValue: r.accounts.any((a) => a.id == value) ? value : null,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final a in r.accounts)
          DropdownMenuItem(
            value: a.id,
            child: Text(a.name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: on,
    );
    Widget menuChip<T>({
      required String label,
      String? icon,
      int color = 0xFFE3F1EA,
      required List<(T, String, String?, int)> options,
      required ValueChanged<T> on,
    }) => MenuAnchor(
      builder: (_, ctl, _) => ActionChip(
        avatar: icon == null
            ? null
            : Glyph(icon, size: 18, color: context.c.brand),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 130),
              child: Text(label, overflow: TextOverflow.ellipsis),
            ),
            const Icon(PhB.caretDown, size: 18),
          ],
        ),
        onPressed: () => ctl.isOpen ? ctl.close() : ctl.open(),
      ),
      menuChildren: [
        for (final o in options)
          MenuItemButton(
            leadingIcon: o.$3 == null
                ? null
                : IconTile(icon: o.$3!, color: o.$4, size: 28),
            onPressed: () => on(o.$1),
            child: Text(o.$2),
          ),
      ],
    );
    final keyboardUp = MediaQuery.viewInsetsOf(context).bottom > 0;
    final acc = r.accounts.where((a) => a.id == d.accountId).firstOrNull;
    final book = r.book(d.bookId);
    return Focus(
      focusNode: focus,
      autofocus: true,
      onKeyEvent: onKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelHeader(isNew ? 'Catat transaksi' : 'Ubah transaksi'),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<TxKind>(
                    segments: const [
                      ButtonSegment(
                        value: TxKind.expense,
                        label: Text('Pengeluaran'),
                      ),
                      ButtonSegment(
                        value: TxKind.income,
                        label: Text('Pendapatan'),
                      ),
                      ButtonSegment(
                        value: TxKind.transfer,
                        label: Text('Transfer'),
                      ),
                    ],
                    selected: {d.kind},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => setState(() {
                      d.kind = s.first;
                      _fixCategory();
                    }),
                  ),
                  const SizedBox(height: 14),
                  if (d.kind == TxKind.transfer)
                    Row(
                      children: [
                        Expanded(
                          child: accountPicker(
                            'Dari akun',
                            d.accountId,
                            (v) => setState(() => d.accountId = v),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: accountPicker(
                            'Ke akun',
                            d.toAccountId,
                            (v) => setState(() => d.toAccountId = v),
                          ),
                        ),
                      ],
                    )
                  else
                    SizedBox(
                      height: MediaQuery.sizeOf(context).height < 700
                          ? 100
                          : 182,
                      child: GridView.builder(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 84,
                              mainAxisExtent: 82,
                              crossAxisSpacing: 6,
                              mainAxisSpacing: 6,
                            ),
                        itemCount: cats.length,
                        itemBuilder: (_, i) {
                          final c = cats[i];
                          final on = c.id == selRoot;
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              haptic(context);
                              setState(() => d.categoryId = c.id);
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  AnimatedScale(
                                    scale: on ? 1.06 : 1,
                                    duration: const Duration(milliseconds: 160),
                                    child: IconTile(
                                      icon: c.icon,
                                      color: c.color,
                                      size: 48,
                                      filled: on,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: on
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: on
                                          ? context.c.ink
                                          : context.c.mute,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  if (d.kind != TxKind.transfer && subs.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final c in [r.category(selRoot)!, ...subs])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                avatar: Glyph(
                                  c.id == selRoot ? 'dots' : c.icon,
                                  size: 15,
                                  color: c.id == d.categoryId
                                      ? context.c.onBrand
                                      : Color(c.color),
                                ),
                                label: Text(c.id == selRoot ? 'Umum' : c.name),
                                selected: c.id == d.categoryId,
                                showCheckmark: false,
                                visualDensity: VisualDensity.compact,
                                onSelected: (_) {
                                  haptic(context);
                                  setState(() => d.categoryId = c.id);
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (d.kind != TxKind.transfer)
                        menuChip<String>(
                          label: acc?.name ?? 'Pilih akun',
                          icon: acc?.icon ?? 'wallet',
                          options: [
                            for (final a in r.accounts)
                              (a.id, a.name, a.icon, a.color),
                          ],
                          on: (v) => setState(() => d.accountId = v),
                        ),
                      if (d.kind == TxKind.expense &&
                          r.vehicles.isNotEmpty &&
                          const [
                            'kendaraan',
                            'transportasi',
                          ].contains(r.category(selRoot)?.name.toLowerCase()))
                        menuChip<String>(
                          label: r.vehicle(d.vehicleId)?.name ?? 'Kendaraan?',
                          icon: r.vehicle(d.vehicleId) == null
                              ? 'motor'
                              : vehicleIcon(r.vehicle(d.vehicleId)!),
                          options: [
                            ('', 'Tidak terkait', 'dots', 0xFFADB5BD),
                            ...vehicleOptions(r),
                          ],
                          on: (v) => setState(
                            () => d.vehicleId = v.isEmpty ? null : v,
                          ),
                        ),
                      menuChip<String>(
                        label: book?.name ?? 'Buku',
                        icon: book?.icon ?? 'book',
                        options: [
                          for (final b in r.books.where(
                            (b) => !b.archived || b.id == d.bookId,
                          ))
                            (b.id, b.name, b.icon, b.color),
                        ],
                        on: (v) => setState(() => d.bookId = v),
                      ),
                      ActionChip(
                        avatar: const Icon(PhR.calendarBlank, size: 18),
                        label: Text(fdate(d.occurredAt)),
                        onPressed: () async {
                          final p = await showDatePicker(
                            context: context,
                            initialDate: d.occurredAt,
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (p != null) {
                            setState(
                              () => d.occurredAt = DateTime(
                                p.year,
                                p.month,
                                p.day,
                                d.occurredAt.hour,
                                d.occurredAt.minute,
                              ),
                            );
                          }
                        },
                      ),
                      ActionChip(
                        avatar: const Icon(PhR.clock, size: 18),
                        label: Text(ftime(d.occurredAt)),
                        onPressed: () async {
                          final p = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay.fromDateTime(d.occurredAt),
                          );
                          if (p != null) {
                            setState(
                              () => d.occurredAt = DateTime(
                                d.occurredAt.year,
                                d.occurredAt.month,
                                d.occurredAt.day,
                                p.hour,
                                p.minute,
                              ),
                            );
                          }
                        },
                      ),
                      FilterChip(
                        label: const Text('Bookmark'),
                        avatar: const Icon(PhF.star, size: 18),
                        selected: d.bookmarked,
                        onSelected: (v) => setState(() => d.bookmarked = v),
                      ),
                      if (d.kind == TxKind.expense)
                        FilterChip(
                          label: const Text('Reimburse'),
                          avatar: const Icon(PhR.briefcase, size: 18),
                          selected: d.reimburse > 0,
                          onSelected: (v) =>
                              setState(() => d.reimburse = v ? 1 : 0),
                        ),
                      if (d.kind == TxKind.expense)
                        FilterChip(
                          label: Text(
                            d.splits.isEmpty
                                ? 'Split'
                                : 'Split · ${d.splits.length}',
                          ),
                          avatar: const Icon(PhR.arrowsSplit, size: 18),
                          selected: d.splits.isNotEmpty,
                          onSelected: (_) async {
                            final total = evalExpression(expr);
                            if (total <= 0) {
                              return toast(
                                context,
                                'Isi jumlah dulu, lalu bagi ke beberapa kategori',
                              );
                            }
                            final res = await editSplits(
                              context,
                              total: total,
                              initial: d.splits,
                              fallbackCategory: d.categoryId,
                            );
                            if (res != null) {
                              setState(
                                () => d.splits = res.length < 2 ? [] : res,
                              );
                            }
                          },
                        ),
                      if (d.kind != TxKind.transfer)
                        FilterChip(
                          label: Text(
                            d.fxCurrency == null
                                ? 'Mata uang asing'
                                : '${d.fxCurrency} ${d.fxAmount}',
                          ),
                          avatar: const Icon(
                            PhR.currencyCircleDollar,
                            size: 18,
                          ),
                          selected: d.fxCurrency != null,
                          onSelected: (_) async {
                            final res = await askForeign(
                              context,
                              code: d.fxCurrency,
                              amount: d.fxAmount,
                              rate: d.fxAmount == null || d.fxAmount == 0
                                  ? null
                                  : evalExpression(expr) / d.fxAmount!,
                            );
                            if (res == null) return;
                            setState(() {
                              d.setFx(res.$1, res.$2);
                              expr = '${(res.$2 * res.$3).round()}';
                            });
                          },
                        ),
                      if (ocrSupported && d.kind == TxKind.expense)
                        ActionChip(
                          avatar: scanning
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(PhR.scan, size: 18),
                          label: const Text('Scan struk'),
                          onPressed: scanning ? null : _scan,
                        ),
                      FilterChip(
                        label: Text(
                          d.attachment == null
                              ? 'Foto struk'
                              : 'Struk terlampir',
                        ),
                        avatar: const Icon(PhR.camera, size: 18),
                        selected: d.attachment != null,
                        onSelected: (_) => _attach(),
                      ),
                    ],
                  ),
                  if (d.attachment != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () => showReceipt(context, d.attachment!),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox(
                              width: 64,
                              height: 64,
                              child: receiptImage(d.attachment!),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        TextButton.icon(
                          onPressed: () => setState(() => d.attachment = null),
                          icon: const Icon(PhB.trash, size: 18),
                          label: const Text('Hapus foto'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: memo,
                    maxLength: 120,
                    decoration: const InputDecoration(
                      labelText: 'Catatan',
                      hintText: 'Contoh: makan siang #kantor',
                      helperText:
                          'Tulis #tag untuk mengelompokkan, mis. #liburan',
                      counterText: '',
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Keypad & tombol simpan selalu terlihat di bawah, konten di atasnya bisa digulir.
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            decoration: BoxDecoration(
              color: context.c.surface,
              border: Border(top: BorderSide(color: context.c.line)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      children: [
                        if (d.kind != TxKind.transfer &&
                            r.category(d.categoryId) != null) ...[
                          IconTile(
                            icon: r.category(d.categoryId)!.icon,
                            color: r.category(d.categoryId)!.color,
                            size: 40,
                          ),
                          const SizedBox(width: 12),
                        ] else if (d.kind == TxKind.transfer) ...[
                          const IconTile(
                            icon: 'swap',
                            color: 0xFF6366F1,
                            size: 40,
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          flex: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                d.kind == TxKind.transfer
                                    ? 'Transfer'
                                    : (r.category(d.categoryId)?.name ??
                                          'Jumlah'),
                                style: TextStyle(
                                  color: context.c.mute,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                              ),
                              Text(
                                expr.contains(RegExp(r'[+−×÷]'))
                                    ? expr
                                    : (expr.isEmpty ? 'Ketik jumlah' : ' '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: context.c.faint,
                                  fontWeight: FontWeight.w500,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 3,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: '${r.settings.currencySymbol} ',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w600,
                                      color: context.c.mute,
                                    ),
                                  ),
                                  TextSpan(
                                    text: m.num(evalExpression(expr)),
                                    style: TextStyle(
                                      fontSize: 34,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -1,
                                      color: d.kind == TxKind.income
                                          ? context.c.income
                                          : context.c.ink,
                                    ),
                                  ),
                                ],
                              ),
                              style: const TextStyle(
                                fontFeatures: moneyFeatures,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  const SizedBox(height: 8),
                  if (!keyboardUp) ...[
                    for (final row in const [
                      ['7', '8', '9', '⌫'],
                      ['4', '5', '6', '+'],
                      ['1', '2', '3', '−'],
                      ['000', '0', '×', '÷'],
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            for (final (i, k) in row.indexed) ...[
                              if (i > 0) const SizedBox(width: 8),
                              Expanded(
                                child: SizedBox(
                                  height: 50,
                                  child: Material(
                                    color: '+−×÷⌫'.contains(k)
                                        ? context.c.brandSoft
                                        : context.c.soft,
                                    borderRadius: BorderRadius.circular(14),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: () => press(k),
                                      child: Center(
                                        child: k == '⌫'
                                            ? Icon(
                                                PhR.backspace,
                                                semanticLabel: 'Hapus',
                                                color: context.c.brand,
                                              )
                                            : Text(
                                                k,
                                                style: TextStyle(
                                                  fontSize: 21,
                                                  fontWeight: FontWeight.w600,
                                                  color: '+−×÷'.contains(k)
                                                      ? context.c.brand
                                                      : context.c.ink,
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                  Row(
                    children: [
                      if (!isNew) ...[
                        OutlinedButton.icon(
                          onPressed: delete,
                          icon: Icon(PhR.trash, color: context.c.expense),
                          label: const Text('Hapus'),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                          onPressed: save,
                          icon: const Icon(PhB.check),
                          label: const Text('Simpan'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
