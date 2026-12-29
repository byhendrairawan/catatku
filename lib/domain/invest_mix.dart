/// Susunan investasi yang diinginkan, cara menyeimbangkannya, pembagian per
/// dompet, dan hal yang perlu dicek.
library;

import 'dart:math';

import '../data/models.dart';
import 'calc.dart' show daysBetween;
import 'invest.dart';
import 'invest_income.dart';

/// Satu jenis aset dibanding targetnya.
class MixGap {
  const MixGap(this.kind, this.have, this.target, this.move);
  final InvestKind kind;
  final int have;

  /// Persen yang diinginkan.
  final int target;

  /// Yang perlu dibeli (positif) atau dijual (negatif).
  final int move;
}

/// Membagi [total] sesuai [weights], jumlahnya tepat [total].
List<int> _share(int total, List<double> weights) {
  final sum = weights.fold(0.0, (a, b) => a + b);
  if (sum <= 0 || total <= 0) return List.filled(weights.length, 0);
  final raw = [for (final w in weights) total * w / sum];
  final out = [for (final x in raw) x.floor()];
  final order = [for (var k = 0; k < raw.length; k++) k]
    ..sort((a, b) => (raw[b] - out[b]).compareTo(raw[a] - out[a]));
  var left = total - out.fold(0, (a, b) => a + b);
  for (var k = 0; left > 0; k++, left--) {
    out[order[k % order.length]]++;
  }
  return out;
}

/// Jarak susunan sekarang ke [target] (jenis → persen, jumlah 100).
///
/// Dengan [add] = 0 hasilnya jual dan beli yang jumlahnya nol. Dengan uang
/// baru [add], uang itu hanya dibagi ke jenis yang masih kurang, tanpa menjual.
List<MixGap> rebalance(
  Iterable<Investment> list,
  Map<String, int> target,
  DateTime at, {
  int add = 0,
}) {
  final have = {for (final (k, v) in allocation(list, at)) k.key: v};
  final kinds = [
    for (final k in investKinds)
      if ((have[k.key] ?? 0) > 0 || (target[k.key] ?? 0) > 0) k,
  ];
  final total = have.values.fold(0, (a, b) => a + b) + add;
  final want = _share(total, [
    for (final k in kinds) (target[k.key] ?? 0).toDouble(),
  ]);
  var move = [for (final (n, k) in kinds.indexed) want[n] - (have[k.key] ?? 0)];
  if (add > 0) {
    move = _share(add, [for (final d in move) max(0, d).toDouble()]);
  }
  return [
    for (final (n, k) in kinds.indexed)
      MixGap(k, have[k.key] ?? 0, target[k.key] ?? 0, move[n]),
  ];
}

/// Susunan contoh yang bisa dijadikan awal. Bukan saran beli.
const mixIdeas = <(String, String, Map<String, int>)>[
  (
    'Tenang',
    'Uangnya dipakai kurang dari 3 tahun lagi',
    {'deposit': 40, 'fund': 30, 'bond': 20, 'gold': 10},
  ),
  (
    'Seimbang',
    'Dipakai 3 sampai 10 tahun lagi',
    {'bond': 30, 'fund': 30, 'stock': 25, 'gold': 15},
  ),
  (
    'Berani',
    'Dipakai lebih dari 10 tahun lagi, siap naik turun',
    {'stock': 50, 'fund': 20, 'foreign': 15, 'gold': 10, 'crypto': 5},
  ),
];

/// Aset yang disimpan di satu dompet.
class InvestPlace {
  InvestPlace(this.accountId);

  /// Null = belum dipilih.
  final String? accountId;
  final assets = <(Investment, InvestStat)>[];
  int get value => assets.fold(0, (a, x) => a + x.$2.value);
  int get cost => assets.fold(0, (a, x) => a + x.$2.cost);
  int get gain => value - cost;
  double get gainRatio => cost <= 0 ? 0 : gain / cost;
}

/// Aset yang masih dimiliki, dikelompokkan per dompet, terbesar dulu. Yang
/// belum dipilih dompetnya selalu di bawah.
List<InvestPlace> investPlaces(
  Iterable<Investment> list,
  DateTime at,
  bool Function(String id) known,
) {
  final by = <String?, InvestPlace>{};
  for (final i in list) {
    final s = investStat(i, at);
    if (!s.held) continue;
    final id = i.accountId;
    final key = id != null && known(id) ? id : null;
    by.putIfAbsent(key, () => InvestPlace(key)).assets.add((i, s));
  }
  for (final p in by.values) {
    p.assets.sort((a, b) => b.$2.value.compareTo(a.$2.value));
  }
  return by.values.toList()..sort(
    (a, b) => a.accountId == null
        ? 1
        : b.accountId == null
        ? -1
        : b.value.compareTo(a.value),
  );
}

