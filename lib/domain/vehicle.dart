import '../data/models.dart';
import 'calc.dart';

/// Pengingat kendaraan (pajak, STNK 5 tahunan, servis).
class VehicleAlert {
  const VehicleAlert(this.kind, this.label, this.days, {this.kmLeft});
  final String kind; // tax | plate | service
  final String label;

  /// Hari tersisa (negatif = terlambat). Null bila hanya berdasarkan km.
  final int? days;
  final int? kmLeft;

  bool get overdue =>
      (days != null && days! < 0) || (kmLeft != null && kmLeft! <= 0);
  bool get soon =>
      overdue ||
      (days != null && days! <= 30) ||
      (kmLeft != null && kmLeft! <= 300);
}

int _daysTo(DateTime d, DateTime now) => daysBetween(now, d);

/// Jatuh tempo berikutnya setelah dibayar pada [at]. Yang menunggak beberapa
/// periode dilunasi sekaligus, jadi tanggalnya maju sampai lewat [at].
DateTime nextDueAfter(DateTime? due, DateTime at, int months) {
  if (due == null) return addMonths(dayOf(at), months);
  var n = months;
  while (!dayOf(addMonths(due, n)).isAfter(dayOf(at))) {
    n += months;
  }
  return addMonths(due, n);
}

/// Tanggal servis berikutnya menurut waktu.
DateTime? nextServiceDate(Vehicle v) => v.lastServiceAt == null
    ? null
    // 31 Agu + 6 bulan = 28/29 Feb, bukan 3 Maret.
    : addMonths(v.lastServiceAt!, v.serviceMonths);

/// Odometer saat servis berikutnya.
int? nextServiceKm(Vehicle v) =>
    v.lastServiceKm == null ? null : v.lastServiceKm! + v.serviceKm;

List<VehicleAlert> vehicleAlerts(Vehicle v, DateTime now) {
  final out = <VehicleAlert>[];
  if (v.taxDue != null) {
    out.add(VehicleAlert('tax', 'Pajak tahunan', _daysTo(v.taxDue!, now)));
  }
  if (v.plateDue != null) {
    out.add(VehicleAlert('plate', 'STNK 5 tahunan', _daysTo(v.plateDue!, now)));
  }
  final sd = nextServiceDate(v);
  final sk = nextServiceKm(v);
  final days = sd == null ? null : _daysTo(sd, now);
  // Km servis terakhir terisi tetapi odometernya belum: belum bisa dihitung.
  final kmLeft = sk == null || v.odometer <= 0 ? null : sk - v.odometer;
  if (days != null || kmLeft != null) {
    out.add(VehicleAlert('service', 'Servis berkala', days, kmLeft: kmLeft));
  }
  return out;
}

/// Jenis biaya kendaraan → nama subkategori bawaan di bawah induknya.
enum VehicleCost { fuel, service, part, tax, plate, wash, parking, other }

const vehicleCostInfo = {
  VehicleCost.fuel: ('Bensin', 'fuel', 'Transportasi/Bensin'),
  VehicleCost.service: ('Servis', 'tools', 'Kendaraan/Servis'),
  VehicleCost.part: ('Ganti part', 'tire', 'Kendaraan/Ganti part'),
  VehicleCost.tax: ('Pajak tahunan', 'scales', 'Kendaraan/Pajak kendaraan'),
  VehicleCost.plate: ('STNK 5 tahunan', 'scales', 'Kendaraan/Pajak kendaraan'),
  VehicleCost.wash: ('Cuci', 'water', 'Kendaraan/Cuci'),
  VehicleCost.parking: ('Parkir & tol', 'parking', 'Transportasi/Parkir'),
  VehicleCost.other: ('Lainnya', 'dots', 'Kendaraan'),
};

