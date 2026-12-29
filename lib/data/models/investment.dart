import 'entity.dart';

enum TradeKind {
  buy,
  sell,
  income,

  /// Unit tambahan tanpa membayar: saham bonus, dividen saham, staking.
  bonus,

  /// Pecah atau gabung saham: jumlah unit dikali [InvestTrade.ratio].
  split,
}

/// Satu catatan jual/beli/hasil investasi. Bila uangnya keluar-masuk dompet,
/// transaksinya memakai [id] yang sama (lihat data/invest_ops.dart).
class InvestTrade {
  InvestTrade({
    required this.id,
    required this.kind,
    required this.at,
    this.qty = 0,
    required this.amount,
    this.fee = 0,
    this.note = '',
    this.ratio = 1,
    this.fx,
  });
  final String id;
  TradeKind kind;
  DateTime at;

  /// Jumlah unit (gram, lembar, unit penyertaan); 0 untuk hasil.
  double qty;

  /// Nilai barangnya dalam rupiah, belum termasuk biaya.
  int amount;
  int fee;
  String note;

  /// Pecah saham: 1 lembar menjadi [ratio] lembar (di bawah 1 = digabung).
  double ratio;

  /// Kurs rupiah saat transaksi, untuk aset bermata uang asing.
  double? fx;

  /// Benar bila ada uang yang berpindah.
  bool get hasMoney => kind.index <= TradeKind.income.index;

  /// Harga per unit saat transaksi.
  double get price => qty <= 0 ? 0 : amount / qty;

  /// Uang yang benar-benar keluar (beli) atau masuk (jual, hasil).
  int get cash => kind == TradeKind.buy ? amount + fee : amount - fee;

  Json toJson() => {
    'id': id,
    'kind': kind.name,
    'at': ymd(at),
    'qty': qty,
    'amount': amount,
    'fee': fee,
    'note': note,
    if (ratio != 1) 'ratio': ratio,
    'fx': ?fx,
  };
  factory InvestTrade.fromJson(Json j) => InvestTrade(
    id: j['id'] as String,
    kind: TradeKind.values.asNameMap()[j['kind']] ?? TradeKind.buy,
    at: parseYmd(j['at'] as String),
    qty: (j['qty'] as num?)?.toDouble() ?? 0,
    amount: (j['amount'] as num?)?.toInt() ?? 0,
    fee: (j['fee'] as num?)?.toInt() ?? 0,
    note: j['note'] as String? ?? '',
    ratio: switch (j['ratio']) {
      final num v when v > 0 && v.isFinite => v.toDouble(),
      _ => 1,
    },
    fx: (j['fx'] as num?)?.toDouble(),
  );
}

/// Harga per unit pada satu tanggal, diisi sendiri oleh pengguna.
class PricePoint {
  PricePoint(this.at, this.price, {this.fx});
  final DateTime at;

  /// Selalu dalam rupiah. [fx] = kurs yang dipakai bila asetnya berharga
  /// mata uang asing.
  final double price;
  final double? fx;
}

