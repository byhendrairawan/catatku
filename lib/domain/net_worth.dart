/// Kekayaan bersih dari waktu ke waktu dan hari tanpa belanja.
library;

import '../data/models.dart';
import 'asset.dart' show belongings;
import 'calc.dart';
import 'invest.dart';

/// Kekayaan bersih di akhir setiap bulan, [months] bulan terakhir (termasuk bulan ini).
List<(DateTime, int)> netWorthHistory(
  List<Account> accounts,
  List<Txn> txns,
  DateTime now, {
  int months = 12,
  List<Investment> investments = const [],
  List<Debt> debts = const [],
  List<OwnedAsset> assets = const [],
}) {
  // Satu kali lewat semua transaksi: tiap transaksi masuk ke bulan pertama
  // yang akhirnya tidak mendahului transaksi itu, lalu dijumlah kumulatif.
  final starts = <DateTime>[], ends = <DateTime>[];
  // Catatan nanti malam sudah termasuk hari ini, sama seperti saldo di Dompet.
  final tonight = DateTime(now.year, now.month, now.day + 1);
  for (var i = months - 1; i >= 0; i--) {
    starts.add(DateTime(now.year, now.month - i, 1));
    ends.add(
      i == 0
          ? now
          : DateTime(
              now.year,
              now.month - i + 1,
              1,
            ).subtract(const Duration(milliseconds: 1)),
    );
  }
  final ids = {for (final a in accounts) a.id};
  final delta = List.filled(months, 0);
  for (final t in txns) {
    if (t.deleted) continue;
    var d = 0;
    if (ids.contains(t.accountId)) {
      d += t.kind == TxKind.income ? t.amount : -t.amount;
    }
    if (t.kind == TxKind.transfer && ids.contains(t.toAccountId)) {
      d += t.amount;
    }
    if (d == 0) continue;
    // Bulan pertama dengan akhir >= waktu transaksi (pencarian biner).
    var lo = 0, hi = months;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (mid == months - 1
          ? !t.occurredAt.isBefore(tonight)
          : t.occurredAt.isAfter(ends[mid])) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo < months) delta[lo] += d;
  }
  var total = accounts.fold(0, (s, a) => s + a.initialBalance);
  final held = portfolioHistory(investments, now, months: months);
  return [
    for (var i = 0; i < months; i++)
      (
        starts[i],
        (total += delta[i]) +
            held[i].$2 +
            belongings(assets, ends[i]) +
            debts.fold(0, (a, d) {
              final left = debtLeftAt(d, ends[i], now: now);
              return d.kind == DebtKind.lend ? a + left : a - left;
            }),
      ),
  ];
}

class NoSpend {
  NoSpend(this.streak, this.daysThisMonth, this.days, {this.empty = false});

  /// Belum ada catatan sama sekali, jadi belum ada yang bisa disimpulkan.
  final bool empty;
  final int streak; // hari berturut-turut sampai kemarin/hari ini
  final int daysThisMonth;
  final Set<int> days; // tanggal tanpa belanja bulan ini (sampai hari ini)
}

NoSpend noSpend(Iterable<Txn> txns, DateTime now) {
  final spent = <DateTime>{};
  DateTime? first;
  for (final t in txns) {
    if (t.deleted) continue;
    if (first == null || t.occurredAt.isBefore(first)) first = t.occurredAt;
    if (t.kind == TxKind.expense && t.personal) spent.add(dayOf(t.occurredAt));
  }
  final today = DateTime(now.year, now.month, now.day);
  var streak = 0;
  // Hari ini dihitung bila belum ada belanja; kalau ada, streak = 0.
  // DateTime(y, m, d - 1), bukan subtract(24 jam): tetap tengah malam saat DST.
  for (var d = today; ; d = DateTime(d.year, d.month, d.day - 1)) {
    if (first == null ||
        d.isBefore(DateTime(first.year, first.month, first.day))) {
      break;
    }
    if (spent.contains(d)) break;
    streak++;
    if (streak > 3650) break;
  }
  final days = <int>{};
  for (var day = 1; day <= now.day; day++) {
    final d = DateTime(now.year, now.month, day);
    // Hari sebelum catatan pertama tidak diketahui, jadi tidak dihitung.
    if (first == null ||
        d.isBefore(DateTime(first.year, first.month, first.day))) {
      continue;
    }
    if (!spent.contains(d)) days.add(day);
  }
  return NoSpend(streak, days.length, days, empty: first == null);
}
