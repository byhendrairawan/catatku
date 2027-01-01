/// Alat rencana keuangan: bebas finansial, batas aman cicilan, pembagian
/// bonus atau THR, pengeluaran kecil yang bocor, dan kenaikan biaya hidup.
/// Semuanya dihitung dari catatan sendiri di perangkat.
library;

import 'dart:math';

import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart';
import 'future_value.dart';
import 'health.dart';
import 'invest.dart';
import 'loan.dart';
import 'subscriptions.dart' show subKey;

// ------------------------------------------------------------ bebas finansial

/// Dana yang cukup untuk hidup dari hasilnya: pengeluaran setahun dibagi
/// bagian yang aman diambil per tahun ([withdraw] persen, lazimnya 4%).
int freedomNumber(int monthlyExpense, {double withdraw = 4}) =>
    withdraw <= 0 ? 0 : (monthlyExpense * 12 * 100 / withdraw).round();

/// Bulan sampai [target] tercapai dari modal [start] yang tumbuh [yearly]
/// persen per tahun dan setoran [monthly] tiap bulan. 0 bila sudah cukup,
/// null bila tidak akan tercapai dalam 100 tahun.
int? monthsToReach(int target, int start, int monthly, double yearly) {
  if (start >= target) return 0;
  final i = yearly / 1200;
  var v = start.toDouble();
  for (var m = 1; m <= 1200; m++) {
    v = v * (1 + i) + monthly;
    if (v >= target) return m;
  }
  return null;
}

class Freedom {
  const Freedom({
    required this.target,
    required this.have,
    required this.monthlySave,
    required this.expense,
    required this.months,
  });

  /// Dana bebas finansial, yang sudah terkumpul (uang tunai, bank,
  /// e-wallet, dan investasi), sisa pemasukan per bulan, dan pengeluaran
  /// rata-rata per bulan.
  final int target, have, monthlySave, expense;

  /// Bulan sampai tercapai; null bila dengan tabungan sekarang tidak sampai.
  final int? months;

  double get progress => target <= 0 ? 0 : min(1, have / target);
}

/// Posisi bebas finansial dari catatan: pengeluaran rata-rata, uang yang bisa
/// dipakai ditambah investasi, dan sisa pemasukan tiap bulan.
Freedom freedomOf(
  Repository r,
  DateTime now, {
  double yearly = 6,
  double withdraw = 4,
  int? expense,
}) {
  final h = financeHealth(r, now);
  final spend = expense ?? h.expense;
  final target = freedomNumber(spend, withdraw: withdraw);
  final have = h.liquid + portfolio(r.investments, now).value;
  final save = max(0, h.income - h.expense);
  return Freedom(
    target: target,
    have: have,
    monthlySave: save,
    expense: spend,
    months: target <= 0 ? null : monthsToReach(target, have, save, yearly),
  );
}

// ------------------------------------------------------------- mampu cicil

class Affordable {
  const Affordable(this.income, this.installments, this.maxInstallment);

  /// Pemasukan rata-rata, cicilan yang sudah berjalan, dan cicilan baru
  /// paling besar supaya semua cicilan tetap di bawah batas aman.
  final int income, installments, maxInstallment;

  /// Pokok pinjaman paling besar untuk cicilan itu.
  int principal(double rate, int tenor, LoanMethod method) =>
      principalFor(maxInstallment, rate, tenor, method);
}

/// Batas aman semua cicilan: [ratio] dari pemasukan (pedoman umum 30%).
Affordable affordable(int income, int installments, {double ratio = .3}) =>
    Affordable(
      income,
      installments,
      max(0, (income * ratio).floor() - installments),
    );

