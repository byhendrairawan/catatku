/// Jadwal investasi: bunga deposito, kupon obligasi, jatuh tempo, dan nabung
/// rutin. Bunganya perkiraan dari persen yang diisi, belum dicatat sebagai
/// pemasukan sampai benar-benar diterima.
library;

import '../data/models.dart';
import 'calc.dart' show addMonths, daysBetween;
import 'forecast.dart' show ForecastEvent, isLiquid;
import 'invest.dart';

/// Potongan pajak bunga yang umum, dalam persen. Deposito 20% final
/// (PP 123/2015), obligasi 10% final (PP 91/2021), bunga P2P 15%
/// (PMK 69/2022). Bisa diganti di tiap aset.
double defaultTax(String kind) => switch (kind) {
  'deposit' => 20,
  'bond' => 10,
  'p2p' => 15,
  _ => 0,
};

double taxOf(Investment i) => (i.taxPct ?? defaultTax(i.kind)).clamp(0, 100);

/// Jatuh tempo berikutnya. Yang diperpanjang otomatis maju sendiri setelah
/// tanggalnya lewat.
DateTime? dueOf(Investment i, DateTime now) {
  final due = i.due;
  if (due == null || i.rollMonths <= 0) return due;
  var d = due;
  for (var k = 1; d.isBefore(dayOf(now)) && k < 1200; k++) {
    d = addMonths(due, k * i.rollMonths);
  }
  return d;
}

/// Pokok yang masih ditanam pada [at], tanpa biaya beli.
double principalAt(Investment i, DateTime at) {
  var qty = 0.0, own = 0.0;
  for (final t in sortedTrades(i)) {
    if (dayOf(t.at).isAfter(dayOf(at))) break;
    if (t.kind == TradeKind.buy) {
      qty += t.qty;
      own += t.amount;
    } else if (t.kind == TradeKind.sell && qty > 0) {
      final left = (1 - t.qty / qty).clamp(0.0, 1.0);
      own *= left;
      qty *= left;
      if (qty < 1e-9) qty = own = 0;
    }
  }
  return own;
}

/// Satu pembayaran bunga yang diperkirakan.
class Coupon {
  const Coupon(this.on, this.since, this.gross, this.tax);
  final DateTime on;

  /// Awal masa bunganya.
  final DateTime since;
  final int gross, tax;
  int get net => gross - tax;
}

/// Bunga untuk masa [a] sampai [b]. Deposito dihitung harian (365 hari),
/// kupon obligasi sama besar tiap masa, kecuali masa pertama yang belum utuh.
Coupon _coupon(
  Investment i,
  double principal,
  DateTime a,
  DateTime b, {
  DateTime? full,
}) {
  final days = daysBetween(a, b);
  final yearly = principal * i.rate / 100;
  final every = i.payEvery;
  final gross = i.kind == 'deposit' || every == 0 || full == null
      ? yearly * days / 365
      : yearly * every / 12 * days / daysBetween(full, b);
  final g = gross.round();
  return Coupon(b, a, g, (g * taxOf(i) / 100).round());
}

/// Bunga yang diperkirakan masuk mulai [from] sampai [until], selama asetnya
/// masih dimiliki pada [from].
List<Coupon> coupons(Investment i, DateTime from, DateTime until) {
  final a = dayOf(from), b = dayOf(until);
  if (i.rate <= 0 || !investKindOf(i.kind).hasDue) return const [];
  final own = principalAt(i, a);
  final buys = i.trades.where((t) => t.kind == TradeKind.buy);
  if (own < 1 || buys.isEmpty) return const [];
  final first = dayOf(
    buys.map((t) => t.at).reduce((x, y) => x.isBefore(y) ? x : y),
  );
  final due = i.due, roll = i.rollMonths, every = i.payEvery;
  final out = <Coupon>[];
  // Tanggal bayar mundur dan maju dari jatuh tempo, atau dari hari membeli.
  final step = every > 0 ? every : roll;
  if (step == 0) {
    if (due != null && !due.isBefore(a) && !due.isAfter(b)) {
      if (due.isAfter(first)) out.add(_coupon(i, own, first, dayOf(due)));
    }
    return out;
  }
  final anchor = dayOf(due ?? first);
  final end = due != null && roll == 0 && due.isBefore(b) ? dayOf(due) : b;
  // Mulai dari tanggal bayar terakhir sebelum [from].
  var k = ((a.year - anchor.year) * 12 + a.month - anchor.month) ~/ step - 2;
  for (var guard = 0; guard < 1200; guard++, k++) {
    final on = addMonths(anchor, k * step);
    if (on.isAfter(end)) break;
    if (on.isBefore(a) || !on.isAfter(first)) continue;
    final before = addMonths(anchor, (k - 1) * step);
    out.add(
      _coupon(
        i,
        own,
        before.isBefore(first) ? first : before,
        on,
        full: before,
      ),
    );
  }
  return out;
}

