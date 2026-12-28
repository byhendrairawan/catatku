/// Membandingkan satu bulan dengan bulan lain per kategori utama.
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart';
import 'health.dart' show recordedFrom;
import 'month.dart';

enum CompareWith { previous, average, lastYear }

class CompareRow {
  const CompareRow(this.categoryId, this.now, this.before);
  final String? categoryId;
  final int now, before;
  int get diff => now - before;
}

class MonthCompare {
  const MonthCompare(this.range, this.days, this.rows, this.hasBefore);

  /// Bulan yang dilihat (utuh).
  final DateRange range;

  /// Banyak hari yang dibandingkan bila bulannya masih berjalan, 0 = penuh.
  final int days;

  /// Urut dari perubahan terbesar.
  final List<CompareRow> rows;

  /// Bulan pembandingnya punya catatan.
  final bool hasBefore;
  int get now => rows.fold(0, (a, r) => a + r.now);
  int get before => rows.fold(0, (a, r) => a + r.before);
  int get diff => now - before;
}

/// [offset] 0 = bulan ini, -1 = bulan lalu. Bulan yang masih berjalan
/// dibandingkan sampai hari yang sama, supaya tanggal 5 tidak dilawankan
/// dengan sebulan penuh.
MonthCompare compareMonths(
  Repository r,
  int offset,
  CompareWith against,
  DateTime now, {
  TxKind kind = TxKind.expense,
}) {
  DateRange month(int o) =>
      periodRange(PeriodType.month, o, now, monthStart: r.settings.monthStart);
  final cur = month(offset);
  final today = dayOf(now);
  final days = cur.contains(today) && cur.end != today
      ? cur.days.indexOf(today) + 1
      : 0;
  Map<String?, int> sum(DateRange x) {
    var end = x.end;
    if (days > 0) {
      final cut = DateTime(x.start.year, x.start.month, x.start.day + days - 1);
      if (cut.isBefore(end)) end = cut;
    }
    return rollUp(byCategory(shownBetween(r, x.start, end), kind), r.parentMap);
  }

  final first = shownTxns(r).lastOrNull?.occurredAt;
  var base = [
    for (final o in switch (against) {
      CompareWith.previous => [offset - 1],
      CompareWith.average => [offset - 1, offset - 2, offset - 3],
      CompareWith.lastYear => [offset - 12],
    })
      if (first != null && !month(o).end.isBefore(dayOf(first))) month(o),
  ];
  if (against == CompareWith.average) {
    // Bulan pertama yang baru setengah tercatat mengecilkan rata-ratanya.
    final whole = [
      for (final d in base)
        if (recordedFrom(r, d)) d,
    ];
    if (whole.isNotEmpty) base = whole;
  }
  final a = sum(cur);
  final b = <String?, int>{};
  for (final x in base) {
    for (final e in sum(x).entries) {
      b[e.key] = (b[e.key] ?? 0) + e.value;
    }
  }
  final rows = [
    for (final k in {...a.keys, ...b.keys})
      CompareRow(
        k,
        a[k] ?? 0,
        base.isEmpty ? 0 : ((b[k] ?? 0) / base.length).round(),
      ),
  ]..sort((x, y) => y.diff.abs().compareTo(x.diff.abs()));
  return MonthCompare(cur, days, rows, base.isNotEmpty);
}

/// Kategori yang paling mendorong perubahan total, searah dengan totalnya:
/// saat total naik hanya yang naik, saat turun hanya yang turun. Kosong bila
/// totalnya sama.
List<CompareRow> topChanges(
  Map<String?, int> now,
  Map<String?, int> before, {
  int max = 3,
}) {
  final rows = [
    for (final k in {...now.keys, ...before.keys})
      CompareRow(k, now[k] ?? 0, before[k] ?? 0),
  ];
  final total = rows.fold<int>(0, (a, r) => a + r.diff);
  if (total == 0) return const [];
  return (rows.where((r) => r.diff != 0 && (r.diff > 0) == (total > 0)).toList()
        ..sort((a, b) => b.diff.abs().compareTo(a.diff.abs())))
      .take(max)
      .toList();
}