/// Pokok pinjaman yang cicilannya [pay] per bulan, kebalikan dari [loan].
int principalFor(int pay, double rate, int tenor, LoanMethod method) {
  if (pay <= 0 || tenor <= 0 || rate < 0) return 0;
  final i = rate / 1200;
  final double p;
  if (i == 0) {
    p = pay * tenor.toDouble();
  } else if (method == LoanMethod.flat) {
    p = pay / (1 / tenor + i);
  } else {
    p = pay * (1 - pow(1 + i, -tenor)) / i;
  }
  // Dibulatkan ke bawah ke ribuan supaya cicilannya tidak lewat batas.
  var out = (p / 1000).floor() * 1000;
  while (out > 0 && (loan(out, rate, tenor, method)?.installment ?? 0) > pay) {
    out -= 1000;
  }
  return out;
}

// ------------------------------------------------------------ bagi bonus

/// Satu pos pembagian bonus atau THR.
typedef BonusPart = ({String key, String label, int amount});

/// Membagi uang tambahan [amount]: zakat atau sedekah lebih dulu bila
/// dipilih, lalu sedikit untuk dinikmati, melunasi utang kartu atau paylater
/// yang berbunga, melengkapi dana darurat sampai [safeMonths] bulan
/// pengeluaran, mengisi target, dan sisanya ditabung atau diinvestasikan.
List<BonusPart> splitBonus(
  int amount, {
  required int monthlyExpense,
  required int liquid,
  required int cardDebt,
  required int goalsLeft,
  bool zakat = false,
  int safeMonths = 3,
  double funShare = .1,
}) {
  if (amount <= 0) return const [];
  final out = <BonusPart>[];
  var left = amount;
  void take(String key, String label, int v) {
    v = min(max(0, v), left);
    if (v <= 0) return;
    out.add((key: key, label: label, amount: v));
    left -= v;
  }

  if (zakat) {
    take('zakat', 'Zakat atau sedekah (2,5%)', (amount * .025).round());
  }
  final base = left;
  take('fun', 'Untuk dinikmati', (base * funShare).round());
  take(
    'debt',
    'Lunasi kartu kredit atau paylater',
    min(cardDebt, (base * .4).round()),
  );
  final gap = max(0, monthlyExpense * safeMonths - liquid);
  take('emergency', 'Dana darurat', min(gap, (base * .3).round()));
  take('goals', 'Isi target', min(goalsLeft, (base * .2).round()));
  take('save', 'Tabung atau investasikan', left);
  return out;
}

/// Bahan pembagian bonus dari catatan.
({int expense, int liquid, int cardDebt, int goalsLeft}) bonusBasis(
  Repository r,
  DateTime now,
) {
  final h = financeHealth(r, now);
  var card = 0;
  for (final a in r.accounts) {
    if (a.kind != 'credit' && a.kind != 'paylater') continue;
    final v = r.balanceToday(a);
    if (v < 0) card -= v;
  }
  var goals = 0;
  for (final g in r.goals) {
    if (!g.deleted && !g.done) goals += max(0, g.target - g.saved);
  }
  return (
    expense: h.expense,
    liquid: h.liquid,
    cardDebt: card,
    goalsLeft: goals,
  );
}

// ------------------------------------------------------------- bocor halus

class Leak {
  const Leak(this.name, this.count, this.total, this.days);

  /// Nama belanjanya, berapa kali, dan jumlahnya selama [days] hari.
  final String name;
  final int count, total, days;

  int get perMonth => (total * 30 / days).round();
  int get perYear => (total * 365 / days).round();

  /// Bila uangnya ditabung tiap bulan selama 10 tahun dengan hasil [yearly]%.
  int tenYears(double yearly) => grow(0, perMonth, yearly, 120);
}