/// Memperbarui jadwal kendaraan setelah satu biaya dicatat.
void applyVehicleCost(Vehicle v, VehicleCost c, DateTime at, int? km) {
  if (km != null && km > v.odometer) v.odometer = km;
  switch (c) {
    case VehicleCost.service:
      // Servis lama yang baru dicatat tidak memundurkan jadwal servis.
      final last = v.lastServiceAt;
      if (last != null && dayOf(at).isBefore(dayOf(last))) break;
      v.lastServiceAt = at;
      // Odometernya tidak diisi: pakai yang terakhir diketahui. Tanpa ini
      // peringatan servis menurut km tetap menyala walau baru diservis.
      if (km != null || v.odometer > 0) v.lastServiceKm = km ?? v.odometer;
    case VehicleCost.tax:
      v.taxDue = nextDueAfter(v.taxDue, at, 12);
    case VehicleCost.plate:
      v.plateDue = nextDueAfter(v.plateDue, at, 60);
      // Perpanjangan 5 tahunan sekaligus membayar pajak tahun itu.
      v.taxDue = nextDueAfter(v.taxDue, at, 12);
    default:
      break;
  }
}

class VehicleSummary {
  VehicleSummary(this.total, this.byCategory, this.perMonth, this.count);
  final int total;
  final Map<String?, int> byCategory;

  /// Rata-rata biaya per bulan selama 12 bulan terakhir.
  final int perMonth;
  final int count;
}

VehicleSummary vehicleSummary(Vehicle v, List<Txn> txns, DateTime now) {
  final mine = txns.where((t) => !t.deleted && t.vehicleId == v.id).toList();
  // Dua belas bulan kalender termasuk bulan ini, sama dengan pembaginya.
  final since = DateTime(now.year, now.month - 11);
  final year = mine.where((t) => !t.occurredAt.isBefore(since));
  // Kendaraan yang baru dicatat dibagi bulan berjalannya, bukan setahun penuh.
  final first = mine.fold<DateTime?>(
    null,
    (a, t) => a == null || t.occurredAt.isBefore(a) ? t.occurredAt : a,
  );
  final months = first == null
      ? 12
      : ((now.year - first.year) * 12 + now.month - first.month + 1).clamp(
          1,
          12,
        );
  final total = mine.fold(0, (a, t) => a + t.amount);
  final yearTotal = year.fold(0, (a, t) => a + t.amount);
  return VehicleSummary(
    total,
    byCategory(mine, TxKind.expense),
    (yearTotal / months).round(),
    mine.length,
  );
}

// ---------------------------------------------------------------- cicilan bertenor

/// Tanggal jatuh tempo cicilan berikutnya (null bila lunas atau bukan cicilan).
DateTime? nextInstallmentDue(Debt d) {
  if (!d.isInstallment || d.settled || d.paidCount >= d.tenor) return null;
  return installmentDate(d, d.paidCount + 1);
}

/// Jatuh tempo cicilan ke-[n]; yang pertama sebulan setelah mulai kredit.
DateTime installmentDate(Debt d, int n) {
  final s = d.startDate;
  final last = DateTime(s.year, s.month + n + 1, 0).day;
  return DateTime(s.year, s.month + n, d.payDay.clamp(1, last));
}

/// Cicilan yang belum dibayar, berurutan sampai lunas. [pay] cicilan terakhir
/// bisa lebih kecil dari biasanya.
Iterable<({int n, DateTime date, int pay})> installmentsLeft(Debt d) sync* {
  if (!d.isInstallment || d.settled) return;
  var left = d.remaining;
  // Yang sudah dibayar sebagian tinggal kurangnya.
  var due = d.installment - (d.paid - d.paidCount * d.installment);
  for (var n = d.paidCount + 1; n <= d.tenor && left > 0; n++) {
    final pay = due < left ? due : left;
    due = d.installment;
    yield (n: n, date: installmentDate(d, n), pay: pay);
    left -= pay;
  }
}

/// Yang harus dibayar untuk cicilan berikutnya.
int nextInstallmentPay(Debt d) => installmentsLeft(d).firstOrNull?.pay ?? 0;

/// Bulan pelunasan terakhir.
DateTime? installmentEnd(Debt d) {
  if (!d.isInstallment) return null;
  final s = d.startDate;
  final last = DateTime(s.year, s.month + d.tenor + 1, 0).day;
  return DateTime(s.year, s.month + d.tenor, d.payDay.clamp(1, last));
}
