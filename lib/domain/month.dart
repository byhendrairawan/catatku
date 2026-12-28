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
  final biz = bookId == null ? businessOnly(r) : const <String>{};
  var sum = 0;
  if (left > 0) {
    for (final u in upcomingBills(
      r.recurring.where(
        (x) =>
            x.kind == TxKind.expense &&
            (bookId == null ? !biz.contains(x.bookId) : x.bookId == bookId),
      ),
      now,
      days: left.round(),
    )) {
      if ((u.rule.ask || u.date.isAfter(today)) &&
          !dayOf(u.date).isAfter(range.end)) {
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
      for (final x in installmentsLeft(d)) {
        if (dayOf(x.date).isAfter(range.end)) break;
        sum += x.pay;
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

/// Buku usaha yang tidak ikut hitungan pribadi saat semua buku ditampilkan.
/// Kosong bila bukunya hanya buku usaha, supaya angkanya tidak hilang semua.
Set<String> businessOnly(Repository r) {
  final live = r.books.where((b) => !b.deleted);
  if (live.every((b) => b.business)) return const {};
  return {
    for (final b in live)
      if (b.business) b.id,
  };
}

/// Uang yang disisihkan untuk target tabungan selama [range], dikurangi yang
/// ditarik kembali. Hanya setoran yang diambil dari dompet: "sudah terkumpul"
/// yang diisi saat membuat target adalah uang lama.
int goalsSetAside(Repository r, DateRange range) {
  var sum = 0;
  for (final g in r.goals) {
    for (final d in g.deposits) {
      if (d.accountId != null && range.contains(d.at)) sum += d.amount;
    }
  }
  return sum;
}

/// Uang target yang masih tersimpan di tiap dompet (id dompet, jumlah).
Map<String, int> goalMoneyByAccount(Iterable<Goal> goals) {
  final out = <String, int>{};
  for (final g in goals) {
    for (final e in g.byAccount.entries) {
      out.update(e.key, (v) => v + e.value, ifAbsent: () => e.value);
    }
  }
  return out;
}

/// Insight periode berjalan untuk buku yang dipilih. Bila semua buku yang
/// ditampilkan, buku usaha tidak ikut: omzet bukan jatah belanja pribadi.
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
  final budget = monthly != null && monthly > 0 ? monthly : null;
  final biz = sel == null ? businessOnly(r) : const <String>{};
  // Iuran arisan sudah disisihkan lebih dulu, sama seperti tagihan.
  final arisan = arisanPayIds(r);
  final txns = r.txnsBetween(prev.start, cur.end);
  return monthInsight(
    biz.isEmpty
        ? txns
        : [
            for (final t in txns)
              if (!biz.contains(t.bookId)) t,
          ],
    cur,
    prev,
    now,
    budget: budget,
    reserved: reservedUntil(r, cur, now),
    // Anggaran adalah batas belanja, jadi menabung tidak menguranginya.
    setAside: budget != null || r.book(sel)?.business == true
        ? 0
        : goalsSetAside(r, cur),
    paidAhead: arisan,
  );
}
