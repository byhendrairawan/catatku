import 'entity.dart';
import 'investment.dart';

/// Cara nilai barang berubah dari waktu ke waktu.
enum AssetTrend {
  /// Turun sama rata tiap bulan sampai nilai sisa (garis lurus).
  straight,

  /// Turun cepat di awal, lalu melambat (saldo menurun).
  declining,

  /// Tetap, sampai nilainya diperbarui sendiri.
  flat,

  /// Naik sekian persen setahun, mis. tanah.
  rising;

  bool get falls => this == straight || this == declining;
}

/// Barang atau properti yang dimiliki: HP, laptop, motor, rumah, dan lainnya.
/// Nilainya dihitung dari harga beli (lihat domain/asset.dart), jadi tidak ada
/// transaksi yang dibuat saat mencatatnya.
class OwnedAsset extends Entity {
  OwnedAsset({
    required super.id,
    required this.name,
    this.kind = 'other',
    required this.cost,
    DateTime? boughtAt,
    this.trend = AssetTrend.straight,
    this.lifeMonths = 60,
    this.residual = 0,
    this.growth = 0,
    List<PricePoint>? appraisals,
    this.debtId,
    this.vehicleId,
    this.note = '',
    this.endedAt,
    this.soldFor,
    this.saleTxnId,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : boughtAt = boughtAt ?? DateTime.now(),
       appraisals = appraisals ?? [];
  String name;

  /// Kunci jenis, lihat assetKinds di domain/asset.dart.
  String kind;
  int cost;
  DateTime boughtAt;
  AssetTrend trend;

  /// Perkiraan umur pakai sejak dibeli.
  int lifeMonths;

  /// Nilai sisa di akhir umur pakai.
  int residual;

  /// Kenaikan per tahun dalam persen, untuk [AssetTrend.rising].
  double growth;

  /// Nilai yang diisi sendiri pada satu tanggal, mis. harga pasaran bekas.
  /// Penyusutan berikutnya dihitung dari nilai terakhir.
  List<PricePoint> appraisals;

  /// Utang yang membiayai barang ini.
  String? debtId;

  /// Kendaraan yang sama di Rencana (pajak dan servisnya dicatat di sana).
  String? vehicleId;
  String note;

  /// Tanggal dijual, rusak, atau hilang. Null = masih dimiliki.
  DateTime? endedAt;

  /// Harga jual; null bila tidak dijual (rusak, hilang, diberikan).
  int? soldFor;
  String? saleTxnId;

  /// Akhir garansi; diingatkan dua minggu sebelumnya.
  DateTime? get warranty => switch (extra['warranty']) {
    final String s => parseYmd(s),
    _ => null,
  };
  set warranty(DateTime? v) =>
      v == null ? extra.remove('warranty') : extra['warranty'] = ymd(v);

  static const _k = [
    'name',
    'kind',
    'cost',
    'bought_at',
    'trend',
    'life_months',
    'residual',
    'growth',
    'appraisals',
    'debt_id',
    'vehicle_id',
    'note',
    'ended_at',
    'sold_for',
    'sale_txn_id',
  ];
  @override
  Json fields() => {
    'name': name,
    'kind': kind,
    'cost': cost,
    'bought_at': ymd(boughtAt),
    'trend': trend.name,
    'life_months': lifeMonths,
    'residual': residual,
    'growth': growth,
    'appraisals': [
      for (final p in appraisals) {'at': ymd(p.at), 'price': p.price},
    ],
    'debt_id': debtId,
    'vehicle_id': vehicleId,
    'note': note,
    'ended_at': endedAt == null ? null : ymd(endedAt!),
    'sold_for': soldFor,
    'sale_txn_id': saleTxnId,
  };
  factory OwnedAsset.fromJson(Json j) => OwnedAsset(
    id: j['id'],
    name: j['name'] ?? '',
    kind: j['kind'] ?? 'other',
    cost: (j['cost'] as num?)?.toInt() ?? 0,
    boughtAt: j['bought_at'] == null ? null : parseYmd(j['bought_at']),
    trend: AssetTrend.values.asNameMap()[j['trend']] ?? AssetTrend.flat,
    lifeMonths: (j['life_months'] as num?)?.toInt() ?? 60,
    residual: (j['residual'] as num?)?.toInt() ?? 0,
    growth: (j['growth'] as num?)?.toDouble() ?? 0,
    appraisals: [
      for (final x in j['appraisals'] as List? ?? const [])
        PricePoint(
          parseYmd((x as Map)['at'] as String),
          (x['price'] as num).toDouble(),
        ),
    ],
    debtId: j['debt_id'],
    vehicleId: j['vehicle_id'],
    note: j['note'] ?? '',
    endedAt: j['ended_at'] == null ? null : parseYmd(j['ended_at']),
    soldFor: (j['sold_for'] as num?)?.toInt(),
    saleTxnId: j['sale_txn_id'],
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}
