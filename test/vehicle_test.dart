import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/vehicle.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 6);

  test('pengingat pajak, STNK, dan servis', () {
    final v = Vehicle(
      id: 'v',
      name: 'Vario',
      odometer: 18450,
      taxDue: DateTime(2026, 12, 25),
      plateDue: DateTime(2026, 11, 30),
      lastServiceAt: DateTime(2026, 10, 1),
      lastServiceKm: 16600,
    );
    expect(v.serviceKm, 2000);
    expect(v.serviceMonths, 2);
    final a = {for (final x in vehicleAlerts(v, now)) x.kind: x};
    expect(a['tax']!.days, 19);
    expect(a['tax']!.soon, isTrue);
    expect(a['plate']!.overdue, isTrue);
    expect(a['service']!.kmLeft, 150);
    expect(a['service']!.days, -5);
    expect(
      Vehicle(id: 'c', name: 'Avanza', kind: VehicleKind.car).serviceKm,
      5000,
    );
  });

  test('mencatat biaya memajukan jadwal', () {
    final v = Vehicle(
      id: 'v',
      name: 'Vario',
      odometer: 100,
      taxDue: DateTime(2026, 12, 25),
      plateDue: DateTime(2027, 12, 25),
    );
    applyVehicleCost(v, VehicleCost.service, now, 18500);
    expect(v.lastServiceAt, now);
    expect(v.lastServiceKm, 18500);
    expect(v.odometer, 18500);
    applyVehicleCost(v, VehicleCost.tax, now, null);
    expect(v.taxDue, DateTime(2027, 12, 25));
    applyVehicleCost(v, VehicleCost.plate, now, null);
    expect(v.plateDue, DateTime(2032, 12, 25));
    expect(v.taxDue, DateTime(2028, 12, 25));
  });

  test('ringkasan biaya per kendaraan', () {
    Txn t(int a, int days, {String? v = 'v'}) => Txn(
      id: newId(),
      bookId: 'b',
      kind: TxKind.expense,
      amount: a,
      categoryId: 'c',
      accountId: 'a',
      occurredAt: now.subtract(Duration(days: days)),
    )..vehicleId = v;
    final v = Vehicle(id: 'v', name: 'Vario');
    final s = vehicleSummary(v, [
      t(120000, 10),
      t(240000, 100),
      t(500000, 400),
      t(99999, 5, v: null),
    ], now);
    expect(s.total, 860000);
    expect(s.perMonth, 30000);
    expect(s.count, 3);
  });

  test('cicilan bertenor: progres dan jatuh tempo', () {
    final d =
        Debt(
            id: 'd',
            person: 'Leasing',
            amount: 36 * 980000,
            paid: 12 * 980000,
            startDate: DateTime(2025, 11, 5),
          )
          ..tenor = 36
          ..installment = 980000
          ..payDay = 31;
    expect(d.isInstallment, isTrue);
    expect(d.paidCount, 12);
    // cicilan ke-13 jatuh di Desember 2026, tanggal 31
    expect(nextInstallmentDue(d), DateTime(2026, 12, 31));
    d.payDay = 5;
    expect(nextInstallmentDue(d), DateTime(2026, 12, 5));
    expect(installmentEnd(d), DateTime(2028, 11, 5));
    d.paid = d.amount;
    expect(nextInstallmentDue(d), isNull);
    final j = Debt.fromJson(d.toJson());
    expect(j.tenor, 36);
    expect(j.installment, 980000);
  });

  test('kendaraan tersimpan, dicadangkan, dan data contoh terhapus', () async {
    final r = Repository(null);
    await seedDefaults(r, withSamples: true);
    expect(r.vehicles.single.name, 'Vario 125');
    expect(r.debt(r.vehicles.single.debtId)!.paidCount, 12);
    expect(r.allTxns.where((t) => t.vehicleId != null), hasLength(5));
    expect(dataTables, contains(tVehicles));
    final back = Vehicle.fromJson(r.vehicles.single.toJson());
    expect(back.plate, 'DD 4821 KQ');
    await r.removeSamples();
    expect(r.vehicles, isEmpty);
  });
}
