/// Bahan grafik tahap 2.0: aliran uang, kalender belanja setahun, dan peta
/// kotak kategori. Hitungannya murni supaya bisa diuji tanpa layar.
library;

import 'dart:math';

import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart';

/// Satu simpul: nama, jumlah, warna, dan id kategorinya bila ada.
class FlowNode {
  const FlowNode(this.name, this.amount, this.color, {this.categoryId});
  final String name;
  final int amount, color;
  final String? categoryId;
}

class MoneyFlowChart {
  const MoneyFlowChart(this.sources, this.targets);

  /// Kiri: sumber uang (pemasukan per kategori, dan "Dari simpanan" bila
  /// belanja lebih besar). Kanan: ke mana uangnya (belanja per kategori, dan
  /// "Sisa" bila ada). Kedua sisi jumlahnya sama.
  final List<FlowNode> sources, targets;
  int get total => sources.fold(0, (a, n) => a + n.amount);
  bool get isEmpty => total <= 0;
}

/// Jumlah pribadi per kategori utama [kind] dalam [range], terbesar dulu.
List<FlowNode> rootTotals(
  Repository r,
  TxKind kind,
  DateRange range, {
  String? parent,
}) {
  final biz = {for (final b in r.books.where((b) => b.business)) b.id};
  final sums = <String, int>{};
  for (final t in r.allTxns) {
    if (dayOf(t.occurredAt).isBefore(range.start)) break; // urut turun
    if (!range.contains(t.occurredAt)) continue;
    if (t.kind != kind || !t.personal || biz.contains(t.bookId)) continue;
    for (final (id, v) in t.parts) {
      final root = r.parentMap[id] ?? id ?? '';
      if (parent != null) {
        // Rincian satu kategori utama: per subkategorinya.
        if (root != parent) continue;
        sums[id ?? ''] = (sums[id ?? ''] ?? 0) + v;
      } else {
        sums[root] = (sums[root] ?? 0) + v;
      }
    }
  }
  final out = [
    for (final e in sums.entries)
      if (e.value > 0)
        FlowNode(
          r.category(e.key)?.name ?? 'Tanpa kategori',
          e.value,
          r.category(e.key)?.color ?? 0xFF868E96,
          categoryId: e.key.isEmpty ? null : e.key,
        ),
  ]..sort((a, b) => b.amount.compareTo(a.amount));
  return out;
}

/// Kategori kecil digabung jadi "Lainnya" supaya gambarnya terbaca.
List<FlowNode> _top(List<FlowNode> l, int keep) {
  if (l.length <= keep) return l;
  final rest = l.skip(keep - 1).fold<int>(0, (a, n) => a + n.amount);
  return [...l.take(keep - 1), FlowNode('Lainnya', rest, 0xFF868E96)];
}

MoneyFlowChart moneyFlow(Repository r, DateRange range, {int keep = 7}) {
  final inc = rootTotals(r, TxKind.income, range);
  final exp = rootTotals(r, TxKind.expense, range);
  final i = inc.fold<int>(0, (a, n) => a + n.amount);
  final e = exp.fold<int>(0, (a, n) => a + n.amount);
  return MoneyFlowChart(
    [
      ..._top(inc, keep),
      if (e > i) FlowNode('Dari simpanan', e - i, 0xFF868E96),
    ],
    [..._top(exp, keep), if (i > e) FlowNode('Sisa', i - e, 0xFF0CA678)],
  );
}

// -------------------------------------------------------- kalender belanja

/// Belanja pribadi per hari selama [year].
Map<DateTime, int> dailySpendOf(Repository r, int year) {
  final biz = {for (final b in r.books.where((b) => b.business)) b.id};
  final out = <DateTime, int>{};
  for (final t in r.allTxns) {
    if (t.occurredAt.year < year) break; // urut turun
    if (t.occurredAt.year != year) continue;
    if (t.kind != TxKind.expense || !t.personal || biz.contains(t.bookId)) {
      continue;
    }
    final d = dayOf(t.occurredAt);
    out[d] = (out[d] ?? 0) + t.amount;
  }
  return out;
}

/// Tingkat warna 0 sampai 4: 0 tanpa belanja, lalu seperempat-seperempat dari
/// hari termahal. Hari sangat mahal tidak membuat hari lain tampak kosong
/// karena patokannya hari ke-95%.
int heatLevel(int amount, int cap) {
  if (amount <= 0 || cap <= 0) return 0;
  return min(4, 1 + (amount * 4 / (cap + 1)).floor());
}

int heatCap(Iterable<int> values) {
  final l = values.where((v) => v > 0).toList()..sort();
  if (l.isEmpty) return 0;
  return l[((l.length - 1) * .95).floor()];
}

// ------------------------------------------------------------- peta kotak

typedef Box = ({double x, double y, double w, double h});

/// Tata letak peta kotak (squarified): tiap nilai mendapat kotak yang luasnya
/// sebanding, dengan bentuk sedekat mungkin ke persegi. Urutan sama dengan
/// [values]; sebaiknya sudah urut dari yang terbesar.
List<Box> squarify(List<num> values, double width, double height) {
  final total = values.fold<num>(0, (a, v) => a + max(0, v));
  if (total <= 0 || width <= 0 || height <= 0) {
    return [for (final _ in values) (x: 0, y: 0, w: 0, h: 0)];
  }
  final scale = width * height / total;
  final areas = [for (final v in values) max(0, v) * scale];
  final out = List<Box>.filled(values.length, (x: 0, y: 0, w: 0, h: 0));
  var x = 0.0, y = 0.0, w = width, h = height;
  var i = 0;
  double worst(List<double> row, double side) {
    final s = row.fold<double>(0, (a, v) => a + v);
    if (s <= 0) return double.infinity;
    final mx = row.reduce(max), mn = row.reduce(min);
    return max(
      side * side * mx / (s * s),
      s * s / (side * side * max(mn, 1e-9)),
    );
  }

  while (i < areas.length) {
    final side = min(w, h);
    final row = <double>[areas[i]];
    var j = i + 1;
    while (j < areas.length &&
        worst([...row, areas[j]], side) <= worst(row, side)) {
      row.add(areas[j]);
      j++;
    }
    final sum = row.fold<double>(0, (a, v) => a + v);
    if (w >= h) {
      // Kolom di kiri.
      final cw = h <= 0 ? 0.0 : sum / h;
      var cy = y;
      for (var k = 0; k < row.length; k++) {
        final bh = cw <= 0 ? 0.0 : row[k] / cw;
        out[i + k] = (x: x, y: cy, w: cw, h: bh);
        cy += bh;
      }
      x += cw;
      w -= cw;
    } else {
      // Baris di atas.
      final rh = w <= 0 ? 0.0 : sum / w;
      var cx = x;
      for (var k = 0; k < row.length; k++) {
        final bw = rh <= 0 ? 0.0 : row[k] / rh;
        out[i + k] = (x: cx, y: y, w: bw, h: rh);
        cx += bw;
      }
      y += rh;
      h -= rh;
    }
    i = j;
  }
  return out;
}
