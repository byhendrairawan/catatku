/// Jadwal uang: semua yang harus dibayar dalam satu urutan tanggal, dari
/// tagihan rutin, cicilan, utang, kartu, sampai arisan.
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'arisan.dart';
import 'calc.dart';
import 'extras.dart';
import 'vehicle.dart';

sealed class DueItem {
  const DueItem(this.date, this.amount);
  final DateTime date;
  final int amount;
  bool lateAt(DateTime now) => dayOf(date).isBefore(dayOf(now));
}

/// Tagihan rutin; dicatat otomatis pada harinya.
class BillDue extends DueItem {
  const BillDue(this.rule, super.date, super.amount);
  final RecurringRule rule;
}

/// Cicilan (dengan nomornya) atau utang biasa ([number] null).
class DebtDue extends DueItem {
  const DebtDue(this.debt, super.date, super.amount, {this.number});
  final Debt debt;
  final int? number;
}

class CardDue extends DueItem {
  const CardDue(this.account, super.date, super.amount);
  final Account account;
}

class ArisanPayDue extends DueItem {
  const ArisanPayDue(this.arisan, this.round, super.date, super.amount);
  final Arisan arisan;
  final int round;
}

/// Yang harus dibayar sampai [days] hari ke depan, urut tanggal. Yang sudah
/// lewat tempo dan belum dibayar ikut di paling atas.
List<DueItem> moneySchedule(Repository r, DateTime now, {int days = 30}) {
  final end = DateTime(now.year, now.month, now.day + days);
  bool inside(DateTime d) => !dayOf(d).isAfter(end);
  final out = <DueItem>[
    for (final u in upcomingBills(r.recurring, now, days: days + 1))
      if (inside(u.date)) BillDue(u.rule, u.date, u.rule.amount),
    for (final c in cardBills(r.accounts, r.allTxns, now))
      if (inside(c.due)) CardDue(c.account, c.due, c.amount),
    for (final a in arisanDues(r, now))
      if (inside(a.date))
        ArisanPayDue(a.arisan, a.round, a.date, a.arisan.amount),
  ];
  for (final d in r.debts) {
    if (d.kind != DebtKind.owe || d.settled) continue;
    if (!d.isInstallment) {
      if (d.due != null && inside(d.due!)) {
        out.add(DebtDue(d, d.due!, d.remaining));
      }
      continue;
    }
    var left = d.remaining;
    for (var n = d.paidCount + 1; n <= d.tenor && left > 0; n++) {
      final date = installmentDate(d, n);
      if (!inside(date)) break;
      final pay = d.installment < left ? d.installment : left;
      out.add(DebtDue(d, date, pay, number: n));
      left -= pay;
    }
  }
  return out..sort((a, b) => a.date.compareTo(b.date));
}
