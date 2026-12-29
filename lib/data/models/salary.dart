import 'entity.dart';

/// Satu cicilan yang direncanakan dari sebuah [Salary].
class SalaryPart {
  SalaryPart(this.amount, {this.date});
  final int amount;

  /// Tanggal yang dijanjikan. Null = belum tahu.
  final DateTime? date;
  Json toJson() => {'amount': amount, if (date case final d?) 'date': ymd(d)};
  factory SalaryPart.fromJson(Map j) => SalaryPart(
    (j['amount'] as num?)?.toInt() ?? 0,
    date: j['date'] == null ? null : parseYmd(j['date'] as String),
  );
}

/// Gaji yang dibayar bertahap, mis. 2 juta menjadi 800, 800, dan 400 ribu.
/// Uang yang sudah masuk tidak disimpan di sini, tetapi dihitung dari
/// pemasukan yang tertaut (lihat domain/salary.dart), jadi menghapus atau
/// mengubah pemasukannya langsung mengubah sisanya.
class Salary extends Entity {
  Salary({
    required super.id,
    required this.name,
    required this.amount,
    this.payer = '',
    List<SalaryPart>? parts,
    DateTime? createdAt,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : parts = parts ?? [],
       createdAt = createdAt ?? DateTime.now();
  String name;

  /// Gaji seluruhnya.
  int amount;

  /// Kantor atau orang yang membayar, boleh kosong.
  String payer;

  /// Rencana cicilannya, berurutan. Jumlahnya boleh kurang dari [amount]:
  /// sisanya belum dijadwalkan.
  List<SalaryPart> parts;
  DateTime createdAt;

  static const _k = ['name', 'amount', 'payer', 'parts', 'created_at'];
  @override
  Json fields() => {
    'name': name,
    'amount': amount,
    'payer': payer,
    'parts': [for (final p in parts) p.toJson()],
    'created_at': createdAt.toUtc().toIso8601String(),
  };
  factory Salary.fromJson(Json j) => Salary(
    id: j['id'],
    name: j['name'] ?? '',
    amount: (j['amount'] as num?)?.toInt() ?? 0,
    payer: j['payer'] ?? '',
    parts: [
      for (final p in (j['parts'] as List?) ?? const [])
        if (p is Map) SalaryPart.fromJson(p),
    ],
    createdAt: jsonTime(j['created_at']).toLocal(),
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}
