import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/calc.dart';
import '../widgets/common.dart';

Future<void> openTxnEditor(BuildContext context, {Txn? existing, TxKind? kind, DateTime? date}) => showPanel(context, (ctx) => TxnEditor(existing: existing, presetKind: kind, presetDate: date));

class TxnEditor extends StatefulWidget {
  const TxnEditor({super.key, this.existing, this.presetKind, this.presetDate});
  final Txn? existing;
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
        bookId: r.settings.selectedBookId ?? (books.isNotEmpty ? books.first.id : r.books.first.id),
        kind: widget.presetKind ?? TxKind.expense,
        amount: 0,
        accountId: r.accounts.isNotEmpty ? r.accounts.first.id : null,
        toAccountId: r.accounts.length > 1 ? r.accounts[1].id : null,
        occurredAt: pd == null ? now : DateTime(pd.year, pd.month, pd.day, now.hour, now.minute),
      );
    }
    memo.text = d.memo;
    _fixCategory();
  }

  void _fixCategory() {
    if (d.kind == TxKind.transfer) return;
    final cs = context.repo.categoriesOf(d.kind);
    if (!cs.any((c) => c.id == d.categoryId)) d.categoryId = cs.isEmpty ? null : cs.first.id;
  }

  void press(String k) {
    haptic(context);
    setState(() {
      if (k == '⌫') {
        if (expr.isNotEmpty) expr = expr.substring(0, expr.length - 1);
      } else if ('+−×÷'.contains(k)) {
        final op = k == '−' ? '-' : k;
        if (expr.isEmpty) return;
        if (RegExp(r'[+\-×÷]$').hasMatch(expr)) expr = expr.substring(0, expr.length - 1);
        expr += op;
      } else {
        if (expr.replaceAll(RegExp(r'\D'), '').length > 15) return;
        expr += k;
      }
    });
  }

  Future<void> save() async {
    final r = context.repo;
    final v = evalExpression(expr);
    if (v <= 0) return toast(context, 'Masukkan jumlah lebih dari 0');
    if (d.kind == TxKind.transfer && d.accountId == d.toAccountId) return toast(context, 'Akun asal dan tujuan harus berbeda');
    d
      ..amount = v
      ..memo = memo.text.trim();
    if (d.kind == TxKind.transfer) {
      d.categoryId = null;
    } else {
      d.toAccountId = null;
    }
    if (d.kind != TxKind.expense) d.reimburse = 0;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await r.upsert(d);
    nav.pop();
    final warn = _budgetWarning(r, d);
    messenger.showSnackBar(SnackBar(content: Text(warn ?? (isNew ? 'Tersimpan' : 'Diperbarui'))));
  }

  String? _budgetWarning(Repository r, Txn t) {
    if (t.kind != TxKind.expense) return null;
    for (final b in r.budgets) {
      final ids = b.items.map((e) => e.categoryId);
      if (ids.isNotEmpty && !ids.contains(t.categoryId)) continue;
      final u = budgetUsage(b, r.allTxns, DateTime.now(), monthStart: r.settings.monthStart, weekStart: r.settings.weekStart);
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
    if (FocusManager.instance.primaryFocus?.context?.widget is EditableText) return KeyEventResult.ignored;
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
    } else if (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter) {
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
    final color = kindColor(context, d.kind);
    final cats = r.categoriesOf(d.kind);
    Widget accountPicker(String label, String? value, ValueChanged<String?> on) => DropdownButtonFormField<String>(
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
    Widget menuChip<T>({required String label, String? icon, int color = 0xFFE3F1EA, required List<(T, String, String?, int)> options, required ValueChanged<T> on}) => MenuAnchor(
      builder: (_, ctl, _) => ActionChip(
        avatar: icon == null ? null : Emoji(icon, size: 20),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 130),
              child: Text(label, overflow: TextOverflow.ellipsis),
            ),
            const Icon(Icons.expand_more_rounded, size: 18),
          ],
        ),
        onPressed: () => ctl.isOpen ? ctl.close() : ctl.open(),
      ),
      menuChildren: [
        for (final o in options)
          MenuItemButton(
            leadingIcon: o.$3 == null ? null : IconTile(icon: o.$3!, color: o.$4, size: 28),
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
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<TxKind>(
                    segments: const [
                      ButtonSegment(value: TxKind.expense, label: Text('Pengeluaran')),
                      ButtonSegment(value: TxKind.income, label: Text('Pendapatan')),
                      ButtonSegment(value: TxKind.transfer, label: Text('Transfer')),
                    ],
                    selected: {d.kind},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => setState(() {
                      d.kind = s.first;
                      _fixCategory();
                    }),
                  ),
                  const SizedBox(height: 12),
                  if (d.kind == TxKind.transfer)
                    Row(
                      children: [
                        Expanded(child: accountPicker('Dari akun', d.accountId, (v) => setState(() => d.accountId = v))),
                        const SizedBox(width: 8),
                        Expanded(child: accountPicker('Ke akun', d.toAccountId, (v) => setState(() => d.toAccountId = v))),
                      ],
                    )
                  else
                    SizedBox(
                      height: MediaQuery.sizeOf(context).height < 700 ? 100 : 182,
                      child: GridView.builder(
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 84, mainAxisExtent: 82, crossAxisSpacing: 6, mainAxisSpacing: 6),
                        itemCount: cats.length,
                        itemBuilder: (_, i) {
                          final c = cats[i];
                          final on = c.id == d.categoryId;
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => setState(() => d.categoryId = c.id),
                            child: Container(
                              decoration: BoxDecoration(
                                color: on ? Color(c.color).withValues(alpha: .45) : null,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: on ? Color(c.color) : Colors.transparent, width: 2),
                              ),
                              padding: const EdgeInsets.all(4),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  AnimatedScale(
                                    scale: on ? 1.08 : 1,
                                    duration: const Duration(milliseconds: 160),
                                    child: IconTile(icon: c.icon, color: c.color, size: 46),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (d.kind != TxKind.transfer)
                        menuChip<String>(
                          label: acc?.name ?? 'Pilih akun',
                          icon: acc?.icon ?? 'wallet',
                          options: [for (final a in r.accounts) (a.id, a.name, a.icon, a.color)],
                          on: (v) => setState(() => d.accountId = v),
                        ),
                      menuChip<String>(
                        label: book?.name ?? 'Buku',
                        icon: book?.icon ?? 'book',
                        options: [for (final b in r.books.where((b) => !b.archived || b.id == d.bookId)) (b.id, b.name, b.icon, b.color)],
                        on: (v) => setState(() => d.bookId = v),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.calendar_month_rounded, size: 18),
                        label: Text(fdate(d.occurredAt)),
                        onPressed: () async {
                          final p = await showDatePicker(context: context, initialDate: d.occurredAt, firstDate: DateTime(2000), lastDate: DateTime(2100));
                          if (p != null) setState(() => d.occurredAt = DateTime(p.year, p.month, p.day, d.occurredAt.hour, d.occurredAt.minute));
                        },
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.schedule_rounded, size: 18),
                        label: Text(ftime(d.occurredAt)),
                        onPressed: () async {
                          final p = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(d.occurredAt));
                          if (p != null) setState(() => d.occurredAt = DateTime(d.occurredAt.year, d.occurredAt.month, d.occurredAt.day, p.hour, p.minute));
                        },
                      ),
                      FilterChip(label: const Text('Bookmark'), avatar: const Icon(Icons.star_rounded, size: 18), selected: d.bookmarked, onSelected: (v) => setState(() => d.bookmarked = v)),
                      if (d.kind == TxKind.expense)
                        FilterChip(
                          label: const Text('Reimburse'),
                          avatar: const Icon(Icons.business_center_rounded, size: 18),
                          selected: d.reimburse > 0,
                          onSelected: (v) => setState(() => d.reimburse = v ? 1 : 0),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: memo,
                    maxLength: 120,
                    decoration: const InputDecoration(labelText: 'Catatan', hintText: 'Contoh: makan siang', counterText: ''),
                  ),
                ],
              ),
            ),
          ),
          // Keypad & tombol simpan selalu terlihat di bawah, konten di atasnya bisa digulir.
          Container(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            decoration: BoxDecoration(
              color: context.c.bg,
              borderRadius: context.wide ? const BorderRadius.vertical(bottom: Radius.circular(26)) : null,
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .05), blurRadius: 12, offset: const Offset(0, -4))],
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: context.c.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: color.withValues(alpha: .35), width: 2),
                    ),
                    child: Row(
                      children: [
                        if (d.kind != TxKind.transfer && r.category(d.categoryId) != null) ...[Emoji(r.category(d.categoryId)!.icon, size: 30), const SizedBox(width: 10)],
                        Expanded(
                          child: Text(
                            expr.isEmpty ? 'Ketik jumlah' : expr,
                            style: TextStyle(color: context.c.mute, fontWeight: FontWeight.w700),
                          ),
                        ),
                        Flexible(
                          flex: 3,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              '${r.settings.currencySymbol} ${m.num(evalExpression(expr))}',
                              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: color),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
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
                                    color: '+−×÷⌫'.contains(k) ? context.c.soft : context.c.surface,
                                    elevation: 1,
                                    shadowColor: Colors.black26,
                                    borderRadius: BorderRadius.circular(16),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(16),
                                      onTap: () => press(k),
                                      child: Center(
                                        child: k == '⌫' ? const Icon(Icons.backspace_rounded, semanticLabel: 'Hapus') : Text(k, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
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
                          icon: Icon(Icons.delete_rounded, color: context.c.expense),
                          label: const Text('Hapus'),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            backgroundColor: d.kind == TxKind.transfer ? null : color,
                            foregroundColor: d.kind == TxKind.transfer ? null : Colors.white,
                          ),
                          onPressed: save,
                          icon: const Icon(Icons.check_rounded),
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
