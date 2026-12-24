/// Hitungan masa depan: harga setelah inflasi, dana pensiun, dan nabung rutin.
/// Bunga dan inflasi dalam persen per tahun.
library;

import 'dart:math';

/// Batas supaya angka ekstrem tidak meluap dari bilangan bulat di web.
int _int(double v) => v.isNaN ? 0 : v.clamp(0, 9e15).round();

double _monthly(double yearly) => yearly / 100 / 12;

int futureCost(int cost, double inflation, int years) =>
    _int(cost * pow(1 + inflation / 100, years).toDouble());

/// Hasil menabung [monthly] tiap akhir bulan dengan modal awal [start].
int grow(int start, int monthly, double yearly, int months) {
  final i = _monthly(yearly);
  if (i == 0) return _int(start + monthly * months.toDouble());
  final f = pow(1 + i, months).toDouble();
  return _int(start * f + monthly * (f - 1) / i);
}

/// Setoran per bulan supaya [target] tercapai, setelah modal awal ikut tumbuh.
int monthlyFor(int target, int start, double yearly, int months) {
  if (months <= 0) return max(0, target - start);
  final i = _monthly(yearly);
  if (i == 0) return max(0, ((target - start) / months).ceil());
  final f = pow(1 + i, months).toDouble();
  final left = target - start * f;
  return left <= 0 ? 0 : _int((left * i / (f - 1)).ceilToDouble());
}

/// Dana yang harus siap saat pensiun untuk membiayai [cost] per bulan (harga
/// hari ini) selama [span] tahun, sementara sisanya tetap tumbuh.
int pensionFund(
  int cost,
  int yearsToGo,
  int span,
  double inflation,
  double yearly,
) {
  final first = cost * 12 * pow(1 + inflation / 100, yearsToGo).toDouble();
  final real = (1 + yearly / 100) / (1 + inflation / 100) - 1;
  if (real.abs() < 1e-9) return _int(first * span);
  // Diambil di awal tahun, jadi tahun pertama tidak sempat tumbuh.
  return _int(first * (1 - pow(1 + real, -span)) / real * (1 + real));
}
