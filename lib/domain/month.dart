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
  final left = daysBetween(today, range.end);
  final biz = bookId == null ? businessOnly(r) : const <String>{};
  var sum = 0;
  {
    // Hari terakhir periode pun tagihan yang nominalnya ditanya dulu tetap
    // disisihkan sampai dicatat.
    for (final u in upcomingBills(
      r.recurring.where(
        (x) =>
            x.kind == TxKind.expense &&
            (bookId == null ? !biz.contains(x.bookId) : x.bookId == bookId),
      ),
      now,
      days: left < 0 ? 0 : left,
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

/// Bagian [reservedUntil] yang berupa pokok uang pinjaman. Mengembalikannya
/// bukan belanja, jadi tidak menambah perkiraan belanja akhir periode.
int loanDueUntil(Repository r, DateRange range) {
  if (r.book(r.settings.selectedBookId) case final b?
      when !b.deleted && b.business) {
    return 0;
  }
  final cash = {
    for (final t in r.allTxns)
      if (t.kind == TxKind.income) ?t.loanOf,
  };
  return [
    for (final d in r.debts)
      if (d.kind == DebtKind.owe &&
          !d.settled &&
          !d.isInstallment &&
          cash.contains(d.id) &&
          d.due != null &&
          !dayOf(d.due!).isAfter(range.end))
        d.remaining,
  ].fold(0, (a, v) => a + v);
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

/// Catatan buku yang dipilih. Saat semua buku ditampilkan, buku usaha tidak
/// ikut: omzet dan modal dagang bukan pemasukan dan belanja pribadi. Dipakai
/// di Beranda, Statistik, dan asisten supaya angkanya sama.
List<Txn> shownTxns(Repository r) =>
    r.memo('shown:${r.settings.selectedBookId}', () => _shown(r, r.txns));

/// Seperti [shownTxns] untuk tanggal [from] sampai [to] (inklusif).
List<Txn> shownBetween(Repository r, DateTime from, DateTime to) =>
    _shown(r, r.txnsBetween(from, to));

List<Txn> _shown(Repository r, List<Txn> list) {
  final sel = r.book(r.settings.selectedBookId);
  if (sel != null && !sel.deleted) return list;
  final biz = businessOnly(r);
  if (biz.isEmpty) return list;
  return [
    for (final t in list)
      if (!biz.contains(t.bookId)) t,
  ];
}

/// Pokok pinjaman yang keluar dari dompet selama [range], dikurangi yang
/// masuk. Bukan belanja, tetapi uangnya tidak bisa dibelanjakan lagi. Dengan
/// anggaran ([budgeted]) hanya pembayaran utang yang dihitung, karena sebelum
/// dibayar utangnya sudah disisihkan dari anggaran itu.
int loanFlow(Iterable<Txn> txns, DateRange range, {bool budgeted = false}) {
  var sum = 0;
  for (final t in txns) {
    if (t.deleted || !t.loan || !range.contains(t.occurredAt)) continue;
    if (t.kind == TxKind.expense) {
      if (!budgeted || t.loanOf == null) sum += t.amount;
    } else if (!budgeted) {
      sum -= t.amount;
    }
  }
  return sum;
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
MonthInsight currentMonthInsight(Repository r, DateTime now) => r.memo(
  // Beranda, widget, asisten, dan bot memanggil ini berdekatan; hitungannya
  // menyisir semua catatan, jadi disimpan sampai data atau menitnya berubah.
  'insight:${r.settings.selectedBookId}:${r.settings.monthStart}:'
  '${r.settings.weekStart}:'
  '${now.year}-${now.month}-${now.day}-${now.hour}-${now.minute}',
  () => _currentMonthInsight(r, now),
);

MonthInsight _currentMonthInsight(Repository r, DateTime now) {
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
  final biz = sel == null ? businessOnly(r) : const <String>{};
  final monthly = overallMonthlyBudget(
    r.budgets,
    sel,
    books: [
      for (final b in r.books)
        if (!biz.contains(b.id)) b.id,
    ],
    // Sama dengan layar anggaran: sisa bulan lalu ikut bila bergulir.
    capOf: (b) => b.rollover ? r.usageOf(b, now).cap(b.limit) : b.limit,
  );
  var budget = monthly != null && monthly > 0 ? monthly : null;
  // Satu buku pribadi dilihat, tapi batasnya anggaran semua buku: belanja
  // buku lain juga memakai batas itu, jadi sisanya dikurangi belanja mereka.
  if (budget != null && sel != null && r.book(sel)?.business != true) {
    bool overall(Budget b) =>
        !b.deleted && b.cycle == Cycle.month && b.items.isEmpty;
    final shared = r.budgets.where((b) => overall(b) && b.bookId == null);
    if (!r.budgets.any((b) => overall(b) && b.bookId == sel) &&
        shared.isNotEmpty) {
      final b0 = shared.reduce((a, b) => b.limit > a.limit ? b : a);
      final all = r.usageOf(b0, now).spent;
      final mine = budgetUsage(
        b0,
        r.allBetween(cur.start, cur.end).where((t) => t.bookId == sel),
        now,
        monthStart: s.monthStart,
        weekStart: s.weekStart,
        parents: r.parentMap,
      ).spent;
      final others = all - mine;
      if (others > 0) budget = budget - others < 0 ? 0 : budget - others;
    }
  }
  // Iuran arisan sudah disisihkan lebih dulu, sama seperti tagihan.
  final arisan = arisanPayIds(r);
  final txns = shownBetween(r, prev.start, cur.end);
  return monthInsight(
    txns,
    cur,
    prev,
    now,
    budget: budget,
    reserved: reservedUntil(r, cur, now),
    loanDue: loanDueUntil(r, cur),
    // Anggaran adalah batas belanja, jadi menabung tidak menguranginya.
    setAside:
        loanFlow(txns, cur, budgeted: budget != null) +
        (budget != null || r.book(sel)?.business == true
            ? 0
            : goalsSetAside(r, cur)),
    paidAhead: arisan,
  );
}
