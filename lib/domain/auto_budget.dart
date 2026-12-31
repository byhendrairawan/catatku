/// Anggaran yang membuat dirinya sendiri: usulan batas dari kebiasaan tiga
/// bulan terakhir, dan usulan menggeser jatah saat satu anggaran lewat batas.
library;

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart';
import 'health.dart' show recordedFrom;
import 'month.dart' show businessOnly;

class BudgetIdea {
  const BudgetIdea(this.category, this.amount, this.months);
  final Category category;

  /// Batas yang diusulkan per bulan.
  final int amount;

  /// Belanja tiap bulan yang dipakai menghitung, terlama dulu.
  final List<int> months;
}

int _roundUp(int v) {
  final step = v < 1000000 ? 10000 : 50000;
  return (v + step - 1) ~/ step * step;
}

/// Usulan untuk kategori yang belum punya anggaran bulanan. Kosong bila belum
/// ada dua bulan penuh yang tercatat.
List<BudgetIdea> budgetIdeas(Repository r, DateTime now) {
  final months = [
    for (final back in const [-3, -2, -1])
      if (periodRange(
            PeriodType.month,
            back,
            now,
            monthStart: r.settings.monthStart,
          )
          case final d
          // Bulan pertama yang baru setengah tercatat membuat batas terlalu
          // kecil.
          when recordedFrom(r, d))
        d,
  ];
  if (months.length < 2) return const [];
  // Belanja buku usaha tidak dihitung anggaran pribadi, jadi tidak ikut
  // menaikkan saran batasnya.
  final biz = businessOnly(r);
  final sums = [
    for (final d in months)
      rollUp(
        byCategory(
          r.allBetween(d.start, d.end).where((t) => !biz.contains(t.bookId)),
          TxKind.expense,
        ),
        r.parentMap,
      ),
  ];
  final taken = {
    for (final b in r.budgets)
      if (b.cycle == Cycle.month)
        for (final i in b.items) r.parentMap[i.categoryId] ?? i.categoryId,
  };
  final out = <BudgetIdea>[];
  for (final c in r.rootsOf(TxKind.expense)) {
    if (taken.contains(c.id)) continue;
    final v = [for (final s in sums) s[c.id] ?? 0];
    // Sekali beli bukan kebiasaan.
    if (v.where((x) => x > 0).length < 2) continue;
    final s = [...v]..sort();
    final usual = s.length == 3 ? s[1] : (s[0] + s[1]) ~/ 2;
    if (usual < 50000) continue;
    out.add(BudgetIdea(c, _roundUp(usual), v));
  }
  return out..sort((a, b) => b.amount.compareTo(a.amount));
}

/// Jatah yang bisa dipindah dari anggaran longgar ke yang lewat batas.
class BudgetShift {
  const BudgetShift(this.from, this.to, this.amount, this.start);
  final Budget from, to;
  final int amount;

  /// Awal periode yang digeser. Bulan berikutnya kembali seperti semula.
  final DateTime start;
}

BudgetShift? shiftIdea(Repository r, DateTime now) {
  final list = [
    for (final b in r.budgets)
      if (b.cycle == Cycle.month && b.items.isNotEmpty) (b, r.usageOf(b, now)),
  ];
  Set<String> cats(Budget b) => {
    for (final i in b.items) r.parentMap[i.categoryId] ?? i.categoryId,
  };
  BudgetShift? best;
  for (final (to, u) in list) {
    final need = u.spent - u.cap(to.limit);
    if (need <= 0) continue;
    for (final (from, f) in list) {
      if (from.id == to.id ||
          from.bookId != to.bookId ||
          cats(from).intersection(cats(to)).isNotEmpty) {
        continue;
      }
      // Yang longgar dihitung dengan laju belanjanya sampai akhir bulan.
      final gone = daysBetween(f.range.start, now) + 1;
      final all = daysBetween(f.range.start, f.range.end) + 1;
      final spare = f.cap(from.limit) - (f.spent * all / gone).ceil();
      final wanted = _roundUp(need);
      final amount = wanted <= spare ? wanted : spare ~/ 10000 * 10000;
      if (amount < 10000 || best != null && amount <= best.amount) continue;
      best = BudgetShift(from, to, amount, f.range.start);
    }
  }
  return best;
}

/// Menggeser jatah untuk periode itu saja. Hasilnya cara membatalkan.
Future<Future<void> Function()> applyShift(Repository r, BudgetShift x) async {
  Future<void> move(int amount) {
    final from = r.live(x.from), to = r.live(x.to);
    from.addShift(x.start, -amount);
    to.addShift(x.start, amount);
    return r.upsertAll([from, to]);
  }

  await move(x.amount);
  return () => move(-x.amount);
}

/// Kalimat untuk [x].
String shiftText(BudgetShift x, String Function(int) money) =>
    'Geser ${money(x.amount)} dari ${x.from.name} ke ${x.to.name}? '
    '${x.from.name} masih longgar sampai ${fshort(DateTime(x.start.year, x.start.month + 1, x.start.day - 1))}.';
