/// Cerita satu bulan dalam beberapa slide: masuk dan keluar, kategori
/// terbesar, hari paling boros, hari tanpa belanja, dan dibanding bulan lalu.
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart';
import 'visuals.dart';

class MonthStory {
  const MonthStory({
    required this.range,
    required this.income,
    required this.spent,
    required this.count,
    required this.top,
    required this.bigDay,
    required this.bigDayAmount,
    required this.quietDays,
    required this.days,
    required this.prevSpent,
    required this.place,
    required this.placeCount,
  });

  final DateRange range;
  final int income, spent, count;

  /// Kategori utama terbesar; null bila belum ada belanja.
  final FlowNode? top;

  /// Hari dengan belanja terbesar.
  final DateTime? bigDay;
  final int bigDayAmount;

  /// Hari tanpa belanja dari [days] hari yang sudah lewat di bulan itu.
  final int quietDays, days;

  /// Belanja bulan sebelumnya (0 bila belum ada).
  final int prevSpent;

  /// Tempat yang paling sering, dari catatan transaksi.
  final String place;
  final int placeCount;

  int get left => income - spent;
  double? get change => prevSpent <= 0 ? null : spent / prevSpent - 1;
  double get topShare => top == null || spent <= 0 ? 0 : top!.amount / spent;
  bool get isEmpty => count == 0;
}

/// Cerita bulan ke-[offset] (0 = bulan ini, -1 = bulan lalu).
MonthStory monthStory(Repository r, DateTime now, {int offset = -1}) {
  final start = r.settings.monthStart;
  final range = periodRange(PeriodType.month, offset, now, monthStart: start);
  final prev = periodRange(
    PeriodType.month,
    offset - 1,
    now,
    monthStart: start,
  );
  final biz = {for (final b in r.books.where((b) => b.business)) b.id};
  var income = 0, spent = 0, count = 0, prevSpent = 0;
  final perDay = <DateTime, int>{};
  final places = <String, (String, int)>{};
  for (final t in r.allTxns) {
    if (dayOf(t.occurredAt).isBefore(prev.start)) break; // urut turun
    if (!t.personal || biz.contains(t.bookId)) continue;
    if (prev.contains(t.occurredAt)) {
      if (t.kind == TxKind.expense) prevSpent += t.amount;
      continue;
    }
    if (!range.contains(t.occurredAt)) continue;
    if (t.kind == TxKind.income) {
      income += t.amount;
      count++;
    } else if (t.kind == TxKind.expense) {
      spent += t.amount;
      count++;
      final d = dayOf(t.occurredAt);
      perDay[d] = (perDay[d] ?? 0) + t.amount;
      final name = t.memo.trim();
      if (name.isNotEmpty) {
        final k = name.toLowerCase();
        final was = places[k]?.$1;
        // Tulisan yang memakai huruf besar lebih enak dibaca.
        final shown = was == null || (was == k && name != k) ? name : was;
        places[k] = (shown, (places[k]?.$2 ?? 0) + 1);
      }
    }
  }
  final today = dayOf(now);
  final last = range.end.isAfter(today) ? today : range.end;
  final days = last.isBefore(range.start)
      ? 0
      : last.difference(range.start).inDays + 1;
  DateTime? big;
  var bigAmount = 0;
  for (final e in perDay.entries) {
    if (e.value > bigAmount) {
      big = e.key;
      bigAmount = e.value;
    }
  }
  var place = '', placeCount = 0;
  for (final (name, n) in places.values) {
    if (n > placeCount) {
      place = name;
      placeCount = n;
    }
  }
  final tops = rootTotals(r, TxKind.expense, range);
  return MonthStory(
    range: range,
    income: income,
    spent: spent,
    count: count,
    top: tops.firstOrNull,
    bigDay: big,
    bigDayAmount: bigAmount,
    quietDays: days - perDay.length,
    days: days,
    prevSpent: prevSpent,
    place: placeCount >= 2 ? place : '',
    placeCount: placeCount,
  );
}
