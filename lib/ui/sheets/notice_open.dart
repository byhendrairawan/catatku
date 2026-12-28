/// Membuka layar yang dimaksud oleh notifikasi yang diketuk.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/scope.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/calc.dart';
import '../../domain/extras.dart' show cardBills;
import '../widgets/common.dart';
import 'arisan_sheet.dart';
import 'asset_sheets.dart';
import 'bill_pay.dart';
import 'invest_sheets.dart';
import 'level_sheet.dart';
import 'managers.dart';
import 'plans.dart';
import 'tax_sheet.dart';
import 'txn_editor.dart';
import 'vehicles.dart';

/// [key] adalah kunci pengingat, misalnya `inst:<id utang>:2026-12-28` (lihat
/// planReminders). Yang datanya sudah tidak ada cukup membuka aplikasi.
void openNotice(BuildContext context, String key) {
  final r = context.repo;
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
    case 'bill':
      final x = find<RecurringRule>(tRecurring);
      if (x == null) {
        openBills(context);
      } else if (x.ask && x.active) {
        openBillPay(context, x);
      } else {
        showPanel(context, (_) => RecurringEditor(existing: x));
      }
    case 'inst' || 'debt':
      final x = find<Debt>(tDebts);
      if (x == null || x.settled || x.kind == DebtKind.lend) {
        openDebts(context);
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
      if (due == null) return;
      openTxnEditor(
        context,
        kind: TxKind.transfer,
        toAccountId: id,
        amount: due.amount,
      );
    case 'arisan':
      openArisans(context);
    case 'tax' || 'plate' || 'service':
      if (find<Vehicle>(tVehicles) case final x?) openVehicle(context, x);
    case 'invest':
      if (find<Investment>(tInvestments) case final x?) {
        openInvestment(context, x);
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
    case 'budget':
      openBudgets(context);
  }
}
