/// Kilas balik tahunan: angka dan kebiasaan menarik dari catatan setahun.
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart';
import 'game.dart';

class YearRecap {
  const YearRecap({
    required this.year,
    required this.count,
    required this.daysRecorded,
    required this.bestStreak,
    required this.income,
    required this.spent,
    required this.monthly,
    required this.topCategories,
    required this.biggest,
    required this.favorite,
    required this.favoriteCount,
    required this.favoriteTotal,
    required this.freeDays,
    required this.prevSpent,
  });
  final int year, count, daysRecorded, bestStreak, income, spent;

  /// Pengeluaran per bulan (12 angka).
  final List<int> monthly;

  /// Kategori utama terbesar: (id, jumlah).
  final List<(String?, int)> topCategories;
  final Txn? biggest;

  /// Catatan yang paling sering ditulis, mis. "es kopi susu".
  final String? favorite;
  final int favoriteCount, favoriteTotal;

  /// Hari tanpa belanja sejak catatan pertama tahun itu.
  final int freeDays;

  /// Pengeluaran tahun sebelumnya, sampai tanggal yang sama bila tahun ini
  /// masih berjalan (0 = tidak ada catatannya).
  final int prevSpent;

  int get saved => income - spent;
  double get savingRate => income <= 0 ? 0 : saved / income;
  int get priciestMonth {
    var k = 0;
    for (var i = 1; i < 12; i++) {
      if (monthly[i] > monthly[k]) k = i;
    }
    return k;
  }

  /// Cukup catatan untuk diceritakan.
  bool get ready => count >= 10 && spent > 0;
}

/// Kilas balik [year] dari catatan pribadi (buku usaha tidak ikut).
YearRecap yearRecap(Repository r, int year, DateTime now) {
  final biz = {
    for (final b in r.books)
      if (b.business) b.id,
  };
  final from = DateTime(year), to = DateTime(year + 1);
  final mine = <Txn>[];
  var prevSpent = 0;
  // Tahun yang masih berjalan dibandingkan sampai tanggal yang sama saja.
  final prevUntil = year == now.year
      // 29 Februari dibandingkan sampai 28 Februari, bukan 1 Maret.
      ? addMonths(
          dayOf(now),
          -12,
        ).add(const Duration(hours: 23, minutes: 59, seconds: 59))
      : from;
  for (final t in r.allTxns) {
    if (biz.contains(t.bookId)) continue;
    final y = t.occurredAt.year;
    if (y == year && !t.occurredAt.isAfter(now)) {
      mine.add(t);
    } else if (y == year - 1 &&
        t.kind == TxKind.expense &&
        t.personal &&
        t.occurredAt.isBefore(prevUntil)) {
      prevSpent += t.amount;
    }
  }
  final monthly = List.filled(12, 0);
  final days = <DateTime>{}, spendDays = <DateTime>{};
  final names = <String, (String, int, int)>{};
  Txn? biggest;
  DateTime? first;
  for (final t in mine) {
    final d = dayOf(t.occurredAt);
    days.add(d);
    if (first == null || d.isBefore(first)) first = d;
    if (t.kind != TxKind.expense || !t.personal) continue;
    spendDays.add(d);
    monthly[d.month - 1] += t.amount;
    if (biggest == null || t.amount > biggest.amount) biggest = t;
    // Tagihan otomatis bukan kebiasaan, jadi tidak ikut "paling sering".
    if (t.recurringId != null) continue;
    final memo = t.memo
        .replaceAll(RegExp(r'#\S+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (memo.isEmpty) continue;
    final k = memo.toLowerCase();
    final (n, c, s) = names[k] ?? (memo, 0, 0);
    names[k] = (n, c + 1, s + t.amount);
  }
  (String, int, int)? fav;
  for (final v in names.values) {
    if (v.$2 >= 3 && (fav == null || v.$2 > fav.$2)) fav = v;
  }
  final top = rollUp(
    byCategory(mine, TxKind.expense),
    r.parentMap,
  ).entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final today = DateTime(now.year, now.month, now.day);
  final stop = today.isBefore(to) ? today : to;
  var free = 0;
  if (first != null) {
    for (
      var d = first.isBefore(from) ? from : first;
      d.isBefore(stop);
      d = DateTime(d.year, d.month, d.day + 1)
    ) {
      if (!spendDays.contains(d)) free++;
    }
  }
  return YearRecap(
    year: year,
    count: mine.length,
    daysRecorded: days.length,
    bestStreak: recordStreak(
      mine,
      now,
      free: r.freeDays.where((d) => d.year == year),
    ).best,
    income: sumKind(mine, TxKind.income),
    spent: sumKind(mine, TxKind.expense),
    monthly: monthly,
    topCategories: [for (final e in top.take(3)) (e.key, e.value)],
    biggest: biggest,
    favorite: fav?.$1,
    favoriteCount: fav?.$2 ?? 0,
    favoriteTotal: fav?.$3 ?? 0,
    freeDays: free,
    prevSpent: prevSpent,
  );
}

/// Tahun yang ditawarkan di Beranda: tahun ini mulai 15 Desember, tahun lalu
/// sampai akhir Januari. Null di luar musimnya.
int? recapSeason(DateTime now) {
  if (now.month == 12 && now.day >= 15) return now.year;
  if (now.month == 1) return now.year - 1;
  return null;
}
