import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/calc.dart';
import '../widgets/common.dart';

Future<void> openTxnEditor(BuildContext context, {Txn? existing, TxKind? kind, DateTime? date}) =>
    showPanel(context, (ctx) => TxnEditor(existing: existing, presetKind: kind, presetDate: date));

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
          items: [for (final a in r.accounts) DropdownMenuItem(value: a.id, child: Text(a.name, overflow: TextOverflow.ellipsis))],
          onChanged: on,
        );
    return Focus(
      focusNode: focus,
      autofocus: true,
      onKeyEvent: onKey,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHeader(isNew ? 'Catat transaksi' : 'Ubah transaksi'),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
                Row(children: [
                  Expanded(child: accountPicker('Dari akun', d.accountId, (v) => setState(() => d.accountId = v))),
                  const SizedBox(width: 8),
                  Expanded(child: accountPicker('Ke akun', d.toAccountId, (v) => setState(() => d.toAccountId = v))),
                ])
              else
                SizedBox(
                  height: 190,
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
                              color: on ? context.c.surface : null,
                              borderRadius: BorderRadius.circular(14),
                              border: on ? Border.all(color: Theme.of(context).colorScheme.onSurface, width: 2) : null),
                          padding: const EdgeInsets.all(4),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            IconTile(icon: c.icon, color: c.color, size: 42),
                            const SizedBox(height: 4),
                            Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                          ]),
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: context.c.surface, borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  Expanded(child: Text(expr.isEmpty ? 'Ketik jumlah' : expr, style: TextStyle(color: context.c.mute, fontWeight: FontWeight.w700))),
                  Text('${r.settings.currencySymbol} ${m.num(evalExpression(expr))}', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: color)),
                ]),
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (d.kind != TxKind.transfer) SizedBox(width: 200, child: accountPicker('Akun', d.accountId, (v) => setState(() => d.accountId = v))),
                SizedBox(
                  width: 200,
                  child: DropdownButtonFormField<String>(
                    initialValue: d.bookId,
                    decoration: const InputDecoration(labelText: 'Buku'),
                    items: [for (final b in r.books.where((b) => !b.archived || b.id == d.bookId)) DropdownMenuItem(value: b.id, child: Text(b.name))],
                    onChanged: (v) => setState(() => d.bookId = v ?? d.bookId),
                  ),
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
                  FilterChip(label: const Text('Reimburse'), avatar: const Icon(Icons.business_center_rounded, size: 18), selected: d.reimburse > 0, onSelected: (v) => setState(() => d.reimburse = v ? 1 : 0)),
              ]),
              const SizedBox(height: 10),
              TextField(controller: memo, maxLength: 120, decoration: const InputDecoration(labelText: 'Catatan', hintText: 'Contoh: makan siang', counterText: '')),
              const SizedBox(height: 10),
              GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.9,
                children: [
                  for (final k in ['7', '8', '9', '⌫', '4', '5', '6', '+', '1', '2', '3', '−', '000', '0', '×', '÷'])
                    Material(
                      color: context.c.surface,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => press(k),
                        child: Center(
                          child: k == '⌫'
                              ? const Icon(Icons.backspace_rounded, semanticLabel: 'Hapus')
                              : Text(k, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(children: [
                if (!isNew) ...[
                  OutlinedButton.icon(onPressed: delete, icon: Icon(Icons.delete_rounded, color: context.c.expense), label: const Text('Hapus')),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: d.kind == TxKind.transfer ? null : color, foregroundColor: d.kind == TxKind.transfer ? null : Colors.white),
                    onPressed: save,
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Simpan'),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }
}

