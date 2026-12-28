/// Hitungan investasi: modal rata-rata, nilai sekarang, untung/rugi, dan
/// susunan aset. Harga diisi sendiri, kecuali emas yang diminta mengikuti harga
/// dunia (lihat domain/rates.dart).
library;

import 'dart:math';

import '../data/models.dart';

/// Jenis aset. [lot] = isi satu lot (saham BEI dijual per 100 lembar).
/// [byValue] = dicatat dengan nominal rupiah saja, tanpa jumlah dan harga.
class InvestKind {
  const InvestKind(
    this.key,
    this.label,
    this.icon,
    this.color,
    this.unit, {
    this.lot = 1,
    this.byValue = false,
    this.hasDue = false,
    this.hint = '',
  });
  final String key, label, icon, unit, hint;
  final int color, lot;
  final bool byValue, hasDue;

  /// Satuan yang diketik pengguna.
  String get inputUnit => lot > 1 ? 'lot' : unit;
}

const investKinds = [
  InvestKind(
    'gold',
    'Emas',
    'coins',
    0xFFC99A06,
    'gram',
    hint: 'Contoh: Emas Antam',
  ),
  InvestKind(
    'fund',
    'Reksa dana',
    'pie',
    0xFF0CA678,
    'unit',
    hint: 'Contoh: Reksa dana pasar uang',
  ),
  InvestKind(
    'stock',
    'Saham',
    'invest',
    0xFF1C7ED6,
    'lembar',
    lot: 100,
    hint: 'Contoh: BBCA',
  ),
  InvestKind(
    'foreign',
    'Saham luar negeri',
    'trend',
    0xFF4263EB,
    'lembar',
    hint: 'Contoh: ETF S&P 500',
  ),
  InvestKind(
    'bond',
    'Obligasi & SBN',
    'bank',
    0xFFE8590C,
    'rupiah',
    byValue: true,
    hasDue: true,
    hint: 'Contoh: Sukuk Ritel',
  ),
  InvestKind(
    'deposit',
    'Deposito',
    'lock',
    0xFF7048E8,
    'rupiah',
    byValue: true,
    hasDue: true,
    hint: 'Contoh: Deposito 6 bulan',
  ),
  InvestKind(
    'crypto',
    'Kripto',
    'coin',
    0xFFF08C00,
    'koin',
    hint: 'Contoh: Bitcoin',
  ),
  InvestKind(
    'other',
    'Lainnya',
    'layers',
    0xFF64748B,
    'rupiah',
    byValue: true,
    hint: 'Contoh: Tanah kavling',
  ),
];

InvestKind investKindOf(String key) =>
    investKinds.where((k) => k.key == key).firstOrNull ?? investKinds.last;

/// Sisa pembulatan jumlah unit yang dianggap habis.
const _eps = 1e-9;

int _order(InvestTrade a, InvestTrade b) {
  final d = dayOf(a.at).compareTo(dayOf(b.at));
  // Di hari yang sama beli didahulukan, supaya beli lalu jual tetap sah.
  return d != 0 ? d : a.kind.index.compareTo(b.kind.index);
}

List<InvestTrade> sortedTrades(Investment i) => [...i.trades]..sort(_order);

/// Harga per unit yang berlaku pada [at]: yang terakhir diketahui sebelum atau
/// pada tanggal itu. Harga yang diisi sendiri mengalahkan harga transaksi di
/// hari yang sama. Null bila belum ada harga sama sekali.
double? priceAt(Investment i, DateTime at) {
  final day = dayOf(at);
  DateTime? best;
  double? price;
  void offer(DateTime d, double p) {
    d = dayOf(d);
    if (p <= 0 || d.isAfter(day)) return;
    if (best == null || !d.isBefore(best!)) {
      best = d;
      price = p;
    }
  }

  for (final t in sortedTrades(i)) {
    if (t.kind != TradeKind.income) offer(t.at, t.price);
  }
  for (final p in [...i.prices]..sort((a, b) => a.at.compareTo(b.at))) {
    offer(p.at, p.price);
  }
  return price;
}

/// Tanggal harga terakhir diperbarui (sendiri atau lewat transaksi).
DateTime? pricedOn(Investment i) {
  DateTime? d;
  for (final x in [
    for (final p in i.prices) p.at,
    for (final t in i.trades)
      if (t.kind != TradeKind.income) t.at,
  ]) {
    if (d == null || x.isAfter(d)) d = x;
  }
  return d;
}

/// Menyimpan harga [price] untuk tanggal [at]; satu harga per hari.
void setPrice(Investment i, DateTime at, double price) {
  final day = dayOf(at);
  i.prices
    ..removeWhere((p) => dayOf(p.at) == day)
    ..add(PricePoint(day, price))
    ..sort((a, b) => a.at.compareTo(b.at));
}

class InvestStat {
  const InvestStat({
    required this.qty,
    required this.cost,
    required this.value,
    required this.realized,
    required this.income,
    required this.spent,
  });
  final double qty;

  /// Modal dari unit yang masih dimiliki (sudah termasuk biaya beli).
  final int cost;
  final int value;

  /// Untung/rugi dari unit yang sudah dijual.
  final int realized;

  /// Dividen, bunga, atau kupon yang diterima.
  final int income;

  /// Semua uang yang pernah dipakai membeli.
  final int spent;

  bool get held => qty > _eps;
  int get gain => value - cost;
  double get gainRatio => cost <= 0 ? 0 : gain / cost;
  int get total => gain + realized + income;
  double get totalRatio => spent <= 0 ? 0 : total / spent;
}

