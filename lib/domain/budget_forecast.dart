/// Peringatan dini anggaran: dari kecepatan belanja sejak awal periode,
/// kapan anggaran kemungkinan habis. Bulan yang tahun lalu lebih boros
/// (Ramadan, Lebaran, akhir tahun) ikut diperhitungkan.
library;

import 'dart:math';

import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart';

class BudgetForecast {
  const BudgetForecast({
    required this.budget,
    required this.cap,
    required this.spent,
    required this.projected,
    required this.runOut,
    required this.end,
    required this.season,
  });

  final Budget budget;

  /// Batas, yang sudah terpakai, dan perkiraan di akhir periode.
  final int cap, spent, projected;

  /// Hari anggaran diperkirakan habis; null bila cukup sampai akhir periode.
  final DateTime? runOut;
  final DateTime end;

  /// Periode yang sama tahun lalu lebih boros dari biasanya sekian kali
  /// (1 = biasa saja).
  final double season;

  bool get tight => runOut != null;
  int get over => max(0, projected - cap);
}

/// Perbandingan belanja periode yang sama tahun lalu dengan rata-rata tiga
/// periode sebelumnya. 1 bila datanya belum ada.
double seasonFactor(int sameLastYear, List<int> before) {
  final used = before.where((v) => v > 0).toList();
  if (sameLastYear <= 0 || used.length < 2) return 1;
  final avg = used.reduce((a, b) => a + b) / used.length;
  return (sameLastYear / avg).clamp(1, 2).toDouble();
}

/// Perkiraan satu anggaran dari pemakaian [spent] dalam periode [range].
/// Hari pertama periode belum cukup untuk menebak, jadi dilewati.
BudgetForecast? forecastOne(
  Budget b,
  int cap,
  int spent,
  DateRange range,
  DateTime now, {
  double season = 1,
}) {
  final today = dayOf(now);
  if (!range.contains(today) || cap <= 0) return null;
  final elapsed = today.difference(range.start).inDays + 1;
  final total = range.end.difference(range.start).inDays + 1;
  if (elapsed < 3 || spent <= 0) return null;
  final pace = spent / elapsed;
  final left = total - elapsed;
  final projected = (spent + pace * season * left).round();
  DateTime? runOut;
  if (spent >= cap) {
    runOut = today;
  } else if (projected > cap) {
    final days = ((cap - spent) / (pace * season)).ceil();
    final d = today.add(Duration(days: days));
    if (!d.isAfter(range.end)) runOut = d;
  }
  return BudgetForecast(
    budget: b,
    cap: cap,
    spent: spent,
    projected: projected,
    runOut: runOut,
    end: range.end,
    season: season,
  );
}

/// Semua anggaran yang sedang berjalan, yang kemungkinan habis lebih dulu.
List<BudgetForecast> budgetForecasts(Repository r, DateTime now) {
  final out = <BudgetForecast>[];
  for (final b in r.budgets) {
    final u = r.usageOf(b, now);
    final lastYear = DateTime(now.year - 1, now.month, now.day);
    final same = r.usageOf(b, lastYear).spent;
    final before = [
      for (var k = 1; k <= 3; k++)
        r
            .usageOf(b, DateTime(now.year - 1, now.month - k, min(now.day, 28)))
            .spent,
    ];
    final f = forecastOne(
      b,
      u.cap(b.limit),
      u.spent,
      u.range,
      now,
      season: b.cycle == Cycle.month ? seasonFactor(same, before) : 1,
    );
    if (f != null) out.add(f);
  }
  out.sort((a, b) {
    if (a.tight != b.tight) return a.tight ? -1 : 1;
    if (a.tight) return a.runOut!.compareTo(b.runOut!);
    return (b.projected / b.cap).compareTo(a.projected / a.cap);
  });
  return out;
}
