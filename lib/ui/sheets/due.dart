/// Baris tagihan bertanggal: dipakai Jadwal uang di Rencana, Tagihan mendatang
/// di Beranda, dan notifikasi yang diketuk.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/schedule.dart';
import '../widgets/common.dart';
import 'arisan_sheet.dart';
import 'bill_pay.dart';
import 'recurring_sheets.dart';
import 'debt_sheets.dart';
import 'txn_editor.dart';

/// Ikon, warna, dan nama satu tagihan.
(String, int, String) dueLook(Repository r, DueItem d) => switch (d) {
  BillDue(:final rule) => (
    r.category(rule.categoryId)?.icon ?? 'receipt',
    r.category(rule.categoryId)?.color ?? 0xFF1C7ED6,
    rule.memo.isNotEmpty
        ? rule.memo
        : r.category(rule.categoryId)?.name ?? 'Tagihan',
  ),
  DebtDue(:final debt, :final number) => (
    number == null ? 'handcoins' : 'credit',
    number == null ? 0xFFE8590C : 0xFF7048E8,
    number == null
        ? 'Utang ke ${debt.person}'
        : 'Cicilan ${debt.person} ke-$number',
  ),
  CardDue(:final account) => ('credit', 0xFFD6336C, 'Tagihan ${account.name}'),
  ArisanPayDue(:final arisan, :final round) => (
    'arisan',
    0xFFAE3EC9,
    'Arisan ${arisan.name} putaran ${round + 1}',
  ),
};

/// Membuka tempat membayar atau mengubah tagihan ini.
void openDue(BuildContext context, DueItem d) => switch (d) {
  // Yang jumlahnya ditanya boleh diisi lebih awal, asal jadwal berikutnya.
  BillDue(:final rule, :final date)
      when rule.ask && dayOf(date) == dayOf(rule.nextDate) =>
    openBillPay(context, rule),
  BillDue(:final rule) => showPanel(
    context,
    (_) => RecurringEditor(existing: rule),
  ),
  DebtDue(:final debt) => openDebtPay(context, debt),
  CardDue(:final account, :final amount) => openTxnEditor(
    context,
    kind: TxKind.transfer,
    toAccountId: account.id,
    amount: amount,
  ),
  ArisanPayDue() => openArisans(context),
};

class DueRow extends StatelessWidget {
  const DueRow(this.d, this.now, {super.key});
  final DueItem d;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final c = context.c;
    final d = this.d;
    final late = d.lateAt(now);
    final (icon, color, name) = dueLook(r, d);
    final amount = Text(
      moneyOf(context)(d.amount),
      style: const TextStyle(
        fontWeight: FontWeight.w600,
        fontFeatures: moneyFeatures,
      ),
    );
    final status = Text(
      dueLabel(d.date, now: now),
      style: TextStyle(fontSize: 13, color: late ? c.expense : c.mute),
    );
    final big = isBigText(context);
    // Di HP nominal sebaris dengan statusnya, supaya nama dapat lebar penuh.
    final slim = !big && !context.wide;
    return InkWell(
      borderRadius: context.look.small,
      onTap: () => openDue(context, d),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            _DateBox(d.date, late: late),
            const SizedBox(width: 10),
            if (!big) ...[
              IconTile(icon: icon, color: color, size: 40),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (slim)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        status,
                        const SizedBox(width: 10),
                        // Nominal raksasa mengecil, statusnya tetap utuh.
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: amount,
                          ),
                        ),
                      ],
                    )
                  else
                    status,
                  if (big) amount,
                ],
              ),
            ),
            if (!big && !slim) ...[const SizedBox(width: 10), amount],
          ],
        ),
      ),
    );
  }
}

/// Tanggal kecil seperti lembar kalender; merah bila sudah lewat.
class _DateBox extends StatelessWidget {
  const _DateBox(this.d, {required this.late});
  final DateTime d;
  final bool late;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final ink = late ? c.expense : c.ink;
    return Container(
      constraints: const BoxConstraints(minWidth: 42),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: context.look.small,
        border: Border.all(
          color: late ? c.expense.withValues(alpha: .5) : c.line,
        ),
      ),
      child: Column(
        children: [
          Text(
            bulan[d.month - 1],
            style: TextStyle(fontSize: 12, height: 1.2, color: ink),
          ),
          Text(
            '${d.day}',
            style: TextStyle(
              fontSize: 16,
              height: 1.2,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
        ],
      ),
    );
  }
}