/// Bunga bersih yang sudah terkumpul sampai [now] tetapi belum dibayar.
int accruedInterest(Investment i, DateTime now) {
  final today = dayOf(now);
  final next = coupons(
    i,
    DateTime(today.year, today.month, today.day + 1),
    DateTime(today.year + 40, today.month, today.day),
  ).firstOrNull;
  if (next == null) return 0;
  final all = daysBetween(next.since, next.on);
  final past = daysBetween(next.since, today);
  return all <= 0 || past <= 0 ? 0 : (next.net * past / all).round();
}

/// Sudah membeli [i] di bulan [now].
bool boughtThisMonth(Investment i, DateTime now) => i.trades.any(
  (t) =>
      t.kind == TradeKind.buy &&
      t.at.year == now.year &&
      t.at.month == now.month,
);

DateTime _planIn(Investment i, int year, int month) =>
    addMonths(DateTime(2000, 1, i.planDay), (year - 2000) * 12 + month - 1);

/// Jadwal nabung rutin berikutnya. [late] = jadwal bulan ini sudah lewat dan
/// belum dibeli. Null bila tidak ada rencana.
({DateTime on, bool late})? nextPlan(Investment i, DateTime now) {
  if (i.planAmount <= 0) return null;
  final today = dayOf(now);
  final on = _planIn(i, now.year, now.month);
  final since = i.planSince;
  final skip = since != null && on.isBefore(dayOf(since));
  if (boughtThisMonth(i, now) || skip) {
    return (on: _planIn(i, now.year, now.month + 1), late: false);
  }
  return (on: on, late: on.isBefore(today));
}

enum InvestEventKind { coupon, due, plan }

class InvestEvent {
  const InvestEvent(this.kind, this.on, this.asset, this.amount);
  final InvestEventKind kind;
  final DateTime on;
  final Investment asset;

  /// Perkiraan bunga bersih, nilai yang cair, atau nominal nabung rutin.
  final int amount;
}

/// Hasil sudah dicatat di sekitar tanggal bayar [on].
bool couponRecorded(Investment i, DateTime on) => i.trades.any(
  (t) => t.kind == TradeKind.income && daysBetween(dayOf(t.at), on).abs() <= 7,
);

/// Bunga yang waktunya dicatat: jatuh dalam seminggu terakhir atau seminggu ke
/// depan dan belum dicatat.
Coupon? couponToRecord(Investment i, DateTime now) {
  final d = dayOf(now);
  for (final c in coupons(
    i,
    DateTime(d.year, d.month, d.day - 7),
    DateTime(d.year, d.month, d.day + 7),
  )) {
    if (!couponRecorded(i, c.on)) return c;
  }
  return null;
}

/// Semua jadwal investasi dari hari ini sampai [until], urut tanggal. Nabung
/// rutin yang terlewat ditaruh di hari ini.
List<InvestEvent> investEvents(
  Iterable<Investment> list,
  DateTime now,
  DateTime until,
) {
  final today = dayOf(now), last = dayOf(until);
  final out = <InvestEvent>[];
  for (final i in list) {
    final plan = nextPlan(i, now);
    if (plan != null) {
      var on = plan.late ? today : plan.on;
      var month = DateTime(plan.on.year, plan.on.month);
      while (!on.isAfter(last)) {
        out.add(InvestEvent(InvestEventKind.plan, on, i, i.planAmount));
        month = DateTime(month.year, month.month + 1);
        on = _planIn(i, month.year, month.month);
      }
    }
    final s = investStat(i, now);
    if (!s.held) continue;
    for (final c in coupons(i, today, last)) {
      // Bunga boleh dicatat beberapa hari lebih awal; yang sudah dicatat tidak
      // dihitung lagi.
      if (couponRecorded(i, c.on)) continue;
      out.add(InvestEvent(InvestEventKind.coupon, c.on, i, c.net));
    }
    final due = dueOf(i, now);
    if (due != null && !due.isBefore(today) && !due.isAfter(last)) {
      out.add(InvestEvent(InvestEventKind.due, dayOf(due), i, s.value));
    }
  }
  return out..sort((a, b) => a.on.compareTo(b.on));
}

/// Jadwal yang mengubah saldo dompet harian, untuk perkiraan saldo. Jatuh
/// tempo tidak ikut: uangnya sering diperpanjang.
List<ForecastEvent> investForecast(
  Iterable<Investment> list,
  DateTime now,
  DateTime until,
  Account? Function(Investment i, TradeKind kind) walletOf,
) {
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  return [
    for (final e in investEvents(list, now, until))
      if (e.kind != InvestEventKind.due)
        if (walletOf(
              e.asset,
              e.kind == InvestEventKind.plan ? TradeKind.buy : TradeKind.income,
            )
            case final w? when isLiquid(w))
          ForecastEvent(
            e.on.isAfter(dayOf(now)) ? e.on : tomorrow,
            e.kind == InvestEventKind.plan
                ? 'Nabung ${e.asset.name}'
                : 'Bunga ${e.asset.name}',
            e.kind == InvestEventKind.plan ? -e.amount : e.amount,
          ),
  ];
}
