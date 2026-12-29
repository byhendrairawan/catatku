/// Tagihan yang jumlahnya berubah-ubah: jumlahnya diisi saat jatuh tempo.
/// Juga dipakai untuk mencatat tagihan tetap lebih awal dari notifikasinya.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/calc.dart';
import '../widgets/common.dart';
import 'recurring_sheets.dart' show RecurringEditor;
import 'form_parts.dart' show panelBody, parseAmount;
import 'input_parts.dart' show fmtInput, moneyField;

/// Mencatat jadwal berikutnya dari [rule] sebesar [amount], lalu memajukannya.
/// [skip] hanya memajukan. False bila sementara itu sudah dicatat di perangkat
/// lain ([due] bukan jadwal berikutnya lagi).
Future<bool> settleBill(
  Repository r,
  RecurringRule rule,
  DateTime due, {
  int amount = 0,
  String? accountId,
  bool skip = false,
}) async {
  final x = RecurringRule.fromJson(r.live(rule).toJson());
  if (x.deleted || dayOf(x.nextDate) != dayOf(due)) return false;
  final id = recurringTxnId(x.id, dayOf(x.nextDate));
  final t = skip
      ? null
      : Txn(
          id: id,
          bookId: r.book(x.bookId)?.deleted == false
              ? x.bookId
              : r.defaultBookId,
          kind: x.kind,
          amount: amount,
          categoryId: x.categoryId,
          accountId: accountId,
          occurredAt: DateTime.now(),
          memo: x.memo,
          recurringId: x.id,
        );
  // Jumlah terakhir menjadi perkiraan untuk berikutnya. Yang jumlahnya tetap
  // dibiarkan: bedanya kali ini belum tentu berlaku seterusnya.
  if (!skip && x.ask) x.amount = amount;
  nextTurn(x);
  await r.upsertAll([x, ?t]);
  return true;
}

Future<void> openBillPay(BuildContext c, RecurringRule rule) =>
    showPanel(c, maxWidth: 480, (_) => BillPaySheet(rule));

class BillPaySheet extends StatefulWidget {
  const BillPaySheet(this.rule, {super.key});
  final RecurringRule rule;
  @override
  State<BillPaySheet> createState() => _BillPaySheetState();
}

class _BillPaySheetState extends State<BillPaySheet> {
  late final due = dayOf(widget.rule.nextDate);
  late final amount = TextEditingController(text: fmtInput(widget.rule.amount));
  late String? account = _live(widget.rule.accountId)
      ? widget.rule.accountId
      : context.repo.mainAccount?.id;

  bool _live(String? id) => context.repo.accounts.any((a) => a.id == id);

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> _done({bool skip = false}) async {
    final v = parseAmount(amount.text);
    if (!skip && v <= 0) return toast(context, 'Isi jumlahnya');
    final ok = await settleBill(
      context.repo,
      widget.rule,
      due,
      amount: v,
      accountId: account,
      skip: skip,
    );
    if (!mounted) return;
    toast(
      context,
      !ok
          ? 'Sudah dicatat di perangkat lain'
          : skip
          ? 'Dilewati untuk kali ini'
          : 'Tersimpan',
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final x = widget.rule;
    final income = x.kind == TxKind.income;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          x.memo.isNotEmpty
              ? x.memo
              : r.category(x.categoryId)?.name ?? 'Tagihan',
          subtitle: 'Jatuh tempo ${fdate(due)}, ${dueLabel(due)}',
        ),
        panelBody([
          moneyField(
            context,
            amount,
            income ? 'Jumlah diterima' : 'Jumlah dibayar',
            helper: x.ask
                ? 'Terisi dari yang terakhir'
                : 'Jadwal berikutnya tetap otomatis',
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            icon: const Icon(PhB.caretDown, size: 16),
            initialValue: account,
            decoration: InputDecoration(
              labelText: income ? 'Ke dompet' : 'Dari dompet',
            ),
            items: [
              for (final a in r.accounts)
                DropdownMenuItem(value: a.id, child: Text(a.name)),
            ],
            onChanged: (v) => account = v,
          ),
          const SizedBox(height: 16),
          SheetAction(
            label: 'Catat',
            icon: PhB.check,
            onPressed: () => once(this, _done),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [
              LinkButton(
                'Lewati kali ini',
                onPressed: () => once(this, () => _done(skip: true)),
              ),
              LinkButton(
                'Ubah aturannya',
                onPressed: () {
                  final nav = Navigator.of(context);
                  nav.pop();
                  showPanel(nav.context, (_) => RecurringEditor(existing: x));
                },
              ),
            ],
          ),
          Text(
            'Dicatat dengan tanggal hari ini.',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.c.mute, fontSize: 13),
          ),
        ]),
      ],
    );
  }
}
