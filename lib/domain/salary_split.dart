/// Bagi gaji ke pos-pos anggaran (mis. 50/30/20).
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'patungan.dart' show shareOut;

/// Kelompok kategori pengeluaran.
enum SplitGroup { need, want, debt, charity }

class SplitPost {
  const SplitPost(
    this.key,
    this.name,
    this.icon,
    this.color,
    this.pct, [
    this.groups = const {},
  ]);
  final String key, name, icon;
  final int color, pct;

  /// Kelompok kategori yang dibatasi pos ini. Kosong = tabungan.
  final Set<SplitGroup> groups;
  bool get saving => groups.isEmpty;
}

class SplitScheme {
  const SplitScheme(this.key, this.label, this.posts);
  final String key, label;
  final List<SplitPost> posts;
}

const _save = 0xFF0CA678,
    _need = 0xFF1C7ED6,
    _want = 0xFFE64980,
    _debt = 0xFFE8590C,
    _give = 0xFF7048E8;

const splitSchemes = [
  SplitScheme('503020', '50/30/20', [
    SplitPost('need', 'Kebutuhan', 'home', _need, 50, {
      SplitGroup.need,
      SplitGroup.debt,
    }),
    SplitPost('want', 'Keinginan', 'bag', _want, 30, {
      SplitGroup.want,
      SplitGroup.charity,
    }),
    SplitPost('save', 'Tabungan', 'piggy', _save, 20),
  ]),
  SplitScheme('40302010', '40/30/20/10', [
    SplitPost('need', 'Hidup sehari-hari', 'home', _need, 40, {
      SplitGroup.need,
      SplitGroup.want,
    }),
    SplitPost('debt', 'Cicilan', 'credit', _debt, 30, {SplitGroup.debt}),
    SplitPost('save', 'Tabungan', 'piggy', _save, 20),
    SplitPost('give', 'Kebaikan', 'charity', _give, 10, {SplitGroup.charity}),
  ]),
  SplitScheme('702010', '70/20/10', [
    SplitPost('need', 'Hidup sehari-hari', 'home', _need, 70, {
      SplitGroup.need,
      SplitGroup.want,
      SplitGroup.debt,
    }),
    SplitPost('save', 'Tabungan', 'piggy', _save, 20),
    SplitPost('give', 'Kebaikan', 'charity', _give, 10, {SplitGroup.charity}),
  ]),
];

const _groupOf = <String, SplitGroup>{
  'cicilan': SplitGroup.debt,
  'zakat & sedekah': SplitGroup.charity,
  'sosial': SplitGroup.charity,
  'ibadah': SplitGroup.charity,
  'kopi': SplitGroup.want,
  'belanja': SplitGroup.want,
  'hiburan': SplitGroup.want,
  'game': SplitGroup.want,
  'liburan': SplitGroup.want,
  'langganan': SplitGroup.want,
  'pakaian': SplitGroup.want,
  'rokok': SplitGroup.want,
  'hadiah': SplitGroup.want,
  'olahraga': SplitGroup.want,
  'sepeda': SplitGroup.want,
  'hajatan': SplitGroup.want,
  'hari raya': SplitGroup.want,
};

/// Kategori yang hanya dipakai buku usaha.
const _business = {'pembelian stok', 'prive'};

/// Kelompok sebuah kategori utama. Yang tidak dikenal (buatan pengguna)
/// dianggap kebutuhan supaya tidak ada belanja yang luput dari anggaran.
SplitGroup splitGroupOf(String rootName) =>
    _groupOf[rootName.trim().toLowerCase()] ?? SplitGroup.need;

/// Nominal tiap pos; jumlahnya selalu tepat [income] bila persennya 100.
/// Bila belum 100, tiap pos tetap persennya sendiri dari [income] (50% dari
/// 10 juta = 5 juta), bukan dibesarkan sampai habis dibagi.
List<int> splitAmounts(int income, List<int> pct) {
  final sum = pct.fold(0, (a, p) => a + p);
  if (sum == 100 || sum <= 0) return shareOut(income, pct);
  return [for (final p in pct) income * p ~/ 100];
}

/// Menyimpan pembagian sebagai anggaran bulanan. Anggaran dari pembagian
/// sebelumnya diperbarui, bukan digandakan; anggaran buatan sendiri tidak
/// disentuh. Mengembalikan jumlah anggaran yang tersimpan.
Future<int> saveSplit(
  Repository r,
  SplitScheme scheme,
  int income,
  List<int> pct,
) async {
  final amounts = splitAmounts(income, pct);
  final old = {
    for (final b in r.budgets)
      if (b.extra['split_post'] != null) b.extra['split_post'] as String: b,
  };
  final roots = r
      .rootsOf(TxKind.expense)
      .where((c) => !_business.contains(c.name.toLowerCase()));
  final out = <Budget>[];
  for (final (i, p) in scheme.posts.indexed) {
    if (p.saving || amounts[i] <= 0) continue;
    final items = [
      for (final c in roots)
        if (p.groups.contains(splitGroupOf(c.name))) BudgetItem(c.id, 0),
    ];
    // Tanpa kategori, anggaran akan dianggap mencakup semua belanja.
    if (items.isEmpty) continue;
    final b =
        old.remove(p.key) ??
        Budget(id: newId(), name: '', limit: 0, extra: {'split_post': p.key});
    out.add(
      b
        ..name = p.name
        ..cycle = Cycle.month
        ..limit = amounts[i]
        ..items = items,
    );
  }
  final n = out.length;
  out.addAll([for (final b in old.values) b..deleted = true]);
  await r.upsertAll(out);
  r.settings.extra['salary_split'] = {
    'scheme': scheme.key,
    'income': income,
    'pct': pct,
  };
  await r.saveSettings();
  return n;
}
