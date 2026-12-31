/// Cek kesehatan keuangan: empat rasio yang lazim dipakai perencana keuangan,
/// dihitung dari catatan sendiri. Batasnya pedoman umum, bukan aturan baku.
library;

import '../core/presets.dart' show isPrepaid;
import '../data/models.dart';
import '../data/repository.dart';
import 'asset.dart';
import 'calc.dart';
import 'invest.dart';

enum HealthLevel { good, fair, poor, unknown }

class HealthItem {
  const HealthItem(this.key, this.level, this.value);

  /// 'save' | 'debt' | 'emergency' | 'solvency'
  final String key;
  final HealthLevel level;

  /// Rasio (0,2 = 20%), atau jumlah bulan untuk dana darurat.
  final double value;
}

class FinanceHealth {
  const FinanceHealth({
    required this.income,
    required this.expense,
    required this.months,
    required this.liquid,
    required this.installments,
    required this.items,
  });

  /// Rata-rata pemasukan dan pengeluaran per bulan dari [months] bulan.
  final int income, expense, months;

  /// Uang yang bisa dipakai kapan saja (tunai, bank, e-wallet, e-money).
  final int liquid;

  /// Cicilan yang wajib dibayar tiap bulan.
  final int installments;
  final List<HealthItem> items;

  /// Rasio yang perlu perhatian. Selama ada, ringkasannya tidak boleh "sehat"
  /// walau rata-ratanya tinggi.
  int get alerts => items.where((i) => i.level == HealthLevel.poor).length;

  /// Yang paling perlu diurus tampil lebih dulu.
  List<HealthItem> get byUrgency => [
    for (final l in const [
      HealthLevel.poor,
      HealthLevel.fair,
      HealthLevel.good,
      HealthLevel.unknown,
    ])
      ...items.where((i) => i.level == l),
  ];

  /// 0 sampai 100. Null bila belum ada yang bisa dinilai.
  int? get score {
    final known = items.where((i) => i.level != HealthLevel.unknown).toList();
    if (known.isEmpty) return null;
    final sum = known.fold<int>(
      0,
      (a, i) =>
          a +
          switch (i.level) {
            HealthLevel.good => 100,
            HealthLevel.fair => 60,
            _ => 20,
          },
    );
    return (sum / known.length).round();
  }
}

/// Catatannya sudah ada sejak minggu pertama [d].
bool recordedFrom(Repository r, DateRange d) {
  final first = r.allTxns.lastOrNull?.occurredAt;
  return first != null &&
      !dayOf(first)
          .isAfter(DateTime(d.start.year, d.start.month, d.start.day + 6));
}

/// Rata-rata pemasukan dan pengeluaran pribadi per bulan dari paling banyak
/// tiga bulan penuh terakhir. Bila belum ada bulan penuh, dipakai bulan ini.
({int income, int expense, int months}) monthlyAverage(
  Repository r,
  DateTime now,
) {
  final biz = {for (final b in r.books.where((b) => b.business)) b.id};
  final ranges = [
    for (var i = 0; i <= 3; i++)
      periodRange(PeriodType.month, -i, now, monthStart: r.settings.monthStart),
  ];
  final inc = List.filled(4, 0), exp = List.filled(4, 0);
  for (final t in r.allTxns) {
    if (dayOf(t.occurredAt).isBefore(ranges.last.start)) break; // urut turun
    if (!t.personal || biz.contains(t.bookId)) continue;
    final i = ranges.indexWhere((x) => x.contains(t.occurredAt));
    if (i < 0) continue;
    if (t.kind == TxKind.income) inc[i] += t.amount;
    if (t.kind == TxKind.expense) exp[i] += t.amount;
  }
  var full = [
    for (var i = 1; i <= 3; i++)
      if (inc[i] + exp[i] > 0) i,
  ];
  // Bulan pertama yang baru setengah tercatat membuat rata-ratanya terlalu
  // kecil. Dipakai hanya bila belum ada bulan lain.
  final whole = [
    for (final i in full)
      if (recordedFrom(r, ranges[i])) i,
  ];
  if (whole.isNotEmpty) full = whole;
  final use = full.isEmpty ? [0] : full;
  final n = use.length;
  return (
    income: (use.fold<int>(0, (a, i) => a + inc[i]) / n).round(),
    expense: (use.fold<int>(0, (a, i) => a + exp[i]) / n).round(),
    months: full.length,
  );
}

FinanceHealth financeHealth(Repository r, DateTime now) {
  final avg = monthlyAverage(r, now);
  final (:owe, :lent) = openDebtTotals(r.debts, now: now);
  var liquid = 0, assets = lent, debts = owe;
  for (final a in r.accounts) {
    final v = r.balanceToday(a);
    if (v < 0) {
      debts -= v;
      continue;
    }
    assets += v;
    if (a.kind == 'cash' || a.kind == 'bank' || isPrepaid(a.kind)) liquid += v;
  }
  assets += portfolio(r.investments, now).value + belongings(r.assets, now);
  var due = 0;
  for (final d in r.debts) {
    if (d.settled || d.kind == DebtKind.lend) continue;
    if (d.isInstallment) {
      due += d.installment < d.remaining ? d.installment : d.remaining;
    }
  }
  HealthItem at(String key, double? v, HealthLevel Function(double) level) =>
      HealthItem(key, v == null ? HealthLevel.unknown : level(v), v ?? 0);
  HealthLevel most(double v, double good, double fair) => v >= good
      ? HealthLevel.good
      : (v >= fair ? HealthLevel.fair : HealthLevel.poor);
  HealthLevel least(double v, double good, double fair) => v <= good
      ? HealthLevel.good
      : (v <= fair ? HealthLevel.fair : HealthLevel.poor);
  final inc = avg.income, exp = avg.expense;
  return FinanceHealth(
    income: inc,
    expense: exp,
    months: avg.months,
    liquid: liquid,
    installments: due,
    items: [
      at('save', inc <= 0 ? null : (inc - exp) / inc, (v) => most(v, .2, .1)),
      at('emergency', exp <= 0 ? null : liquid / exp, (v) => most(v, 6, 3)),
      at('debt', inc <= 0 ? null : due / inc, (v) => least(v, .3, .4)),
      at(
        'solvency',
        assets <= 0 ? (debts > 0 ? 9.99 : null) : debts / assets,
        (v) => least(v, .3, .5),
      ),
    ],
  );
}
