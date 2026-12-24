/// Ringkasan bulan berjalan untuk Beranda, widget, bot, dan asisten. Satu
/// pintu supaya angka "aman dibelanjakan" sama di semua tempat.
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart';
import 'vehicle.dart';

/// Kewajiban yang masih harus dibayar sampai akhir [range]: tagihan berulang,
/// cicilan, dan utang yang jatuh tempo. Tagihan hari ini sudah tercatat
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
    final due = d.isInstallment ? nextInstallmentDue(d) : d.due;
    // Yang sudah lewat tempo juga masih harus dibayar.
    if (due == null || dayOf(due).isAfter(range.end)) continue;
    sum += d.isInstallment
        ? (d.installment < d.remaining ? d.installment : d.remaining)
        : d.remaining;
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