/// Ringkasan [i] sampai akhir hari [at], dengan modal rata-rata.
InvestStat investStat(Investment i, DateTime at) {
  final day = dayOf(at);
  var qty = 0.0, cost = 0.0;
  var realized = 0.0;
  var income = 0, spent = 0;
  for (final t in sortedTrades(i)) {
    if (dayOf(t.at).isAfter(day)) break;
    switch (t.kind) {
      case TradeKind.buy:
        qty += t.qty;
        cost += t.cash;
        spent += t.cash;
      case TradeKind.sell:
        // Menjual lebih dari yang dimiliki dianggap menjual semuanya.
        final part = qty <= _eps ? 0.0 : min(1.0, t.qty / qty);
        realized += t.cash - cost * part;
        cost -= cost * part;
        qty = max(0, qty - t.qty);
        if (qty <= _eps) qty = cost = 0;
      case TradeKind.income:
        income += t.cash;
    }
  }
  return InvestStat(
    qty: qty,
    cost: cost.round(),
    value: (qty * (priceAt(i, day) ?? 0)).round(),
    realized: realized.round(),
    income: income,
    spent: spent,
  );
}

/// Unit terbanyak yang boleh dijual pada [at] tanpa membuat penjualan lain
/// kekurangan barang. [except] = catatan yang sedang diubah.
double sellableAt(Investment i, DateTime at, {String? except}) {
  final day = dayOf(at);
  var qty = 0.0;
  double? low;
  for (final t in sortedTrades(i)) {
    if (t.id == except || t.kind == TradeKind.income) continue;
    if (low == null && dayOf(t.at).isAfter(day)) low = qty;
    qty += t.kind == TradeKind.buy ? t.qty : -t.qty;
    if (low != null) low = min(low, qty);
  }
  return max(0, low ?? qty);
}

/// Benar bila tidak ada penjualan yang melebihi unit yang dimiliki saat itu.
bool tradesValid(Iterable<InvestTrade> trades) {
  var qty = 0.0;
  for (final t in [...trades]..sort(_order)) {
    if (t.kind == TradeKind.income) continue;
    qty += t.kind == TradeKind.buy ? t.qty : -t.qty;
    if (qty < -1e-6) return false;
  }
  return true;
}

/// Jumlah seluruh aset pada [at].
InvestStat portfolio(Iterable<Investment> list, DateTime at) {
  var cost = 0, value = 0, realized = 0, income = 0, spent = 0;
  for (final i in list) {
    final s = investStat(i, at);
    cost += s.cost;
    value += s.value;
    realized += s.realized;
    income += s.income;
    spent += s.spent;
  }
  return InvestStat(
    qty: value > 0 || cost > 0 ? 1 : 0,
    cost: cost,
    value: value,
    realized: realized,
    income: income,
    spent: spent,
  );
}

/// Nilai seluruh aset di akhir tiap bulan, [months] bulan terakhir.
List<(DateTime, int)> portfolioHistory(
  Iterable<Investment> list,
  DateTime now, {
  int months = 12,
}) => [
  for (var k = months - 1; k >= 0; k--)
    (
      DateTime(now.year, now.month - k, 1),
      portfolio(
        list,
        k == 0 ? now : DateTime(now.year, now.month - k + 1, 0),
      ).value,
    ),
];

/// Nilai per jenis aset, terbesar di atas.
List<(InvestKind, int)> allocation(Iterable<Investment> list, DateTime at) {
  final by = <InvestKind, int>{};
  for (final i in list) {
    final v = investStat(i, at).value;
    if (v > 0) {
      by.update(investKindOf(i.kind), (x) => x + v, ifAbsent: () => v);
    }
  }
  return [for (final e in by.entries) (e.key, e.value)]
    ..sort((a, b) => b.$2.compareTo(a.$2));
}

/// Angka dengan paling banyak [digits] desimal, format Indonesia
/// ("1.234,5678"). Jumlah kripto dan unit reksa dana perlu desimal panjang.
String fmtUnits(double v, {int digits = 8}) {
  final s = v.toStringAsFixed(digits);
  final dot = s.indexOf('.');
  final whole = dot < 0 ? s : s.substring(0, dot);
  final frac = dot < 0
      ? ''
      : s.substring(dot + 1).replaceAll(RegExp(r'0+$'), '');
  final grouped = whole.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]}.',
  );
  return frac.isEmpty ? grouped : '$grouped,$frac';
}

/// Membaca angka berformat Indonesia ("1.234,56"). Titik dianggap pemisah
/// ribuan bila diikuti tepat tiga angka, selain itu dianggap koma ("0.5").
double? parseUnits(String s) {
  var t = s.replaceAll(RegExp(r'[^\d.,]'), '');
  if (t.isEmpty) return null;
  if (t.contains(',')) {
    t = t.replaceAll('.', '').replaceFirst(',', '.');
    if (t.contains(',')) return null;
  } else if (RegExp(r'^[1-9]\d{0,2}(\.\d{3})+$').hasMatch(t)) {
    t = t.replaceAll('.', '');
  }
  final v = double.tryParse(t);
  return v == null || !v.isFinite ? null : v;
}

/// Jumlah yang dimiliki dalam satuan yang dikenal: "5 lot", "2,5 gram".
String qtyLabel(InvestKind k, double qty) {
  if (k.byValue) return '';
  if (k.lot > 1) {
    final lots = qty / k.lot;
    if ((lots - lots.round()).abs() < 1e-9) {
      return '${fmtUnits(lots)} ${k.inputUnit}';
    }
  }
  return '${fmtUnits(qty)} ${k.unit}';
}