/// Belanja kecil yang sering (di bawah [small] sekali bayar, paling sedikit
/// [minCount] kali dalam [days] hari terakhir), dikelompokkan menurut
/// catatannya, atau kategorinya bila catatannya kosong. Yang terbesar dulu.
List<Leak> smallLeaks(
  Repository r,
  DateTime now, {
  int days = 90,
  int small = 50000,
  int minCount = 6,
}) {
  final from = dayOf(now).subtract(Duration(days: days - 1));
  final biz = {for (final b in r.books.where((b) => b.business)) b.id};
  final groups = <String, (String, int, int)>{};
  for (final t in r.allTxns) {
    if (dayOf(t.occurredAt).isBefore(from)) break; // urut turun
    if (t.occurredAt.isAfter(now)) continue;
    if (t.kind != TxKind.expense || !t.personal || biz.contains(t.bookId)) {
      continue;
    }
    if (t.amount <= 0 || t.amount >= small || t.recurringId != null) continue;
    final memo = subKey(t.memo);
    final cat = r.category(t.categoryId)?.name ?? '';
    final key = memo.isNotEmpty ? 'm:$memo' : 'c:${t.categoryId}';
    final name = memo.isNotEmpty ? t.memo.trim() : cat;
    if (name.isEmpty) continue;
    final g = groups[key];
    groups[key] = (g?.$1 ?? name, (g?.$2 ?? 0) + 1, (g?.$3 ?? 0) + t.amount);
  }
  return [
    for (final (name, n, sum) in groups.values)
      if (n >= minCount) Leak(name, n, sum, days),
  ]..sort((a, b) => b.total.compareTo(a.total));
}

// -------------------------------------------------------- kenaikan biaya hidup

class CostChange {
  const CostChange(this.name, this.before, this.now);

  /// Kategori utama, rata-rata per bulan setahun lalu dan sekarang.
  final String name;
  final int before, now;
  double get change => before <= 0 ? 0 : now / before - 1;
}

class LivingCost {
  const LivingCost(this.before, this.now, this.categories, this.months);
  final int before, now, months;

  /// Urut dari yang naiknya paling besar dalam rupiah.
  final List<CostChange> categories;
  double get change => before <= 0 ? 0 : now / before - 1;
}

/// Pengeluaran rata-rata per bulan [months] bulan penuh terakhir dibanding
/// bulan yang sama setahun sebelumnya, per kategori utama. Null bila setahun
/// lalu belum tercatat. Ini perubahan belanja sendiri (harga dan kebiasaan),
/// bukan angka inflasi resmi.
LivingCost? livingCost(Repository r, DateTime now, {int months = 3}) {
  final start = r.settings.monthStart;
  final recent = [
    for (var i = 1; i <= months; i++)
      periodRange(PeriodType.month, -i, now, monthStart: start),
  ];
  final old = [
    for (var i = 13; i <= 12 + months; i++)
      periodRange(PeriodType.month, -i, now, monthStart: start),
  ];
  if (!recordedFrom(r, old.last)) return null;
  final biz = {for (final b in r.books.where((b) => b.business)) b.id};
  final a = <String, int>{}, b = <String, int>{};
  for (final t in r.allTxns) {
    if (dayOf(t.occurredAt).isBefore(old.last.start)) break; // urut turun
    if (t.kind != TxKind.expense || !t.personal || biz.contains(t.bookId)) {
      continue;
    }
    final parts = t.splits.isEmpty
        ? [(t.categoryId, t.amount)]
        : [for (final s in t.splits) (s.categoryId, s.amount)];
    for (final (id, v) in parts) {
      final root = r.parentMap[id] ?? id ?? '';
      if (recent.any((x) => x.contains(t.occurredAt))) {
        a[root] = (a[root] ?? 0) + v;
      } else if (old.any((x) => x.contains(t.occurredAt))) {
        b[root] = (b[root] ?? 0) + v;
      }
    }
  }
  int avg(int v) => (v / months).round();
  final sumA = a.values.fold(0, (x, y) => x + y);
  final sumB = b.values.fold(0, (x, y) => x + y);
  if (sumB <= 0) return null;
  final cats = [
    for (final id in {...a.keys, ...b.keys})
      if ((a[id] ?? 0) > 0 && (b[id] ?? 0) > 0)
        CostChange(
          r.category(id)?.name ?? 'Tanpa kategori',
          avg(b[id]!),
          avg(a[id]!),
        ),
  ]..sort((x, y) => (y.now - y.before).compareTo(x.now - x.before));
  return LivingCost(avg(sumB), avg(sumA), cats, months);
}
