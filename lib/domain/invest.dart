/// Hitungan investasi: modal rata-rata, nilai sekarang, untung/rugi, dan
/// susunan aset. Harga diisi sendiri, kecuali emas dan kripto yang diminta
/// mengikuti harga pasar (lihat domain/rates.dart).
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
    'p2p',
    'P2P lending',
    'handcoins',
    0xFF0B7285,
    'rupiah',
    byValue: true,
    hasDue: true,
    hint: 'Contoh: Pendanaan UMKM',
  ),
  InvestKind(
    'pension',
    'Dana pensiun',
    'umbrella',
    0xFFD6336C,
    'rupiah',
    byValue: true,
    hint: 'Contoh: DPLK atau JHT',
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

/// Urutan di hari yang sama: pecah saham berlaku sejak pagi, lalu beli
/// didahulukan supaya beli lalu jual tetap sah.
int _rank(TradeKind k) => switch (k) {
  TradeKind.split => 0,
  TradeKind.buy => 1,
  TradeKind.bonus => 2,
  TradeKind.sell => 3,
  TradeKind.income => 4,
};

int _order(InvestTrade a, InvestTrade b) {
  final d = dayOf(a.at).compareTo(dayOf(b.at));
  return d != 0 ? d : _rank(a.kind).compareTo(_rank(b.kind));
}

/// Jumlah unit setelah catatan [t].
double _after(double qty, InvestTrade t) => switch (t.kind) {
  TradeKind.buy || TradeKind.bonus => qty + t.qty,
  TradeKind.sell => qty - t.qty,
  TradeKind.split => qty * t.ratio,
  TradeKind.income => qty,
};

List<InvestTrade> sortedTrades(Investment i) => [...i.trades]..sort(_order);

/// Harga per unit (dan kursnya) yang berlaku pada [at]: yang terakhir diketahui
/// sebelum atau pada tanggal itu. Harga yang diisi sendiri mengalahkan harga
/// transaksi di hari yang sama. Setelah saham dipecah, harga lamanya ikut
/// dibagi sampai ada harga baru. Null bila belum ada harga sama sekali.
({double price, double? fx, DateTime on})? quoteAt(Investment i, DateTime at) {
  final day = dayOf(at);
  final typed = [...i.prices]..sort((a, b) => a.at.compareTo(b.at));
  var k = 0;
  double? price, fx;
  DateTime? on;
  void takeTyped(bool Function(DateTime) upTo) {
    while (k < typed.length && upTo(dayOf(typed[k].at))) {
      final p = typed[k++];
      if (p.price <= 0) continue;
      price = p.price;
      fx = p.fx;
      on = dayOf(p.at);
    }
  }

  for (final t in sortedTrades(i)) {
    final d = dayOf(t.at);
    if (d.isAfter(day)) break;
    takeTyped((x) => x.isBefore(d));
    if (t.kind == TradeKind.split) {
      if (price != null) price = price! / t.ratio;
    } else if (t.hasMoney && t.kind != TradeKind.income && t.price > 0) {
      price = t.price;
      fx = t.fx;
      on = d;
    }
  }
  takeTyped((x) => !x.isAfter(day));
  return price == null ? null : (price: price!, fx: fx, on: on!);
}

double? priceAt(Investment i, DateTime at) => quoteAt(i, at)?.price;

/// Tanggal harga terakhir diperbarui (sendiri atau lewat transaksi).
DateTime? pricedOn(Investment i) {
  DateTime? d;
  for (final x in [
    for (final p in i.prices) p.at,
    for (final t in i.trades)
      if (t.kind == TradeKind.buy || t.kind == TradeKind.sell) t.at,
  ]) {
    if (d == null || x.isAfter(d)) d = x;
  }
  return d;
}

/// Menyimpan harga [price] untuk tanggal [at]; satu harga per hari.
void setPrice(Investment i, DateTime at, double price, {double? fx}) {
  final day = dayOf(at);
  i.prices
    ..removeWhere((p) => dayOf(p.at) == day)
    ..add(PricePoint(day, price, fx: fx))
    ..sort((a, b) => a.at.compareTo(b.at));
}

/// Merapikan harga yang diisi otomatis tiap hari supaya catatannya tidak terus
/// membesar: yang lebih tua dari empat bulan cukup satu per minggu, yang lebih
/// tua dari dua tahun satu per bulan. Harga terakhir tiap bulan selalu ada.
void thinPrices(Investment i, DateTime now) {
  final weekly = DateTime(now.year, now.month - 4, now.day);
  final monthly = DateTime(now.year - 2, now.month, now.day);
  String bucket(DateTime d) => d.isBefore(monthly)
      ? '${d.year}-${d.month}'
      : '${d.year}-${d.month}-${(d.day - 1) ~/ 7}';
  final all = [...i.prices]..sort((a, b) => a.at.compareTo(b.at));
  i.prices = [
    for (final (n, p) in all.indexed)
      if (!p.at.isBefore(weekly) ||
          n == all.length - 1 ||
          bucket(p.at) != bucket(all[n + 1].at))
        p,
  ];
}

/// Uang yang benar-benar didapat dari satu penjualan.
class Realized {
  const Realized(this.trade, this.cost);
  final InvestTrade trade;

  /// Modal dari unit yang dijual.
  final double cost;
  double get gain => trade.cash - cost;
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

/// Ringkasan [i] sampai akhir hari [at], dengan modal rata-rata. Unit bonus
/// menambah jumlah tanpa menambah modal; pecah saham tidak mengubah modal.
/// [onSell] dipanggil untuk tiap penjualan.
InvestStat investStat(
  Investment i,
  DateTime at, {
  void Function(Realized)? onSell,
}) {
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
        onSell?.call(Realized(t, cost * part));
        cost -= cost * part;
        qty = max(0, qty - t.qty);
        if (qty <= _eps) qty = cost = 0;
      case TradeKind.income:
        income += t.cash;
      case TradeKind.bonus || TradeKind.split:
        qty = _after(qty, t);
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
  // [scale]: satu unit pada [at] menjadi berapa unit setelah dipecah.
  var qty = 0.0, scale = 1.0;
  double? low;
  for (final t in sortedTrades(i)) {
    if (t.id == except || t.kind == TradeKind.income) continue;
    if (low == null && dayOf(t.at).isAfter(day)) low = qty;
    qty = _after(qty, t);
    if (low == null) continue;
    if (t.kind == TradeKind.split) scale *= t.ratio;
    low = min(low, qty / scale);
  }
  return max(0, low ?? qty);
}

/// Benar bila tidak ada penjualan yang melebihi unit yang dimiliki saat itu.
bool tradesValid(Iterable<InvestTrade> trades) {
  var qty = 0.0;
  for (final t in [...trades]..sort(_order)) {
    qty = _after(qty, t);
    if (qty < -1e-6) return false;
  }
  return true;
}

/// Untung aset bermata uang asing dibagi dua: dari harganya dan dari kursnya.
/// Null bila ada pembelian tanpa kurs, jadi pembagiannya tidak bisa dihitung.
({int price, int currency})? splitGain(Investment i, DateTime at) {
  final q = quoteAt(i, at);
  if (i.currency == null || q?.fx == null) return null;
  final day = dayOf(at);
  // Modal dalam mata uang asalnya, mengikuti cara modal rata-rata.
  var qty = 0.0, own = 0.0;
  for (final t in sortedTrades(i)) {
    if (dayOf(t.at).isAfter(day)) break;
    if (t.kind == TradeKind.buy) {
      if ((t.fx ?? 0) <= 0) return null;
      own += t.cash / t.fx!;
    } else if (t.kind == TradeKind.sell) {
      own -= qty <= _eps ? own : own * min(1.0, t.qty / qty);
    }
    qty = max(0, _after(qty, t));
    if (qty <= _eps) qty = own = 0;
  }
  final s = investStat(i, at);
  if (!s.held || own <= 0) return null;
  // Kurs saat beli dikalikan kenaikan harganya; sisanya pengaruh kurs.
  final price = ((s.value / q!.fx! - own) * (s.cost / own)).round();
  return (price: price, currency: s.gain - price);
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