enum CheckKind { high, low, due, plan, stale, heavy, mix }

/// Hal yang perlu dilihat. [asset] terisi bila menyangkut satu aset saja.
class InvestCheck {
  const InvestCheck(this.kind, this.title, this.text, {this.asset});
  final CheckKind kind;
  final String title, text;
  final Investment? asset;
}

/// Harga yang lebih tua dari ini dianggap perlu diperbarui.
const staleDays = 30;

/// Satu aset yang harganya bisa naik turun tajam dianggap terlalu besar bila
/// melebihi bagian ini.
const heavyShare = .3;
const _bumpy = {'stock', 'foreign', 'crypto', 'p2p'};

/// Selisih susunan yang masih dianggap wajar, dalam poin persen.
const mixSlack = 5;

List<InvestCheck> investChecks(
  Iterable<Investment> list,
  DateTime now, {
  Map<String, int> target = const {},
}) {
  final out = <InvestCheck>[];
  final held = [
    for (final i in list)
      if (investStat(i, now) case final s when s.held) (i, s),
  ];
  final total = held.fold(0, (a, x) => a + x.$2.value);
  for (final (i, _) in held) {
    final p = priceAt(i, now) ?? 0;
    if (i.priceHigh > 0 && p >= i.priceHigh) {
      out.add(
        InvestCheck(
          CheckKind.high,
          '${i.name} mencapai target harga',
          'Harganya sudah di batas untung yang kamu tetapkan.',
          asset: i,
        ),
      );
    } else if (i.priceLow > 0 && p > 0 && p <= i.priceLow) {
      out.add(
        InvestCheck(
          CheckKind.low,
          '${i.name} menyentuh batas rugi',
          'Harganya sudah di batas bawah yang kamu tetapkan.',
          asset: i,
        ),
      );
    }
    final due = dueOf(i, now);
    if (due != null && due.isBefore(dayOf(now))) {
      out.add(
        InvestCheck(
          CheckKind.due,
          '${i.name} sudah jatuh tempo',
          'Catat pencairannya, atau ubah tanggalnya bila diperpanjang.',
          asset: i,
        ),
      );
    }
  }
  for (final i in list) {
    if (nextPlan(i, now) case final p? when p.late) {
      out.add(
        InvestCheck(
          CheckKind.plan,
          'Belum nabung ${i.name} bulan ini',
          'Jadwalnya tanggal ${p.on.day}.',
          asset: i,
        ),
      );
    }
  }
  final stale = [
    for (final (i, _) in held)
      if (!investKindOf(i.kind).byValue)
        if (pricedOn(i) case final d?
            when daysBetween(dayOf(d), dayOf(now)) > staleDays)
          i,
  ];
  if (stale.isNotEmpty) {
    out.add(
      InvestCheck(
        CheckKind.stale,
        stale.length == 1
            ? 'Harga ${stale.first.name} sudah lama'
            : '${stale.length} harga sudah lama',
        'Lebih dari sebulan belum diperbarui, jadi untung ruginya bisa meleset.',
      ),
    );
  }
  for (final (i, s) in held) {
    if (_bumpy.contains(i.kind) && total > 0 && s.value / total > heavyShare) {
      out.add(
        InvestCheck(
          CheckKind.heavy,
          '${i.name} ${(s.value / total * 100).round()}% dari investasimu',
          'Kalau harganya jatuh, hampir semua ikut terasa. Pertimbangkan menyebarnya.',
          asset: i,
        ),
      );
    }
  }
  if (target.isNotEmpty && total > 0) {
    MixGap? worst;
    var off = 0.0;
    for (final g in rebalance(list, target, now)) {
      final d = (g.have / total * 100 - g.target).abs();
      if (d > off) (worst, off) = (g, d);
    }
    if (worst != null && off > mixSlack) {
      out.add(
        InvestCheck(
          CheckKind.mix,
          'Susunan bergeser dari target',
          '${worst.kind.label} sekarang ${(worst.have / total * 100).round()}%, targetnya ${worst.target}%.',
        ),
      );
    }
  }
  return out;
}