/// Satu aset investasi: emas, reksa dana, saham, deposito, dan lainnya.
class Investment extends Entity {
  Investment({
    required super.id,
    required this.name,
    this.kind = 'gold',
    List<InvestTrade>? trades,
    List<PricePoint>? prices,
    this.due,
    this.note = '',
    this.sort = 0,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : trades = trades ?? [],
       prices = prices ?? [];
  String name;

  /// Kunci jenis, lihat investKinds di domain/invest.dart.
  String kind;
  List<InvestTrade> trades;
  List<PricePoint> prices;

  /// Jatuh tempo (deposito, obligasi).
  DateTime? due;
  String note;
  int sort;

  /// Emas: harganya diisi sendiri tiap hari dari harga emas dunia.
  bool get followGold => extra['follow_gold'] == true;
  set followGold(bool v) =>
      v ? extra['follow_gold'] = true : extra.remove('follow_gold');

  /// Kripto: harganya diisi sendiri tiap hari dari pasar Indodax ([code]).
  bool get followCoin => extra['follow_coin'] == true;
  set followCoin(bool v) =>
      v ? extra['follow_coin'] = true : extra.remove('follow_coin');

  /// Kode di bursa: "BBCA", "BTC".
  String get code => extra['code'] as String? ?? '';
  set code(String v) =>
      v.isEmpty ? extra.remove('code') : extra['code'] = v.toUpperCase();

  /// Dompet tempat aset ini disimpan (akun sekuritas, aplikasi, bank).
  String? get accountId => extra['account_id'] as String?;
  set accountId(String? v) =>
      v == null ? extra.remove('account_id') : extra['account_id'] = v;

  /// Mata uang harganya; null = rupiah.
  String? get currency => extra['currency'] as String?;
  set currency(String? v) => v == null || v == 'IDR'
      ? extra.remove('currency')
      : extra['currency'] = v;

  void _number(String k, num v) => v <= 0 ? extra.remove(k) : extra[k] = v;

  /// Bunga atau kupon, persen per tahun sebelum pajak (0 = tidak diisi).
  double get rate => (extra['rate'] as num?)?.toDouble() ?? 0;
  set rate(double v) => _number('rate', v);

  /// Potongan pajak bunga dalam persen; null = tarif umum jenisnya.
  double? get taxPct => (extra['tax_pct'] as num?)?.toDouble();
  set taxPct(double? v) =>
      v == null ? extra.remove('tax_pct') : extra['tax_pct'] = v;

  /// Bunga dibayar tiap berapa bulan (0 = sekaligus saat jatuh tempo).
  int get payEvery => (extra['pay_every'] as num?)?.toInt() ?? 0;
  set payEvery(int v) => _number('pay_every', v);

  /// Diperpanjang otomatis tiap berapa bulan (ARO); 0 = tidak.
  int get rollMonths => (extra['roll'] as num?)?.toInt() ?? 0;
  set rollMonths(int v) => _number('roll', v);

  /// Harga per unit (rupiah) untuk diingatkan: ambil untung dan batas rugi.
  double get priceHigh => (extra['price_high'] as num?)?.toDouble() ?? 0;
  set priceHigh(double v) => _number('price_high', v);
  double get priceLow => (extra['price_low'] as num?)?.toDouble() ?? 0;
  set priceLow(double v) => _number('price_low', v);

  /// Nabung rutin: nominal tiap bulan pada tanggal [planDay].
  int get planAmount => (extra['plan_amount'] as num?)?.toInt() ?? 0;
  set planAmount(int v) => _number('plan_amount', v);
  int get planDay => ((extra['plan_day'] as num?)?.toInt() ?? 1).clamp(1, 31);
  set planDay(int v) => _number('plan_day', v);

  /// Hari rencananya dibuat; jadwal sebelum itu tidak dianggap terlewat.
  DateTime? get planSince => DateTime.tryParse('${extra['plan_since']}');
  set planSince(DateTime? v) =>
      v == null ? extra.remove('plan_since') : extra['plan_since'] = ymd(v);

  static const _k = ['name', 'kind', 'trades', 'prices', 'due', 'note', 'sort'];
  @override
  Json fields() => {
    'name': name,
    'kind': kind,
    'trades': [for (final t in trades) t.toJson()],
    'prices': [
      for (final p in prices) {'at': ymd(p.at), 'price': p.price, 'fx': ?p.fx},
    ],
    'due': due == null ? null : ymd(due!),
    'note': note,
    'sort': sort,
  };
  factory Investment.fromJson(Json j) => Investment(
    id: j['id'],
    name: j['name'] ?? '',
    kind: j['kind'] ?? 'other',
    trades: [
      for (final x in j['trades'] as List? ?? const [])
        InvestTrade.fromJson(Json.from(x as Map)),
    ],
    prices: [
      for (final x in j['prices'] as List? ?? const [])
        PricePoint(
          parseYmd((x as Map)['at'] as String),
          (x['price'] as num).toDouble(),
          fx: (x['fx'] as num?)?.toDouble(),
        ),
    ],
    due: j['due'] == null ? null : parseYmd(j['due']),
    note: j['note'] ?? '',
    sort: j['sort'] ?? 0,
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}
