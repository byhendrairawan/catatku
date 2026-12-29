/// Zakat harta, penghasilan, dan fitrah.
library;

import '../data/models.dart';
import 'calc.dart';
import 'vehicle.dart' show installmentsLeft;

class Zakat {
  Zakat(this.wealth, this.nisab, this.due);
  final int wealth;
  final int nisab;
  final int due; // 0 bila di bawah nisab
  bool get obligatory => nisab > 0 && wealth >= nisab;
}

/// Utang yang boleh mengurangi harta zakat pada [now]: yang jatuh tempo dalam
/// setahun, termasuk yang sudah lewat dan yang tidak bertanggal. Cicilan panjang
/// seperti KPR hanya bagian setahun ke depan, bukan seluruh sisanya.
int zakatDebts(Iterable<Debt> debts, DateTime now) {
  final year = addMonths(dayOf(now), 12);
  var sum = 0;
  for (final d in debts) {
    if (d.deleted || d.settled || d.kind != DebtKind.owe) continue;
    if (d.isInstallment) {
      for (final x in installmentsLeft(d)) {
        if (dayOf(x.date).isAfter(year)) break;
        sum += x.pay;
      }
    } else if (d.due == null || !dayOf(d.due!).isAfter(year)) {
      sum += d.remaining;
    }
  }
  return sum;
}

/// Zakat maal 2,5% dari harta bersih bila mencapai nisab 85 gram emas.
Zakat zakatMaal({
  required int assets,
  int debts = 0,
  required int goldPricePerGram,
}) {
  final wealth = assets - debts < 0 ? 0 : assets - debts;
  final nisab = goldPricePerGram * 85;
  final due = nisab > 0 && wealth >= nisab ? (wealth * 0.025).round() : 0;
  return Zakat(wealth, nisab, due);
}

/// Ketetapan BAZNAS untuk 2026: nisab zakat penghasilan per bulan dan zakat
/// fitrah per jiwa. Hanya isian awal, pengguna bisa menggantinya.
const nisabPenghasilan2026 = 7640144;

const zakatFitrah2026 = 50000;

/// Zakat penghasilan 2,5% bila penghasilan sebulan mencapai nisab.
int zakatIncome(int income, int nisab) =>
    nisab > 0 && income >= nisab ? (income * 0.025).round() : 0;
