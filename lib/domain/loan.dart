/// Hitungan pinjaman: cicilan, total bunga, dan bunga sebenarnya.
library;

import 'dart:math';

import '../data/models.dart';
import '../data/repository.dart';

enum LoanMethod { flat, annuity }

class LoanResult {
  const LoanResult(this.principal, this.tenor, this.installment);
  final int principal, tenor, installment;
  int get total => installment * tenor;
  int get interest => max(0, total - principal);

  /// Bunga efektif per tahun (persen) yang setara dengan cicilan ini. Bunga
  /// flat terlihat kecil padahal efektifnya hampir dua kali lipat.
  double get effectiveRate => effectiveRateOf(principal, installment, tenor);
}

/// Cicilan per bulan untuk pokok [principal], bunga [rate] persen per tahun,
/// selama [tenor] bulan. Null bila isiannya belum lengkap.
LoanResult? loan(int principal, double rate, int tenor, LoanMethod method) {
  if (principal <= 0 || tenor <= 0 || rate < 0) return null;
  final i = rate / 1200;
  final double pay;
  if (i == 0) {
    pay = principal / tenor;
  } else if (method == LoanMethod.flat) {
    pay = principal / tenor + principal * i;
  } else {
    pay = principal * i / (1 - pow(1 + i, -tenor));
  }
  // Selisih pembulatan komputer (100000,0000001) jangan jadi rupiah tambahan.
  return LoanResult(principal, tenor, (pay - 1e-6).ceil());
}

double effectiveRateOf(int principal, int installment, int tenor) {
  if (principal <= 0 || tenor <= 0 || installment * tenor <= principal) {
    return 0;
  }
  var lo = 0.0, hi = 10.0; // per bulan
  for (var k = 0; k < 100; k++) {
    final mid = (lo + hi) / 2;
    final pv = installment * (1 - pow(1 + mid, -tenor)) / mid;
    pv > principal ? lo = mid : hi = mid;
  }
  return lo * 1200;
}

/// Teks persen dengan koma atau titik desimal ("1,99").
double parseRate(String s) =>
    double.tryParse(s.trim().replaceAll(',', '.').replaceAll('%', '')) ?? 0;

// ---------------------------------------------------------------- lunas utang

class PayoffDebt {
  const PayoffDebt(this.name, this.remaining, this.minimum, {this.rate = 0});
  final String name;
  final int remaining;

  /// Yang wajib dibayar tiap bulan (0 = bebas).
  final int minimum;

  /// Bunga per bulan atas sisa yang belum dibayar, dalam persen.
  final double rate;
}

/// Bunga kartu kredit per bulan bila sisa tagihan tidak dibayar penuh: batas
/// tertinggi dari Bank Indonesia.
const cardRatePerMonth = 1.75;

/// Utang yang masih berjalan: catatan utang plus kartu kredit dan paylater.
List<PayoffDebt> openDebtsOf(Repository r, DateTime now) => [
  for (final d in r.debts)
    if (d.kind == DebtKind.owe && d.remaining > 0)
      PayoffDebt(d.person, d.remaining, _minimum(d, now)),
  for (final a in r.accounts)
    if (r.balanceToday(a) < 0)
      PayoffDebt(
        a.name,
        -r.balanceToday(a),
        0,
        rate: a.kind == 'credit' ? cardRatePerMonth : 0,
      ),
];

int _minimum(Debt d, DateTime now) {
  if (d.isInstallment) return d.installment;
  final due = d.due;
  if (due == null) return 0;
  final months = (due.year - now.year) * 12 + due.month - now.month;
  return (d.remaining / max(1, months)).ceil();
}

class Payoff {
  const Payoff(this.finish, this.months);

  /// Utang dan bulan ke berapa lunasnya, urut dari yang lunas lebih dulu.
  final List<(PayoffDebt, int)> finish;

  /// Bulan sampai semuanya lunas. Null bila dengan dana ini tidak akan lunas.
  final int? months;
}

/// Metode bola salju: semua cicilan wajib dibayar, sisa dana [extra] (dan
/// cicilan yang sudah selesai) dipakai melunasi utang terkecil lebih dulu.
Payoff snowball(List<PayoffDebt> debts, int extra) {
  final left = [for (final d in debts) d.remaining];
  final order = [for (var i = 0; i < debts.length; i++) i]
    ..sort((a, b) => debts[a].remaining.compareTo(debts[b].remaining));
  final budget = debts.fold<int>(extra, (a, d) => a + d.minimum);
  final done = <(PayoffDebt, int)>[];
  if (budget <= 0) return Payoff(done, debts.isEmpty ? 0 : null);
  for (var m = 1; m <= 1200; m++) {
    // Bunga bulan ini atas sisa yang belum dibayar. Cicilan tetap sudah
    // termasuk bunganya, jadi hanya utang berbunga yang bertambah.
    if (m > 1) {
      for (var i = 0; i < debts.length; i++) {
        if (left[i] > 0 && debts[i].rate > 0) {
          left[i] += (left[i] * debts[i].rate / 100).round();
        }
      }
    }
    var cash = budget;
    void pay(int i, int v) {
      final x = min(min(v, cash), left[i]);
      if (x <= 0) return;
      left[i] -= x;
      cash -= x;
      if (left[i] == 0) done.add((debts[i], m));
    }

    for (final i in order) {
      pay(i, debts[i].minimum);
    }
    for (final i in order) {
      pay(i, cash);
    }
    if (done.length == debts.length) return Payoff(done, m);
  }
  return Payoff(done, null);
}

/// Bulan sampai lunas bila hanya membayar cicilan wajib. Null bila ada utang
/// tanpa cicilan dan tanpa tenggat, atau yang cicilannya tidak menutup bunga.
int? plainMonths(List<PayoffDebt> debts) {
  var most = 0;
  for (final d in debts) {
    if (d.minimum <= 0) return null;
    var left = d.remaining, n = 0;
    while (left > 0) {
      if (++n > 1200) return null;
      if (n > 1) left += (left * d.rate / 100).round();
      left -= d.minimum;
    }
    most = max(most, n);
  }
  return most;
}
