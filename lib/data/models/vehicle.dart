import 'entity.dart';
import 'txn.dart';

enum VehicleKind { motor, car }

/// Kendaraan pribadi: jadwal pajak tahunan, STNK 5 tahunan, dan servis berkala.
/// Biaya (bensin, servis, part, pajak) adalah transaksi yang ditandai [Txn.vehicleId].
class Vehicle extends Entity {
  Vehicle({
    required super.id,
    required this.name,
    this.kind = VehicleKind.motor,
    this.plate = '',
    this.color = 0xFF1C7ED6,
    this.taxDue,
    this.plateDue,
    this.odometer = 0,
    int? serviceKm,
    int? serviceMonths,
    this.lastServiceAt,
    this.lastServiceKm,
    this.debtId,
    this.sort = 0,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : serviceKm = serviceKm ?? (kind == VehicleKind.motor ? 2000 : 5000),
       serviceMonths = serviceMonths ?? (kind == VehicleKind.motor ? 2 : 6);
  String name;
  VehicleKind kind;
  String plate;
  int color;

  /// Pajak tahunan (tanggal di STNK).
  DateTime? taxDue;

  /// Ganti plat / STNK 5 tahunan.
  DateTime? plateDue;
  int odometer;
  int serviceKm;
  int serviceMonths;
  DateTime? lastServiceAt;
  int? lastServiceKm;

  /// Utang cicilan yang terkait (kalau kendaraan masih kredit).
  String? debtId;
  int sort;

  static const _k = [
    'name',
    'kind',
    'plate',
    'color',
    'tax_due',
    'plate_due',
    'odometer',
    'service_km',
    'service_months',
    'last_service_at',
    'last_service_km',
    'debt_id',
    'sort',
  ];
  @override
  Json fields() => {
    'name': name,
    'kind': kind.name,
    'plate': plate,
    'color': colorToHex(color),
    'tax_due': taxDue == null ? null : ymd(taxDue!),
    'plate_due': plateDue == null ? null : ymd(plateDue!),
    'odometer': odometer,
    'service_km': serviceKm,
    'service_months': serviceMonths,
    'last_service_at': lastServiceAt == null ? null : ymd(lastServiceAt!),
    'last_service_km': lastServiceKm,
    'debt_id': debtId,
    'sort': sort,
  };
  factory Vehicle.fromJson(Json j) => Vehicle(
    id: j['id'],
    name: j['name'] ?? '',
    kind: VehicleKind.values.asNameMap()[j['kind']] ?? VehicleKind.motor,
    plate: j['plate'] ?? '',
    color: hexToColor(j['color']),
    taxDue: j['tax_due'] == null ? null : parseYmd(j['tax_due']),
    plateDue: j['plate_due'] == null ? null : parseYmd(j['plate_due']),
    odometer: (j['odometer'] as num?)?.toInt() ?? 0,
    serviceKm: (j['service_km'] as num?)?.toInt(),
    serviceMonths: (j['service_months'] as num?)?.toInt(),
    lastServiceAt: j['last_service_at'] == null
        ? null
        : parseYmd(j['last_service_at']),
    lastServiceKm: (j['last_service_km'] as num?)?.toInt(),
    debtId: j['debt_id'],
    sort: j['sort'] ?? 0,
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}
