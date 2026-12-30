/// Membuka layar yang dimaksud oleh notifikasi yang diketuk.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/scope.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/calc.dart';
import '../../domain/credit_card.dart' show cardBills;
import '../../domain/reminders.dart' show baseKey, keyDay;
import '../../domain/salary.dart' show salaryStateOf;
import '../../domain/vehicle.dart' show nextInstallmentDue;
import '../widgets/common.dart';
import 'arisan_sheet.dart';
import 'asset_sheets.dart';
import 'bill_pay.dart';
import '../../domain/invest_income.dart';
import 'invest_trade_sheet.dart';
import 'invest_detail.dart';
import 'level_sheet.dart';
import 'budget_sheets.dart';
import 'recurring_sheets.dart';
import 'goal_sheets.dart';
import 'debt_sheets.dart';
import 'salary_pay_sheet.dart';
import 'tax_sheet.dart';
import 'txn_editor.dart';
import 'vehicles.dart';
import 'watch_sheet.dart';

/// [key] adalah kunci pengingat, misalnya `inst:<id utang>:2026-12-28` (lihat
/// planReminders). Yang datanya sudah tidak ada cukup membuka aplikasi.
/// [paid]: tombol "Sudah dibayar" yang ditekan, jadi yang dibuka lembar
/// pembayarannya dengan jumlah yang sudah terisi.
void openNotice(BuildContext context, String key, {bool paid = false}) {
  final r = context.repo;
  key = baseKey(key);
  final part = key.split(':');
  final id = part.length > 1 ? part[1] : '';
  // Pengingat bisa diketuk lama setelah tampil: datanya mungkin sudah dihapus.
  T? find<T extends Entity>(String table) {
    final e = r.byId(table, id);
    return e is T && !e.deleted ? e : null;
  }

  switch (part.first) {
    case 'daily':
      openTxnEditor(context);
    case 'week':
      final x = find<Goal>(tGoals);
      x == null
          ? openGoals(context)
          : showPanel(context, (_) => GoalDetail(x.id));
    case 'bill':
      final x = find<RecurringRule>(tRecurring);
      if (x == null) {
        openBills(context);
      } else if (paid && _settled(x.nextDate, key)) {
        toast(context, 'Sudah tercatat');
      } else if ((x.ask || paid) && x.active) {
        openBillPay(context, x);
      } else {
        showPanel(context, (_) => RecurringEditor(existing: x));
      }
    case 'inst' || 'debt':
      final x = find<Debt>(tDebts);
      if (x == null || x.settled || x.kind == DebtKind.lend) {
        openDebts(context);
      } else if (paid &&
          x.isInstallment &&
          _settled(nextInstallmentDue(x), key)) {
        toast(context, 'Sudah tercatat');
      } else {
        openDebtPay(context, x);
      }
    case 'card':
      final due = cardBills(
        r.accounts,
        r.allTxns,
        DateTime.now(),
      ).where((c) => c.account.id == id).firstOrNull;
      // Sudah lunas: tidak ada yang perlu dibayar.
      if (due == null) {
        if (paid) toast(context, 'Tagihannya sudah lunas');
        return;
      }
      openTxnEditor(
        context,
        kind: TxKind.transfer,
        toAccountId: id,
        amount: due.amount,
      );
    case 'arisan':
      openArisans(context);
    case 'gaji':
      final x = find<Salary>(tSalaries);
      if (x == null) {
        openSalaries(context);
      } else if (salaryStateOf(r, x).done) {
        openSalary(context, x.id);
      } else {
        openSalaryReceive(context, x);
      }
    case 'tax' || 'plate' || 'service':
      if (find<Vehicle>(tVehicles) case final x?) openVehicle(context, x);
    case 'invest':
      if (find<Investment>(tInvestments) case final x?) {
        openInvestment(context, x);
      }
    case 'kupon':
      if (find<Investment>(tInvestments) case final x?) {
        final c = couponToRecord(x, DateTime.now());
        c == null
            ? openInvestment(context, x)
            : openTrade(
                context,
                x,
                kind: TradeKind.income,
                amount: c.gross,
                fee: c.tax,
              );
      }
    case 'nabung':
      if (find<Investment>(tInvestments) case final x?) {
        x.planAmount == 0 || boughtThisMonth(x, DateTime.now())
            ? openInvestment(context, x)
            : openTrade(context, x, amount: x.planAmount);
      }
    case 'warranty':
      if (find<OwnedAsset>(tAssets) case final x?) openAsset(context, x);
    case 'level':
      // Diketuk setelah bulannya berganti: laporannya bulan yang lalu.
      final day = DateTime.tryParse(part.last);
      final s = r.settings;
      final off =
          day == null ||
              periodRange(
                PeriodType.month,
                0,
                DateTime.now(),
                monthStart: s.monthStart,
              ).contains(day)
          ? 0
          : -1;
      openSpendLevel(context, offset: off);
    case 'spt':
      openTaxRecap(context);
    case 'watch':
      openWatch(context);
    case 'budget':
      openBudgets(context);
  }
}

/// Yang diingatkan [key] jatuh tempo sehari setelah pengingatnya. Bila jadwal
/// berikutnya [next] sudah melewati hari itu, yang diingatkan sudah dicatat:
/// jangan sampai tagihan bulan depan ikut terbayar.
bool _settled(DateTime? next, String key) {
  final day = keyDay(key);
  if (day == null || next == null) return false;
  return dayOf(next).isAfter(DateTime(day.year, day.month, day.day + 1));
}
