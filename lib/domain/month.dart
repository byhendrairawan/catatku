/// Ringkasan bulan berjalan untuk Beranda, widget, bot, dan asisten. Satu
/// pintu supaya angka "aman dibelanjakan" sama di semua tempat.
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'arisan.dart';
import 'calc.dart';
import 'vehicle.dart';

/// Kewajiban yang masih harus dibayar sampai akhir [range]: tagihan berulang,
/// cicilan, iuran arisan, dan utang yang jatuh tempo. Tagihan hari ini sudah tercatat
/// otomatis sebagai pengeluaran, jadi yang dihitung mulai besok.
int reservedUntil(Repository r, DateRange range, DateTime now) {
  final sel = r.book(r.settings.selectedBookId);
  final bookId = sel == null || sel.deleted ? null : sel.id;
  final today = DateTime(now.year, now.month, now.day);
  final left = range.end.difference(today).inHours / 24;
  var sum = 0;
  if (left > 0) {
    for (final u in upcomingBills(
      r.recurring.where((x) => bookId == null || x.bookId == bookId),
      now,
      days: left.round(),
    )) {
      if (u.date.isAfter(today) && !dayOf(u.date).isAfter(range.end)) {
        sum += u.rule.amount;
      }
    }
  }
  // Utang tidak punya buku; di buku usaha tidak ikut dihitung.
  if (bookId != null && sel!.business) return sum;
  for (final d in r.debts) {
    if (d.kind != DebtKind.owe || d.settled) continue;
    // Yang sudah lewat tempo juga masih harus dibayar, termasuk beberapa
    // cicilan yang menunggak sekaligus.
    if (d.isInstallment) {
      var owed = d.remaining;
      for (var n = d.paidCount + 1; n <= d.tenor && owed > 0; n++) {
        if (dayOf(installmentDate(d, n)).isAfter(range.end)) break;
        final pay = d.installment < owed ? d.installment : owed;
        sum += pay;
        owed -= pay;
      }
    } else if (d.due != null && !dayOf(d.due!).isAfter(range.end)) {
      sum += d.remaining;
    }
  }
  for (final x in arisanUnpaid(r, today, range.end)) {
    sum += x.arisan.amount;
  }
  return sum;
}

/// Insight periode berjalan untuk buku yang dipilih.
MonthInsight currentMonthInsight(Repository r, DateTime now) {
  final s = r.settings;
  DateRange range(int off) => periodRange(
    PeriodType.month,
    off,
    now,
    monthStart: s.monthStart,
    weekStart: s.weekStart,
  );
  final cur = range(0), prev = range(-1);
  final sel = r.book(s.selectedBookId)?.deleted == false
      ? s.selectedBookId
      : null;
  final monthly = overallMonthlyBudget(r.budgets, sel);
  return monthInsight(
    r.txnsBetween(prev.start, cur.end),
    cur,
    prev,
    now,
    budget: monthly != null && monthly > 0 ? monthly : null,
    reserved: reservedUntil(r, cur, now),
  );
}
