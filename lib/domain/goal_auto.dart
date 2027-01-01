/// Sisihkan otomatis ke target tabungan saat gaji masuk: tiap target boleh
/// punya persen sendiri, dan setorannya dicatat di dompet tempat gaji masuk.
library;

import '../data/models.dart';
import '../data/repository.dart';

/// Pilihan persen di lembar target.
const goalAutoChoices = [5, 10, 15, 20, 25, 30];

int goalAutoPct(Goal g) => (g.extra['auto_pct'] as num?)?.toInt() ?? 0;

void setGoalAutoPct(Goal g, int pct) => pct <= 0
    ? g.extra.remove('auto_pct')
    : g.extra['auto_pct'] = pct.clamp(1, 50);

/// Uang masuk yang dianggap gaji: kategori Gaji (atau subkategorinya), atau
/// pembayaran gaji yang tercatat.
bool isSalaryIncome(Repository r, Txn t) {
  if (t.kind != TxKind.income || t.deleted || t.amount <= 0) return false;
  if (t.salaryId != null) return true;
  final root = r.parentMap[t.categoryId] ?? t.categoryId;
  final name = r.category(root)?.name.toLowerCase() ?? '';
  return name.contains('gaji');
}

List<String> _doneTxns(Goal g) =>
    (g.extra['auto_txns'] as List?)?.cast<String>() ?? const [];

/// Setoran yang akan dibuat untuk [t]: tidak melebihi sisa target, tidak
/// dobel untuk gaji yang sama, dan jumlahnya tidak pernah lebih dari gajinya.
List<(Goal, int)> planAutoSave(Repository r, Txn t) {
  if (!isSalaryIncome(r, t)) return const [];
  final goals = [
    for (final g in r.goals)
      if (!g.deleted &&
          !g.done &&
          goalAutoPct(g) > 0 &&
          !_doneTxns(g).contains(t.id))
        g,
  ]..sort((a, b) => a.sort.compareTo(b.sort));
  var left = t.amount;
  final out = <(Goal, int)>[];
  for (final g in goals) {
    var amt = (t.amount * goalAutoPct(g) / 100).round();
    final need = g.target - g.saved;
    if (amt > need) amt = need;
    if (amt > left) amt = left;
    if (amt <= 0) continue;
    left -= amt;
    out.add((g, amt));
  }
  return out;
}

/// Mencatat setoran dari [planAutoSave]. Mengembalikan yang dicatat.
Future<List<(Goal, int)>> applyAutoSave(Repository r, Txn t) async {
  final plan = planAutoSave(r, t);
  if (plan.isEmpty) return plan;
  for (final (g, amt) in plan) {
    g
      ..saved += amt
      ..deposits.add(GoalDeposit(t.occurredAt, amt, accountId: t.accountId));
    final ids = [..._doneTxns(g), t.id];
    g.extra['auto_txns'] = ids.length > 24 ? ids.sublist(ids.length - 24) : ids;
  }
  await r.upsertAll([for (final (g, _) in plan) g]);
  return plan;
}

/// Membatalkan setoran otomatis untuk [t] (tombol Batalkan).
Future<void> undoAutoSave(Repository r, Txn t, List<(Goal, int)> done) async {
  final changed = <Goal>[];
  for (final (g0, amt) in done) {
    final g = r.live(g0);
    final i = g.deposits.lastIndexWhere(
      (d) => d.amount == amt && d.accountId == t.accountId,
    );
    if (i < 0) continue;
    g
      ..deposits.removeAt(i)
      ..saved -= amt;
    g.extra['auto_txns'] = [..._doneTxns(g)]..remove(t.id);
    changed.add(g);
  }
  if (changed.isNotEmpty) await r.upsertAll(changed);
}
