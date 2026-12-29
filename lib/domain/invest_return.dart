/// Seberapa bagus hasil investasi: hasil per periode, hasil per tahun (XIRR),
/// pembanding bunga, dan rekap tahunan. Semuanya dari catatan jual/beli dan
/// harga yang sudah diisi, tanpa menebak harga.
library;

import 'dart:math';

import '../data/models.dart';
import 'calc.dart' show daysBetween;
import 'invest.dart';

/// Uang yang masuk ke investasi (positif) atau diambil darinya (negatif).
typedef MoneyFlow = ({DateTime on, int amount});

/// Arus uang semua aset, setelah [from] (tidak termasuk) sampai [until].
List<MoneyFlow> investFlows(
  Iterable<Investment> list, {
  DateTime? from,
  required DateTime until,
}) => [
  for (final i in list)
    for (final t in i.trades)
      if (t.hasMoney &&
          !dayOf(t.at).isAfter(dayOf(until)) &&
          (from == null || dayOf(t.at).isAfter(dayOf(from))))
        (on: dayOf(t.at), amount: t.kind == TradeKind.buy ? t.cash : -t.cash),
];

/// Tanggal catatan pertama; null bila belum ada.
DateTime? firstTrade(Iterable<Investment> list) {
  DateTime? d;
  for (final i in list) {
    for (final t in i.trades) {
      if (d == null || t.at.isBefore(d)) d = dayOf(t.at);
    }
  }
  return d;
}

/// Hasil di bawah umur ini tidak dijadikan "per tahun": untung seminggu yang
/// dikalikan setahun hanya menyesatkan.
const yearlyAfterDays = 90;

/// Hasil per tahun (XIRR): bunga tahunan yang membuat semua uang yang disetor
/// dan diambil menjadi tepat [value] pada [now]. 0,1 berarti 10% setahun. Null
/// bila umurnya terlalu pendek atau semua uangnya habis.
double? yearlyReturn(List<MoneyFlow> flows, int value, DateTime now) {
  if (flows.isEmpty) return null;
  final today = dayOf(now);
  final first = flows.map((f) => f.on).reduce((a, b) => a.isBefore(b) ? a : b);
  if (daysBetween(first, today) < yearlyAfterDays) return null;
  final parts = [
    for (final f in flows) (f.amount, daysBetween(f.on, today) / 365),
  ];
  // Selisih antara uang yang tumbuh dengan bunga r dan nilai sekarang.
  double off(double r) =>
      parts.fold(0.0, (s, p) => s + p.$1 * pow(1 + r, p.$2)) - value;
  final now0 = off(0);
  if (now0.abs() < .5) return 0;
  final up = now0 < 0;
  var a = 0.0, b = 0.0;
  var found = false;
  for (final r
      in up
          ? const [.05, .1, .2, .4, .8, 1.5, 3.0, 6.0, 10.0]
          : const [-.05, -.1, -.2, -.4, -.6, -.8, -.9, -.97, -.995]) {
    b = r;
    if (up ? off(b) >= 0 : off(b) <= 0) {
      found = true;
      break;
    }
    a = b;
  }
  if (!found) return null;
  for (var k = 0; k < 60; k++) {
    final mid = (a + b) / 2;
    if (off(mid) < 0 == up) {
      a = mid;
    } else {
      b = mid;
    }
  }
  return (a + b) / 2;
}

/// Hasil satu rentang waktu.
class PeriodGain {
  const PeriodGain(this.from, this.start, this.end, this.added, this.ratio);

  /// Hari sebelum rentangnya dimulai.
  final DateTime from;

  /// Nilai di awal dan akhir rentang.
  final int start, end;

  /// Uang yang ditambahkan dikurangi yang diambil selama rentang itu.
  final int added;

  /// Untung dibanding modal rata-rata yang bekerja (Modified Dietz); null bila
  /// tidak ada modal.
  final double? ratio;
  int get gain => end - start - added;
}

PeriodGain periodGain(Iterable<Investment> list, DateTime from, DateTime now) {
  final a = dayOf(from), b = dayOf(now);
  final start = portfolio(list, a).value, end = portfolio(list, b).value;
  final flows = investFlows(list, from: a, until: b);
  final span = max(1, daysBetween(a, b));
  var added = 0;
  var base = start.toDouble();
  for (final f in flows) {
    added += f.amount;
    // Uang yang baru masuk belum sempat bekerja sepanjang rentangnya. Uang di
    // hari itu dihitung bekerja sejak pagi.
    base += f.amount * min(1, (daysBetween(f.on, b) + 1) / span);
  }
  final gain = end - start - added;
  return PeriodGain(a, start, end, added, base < 1 ? null : gain / base);
}

enum Span {
  month('1 bln'),
  quarter('3 bln'),
  ytd('Thn ini'),
  year('1 thn'),
  all('Semua');

  const Span(this.label);
  final String label;
}

/// Hari sebelum rentang [s] dimulai. Tidak pernah lebih awal dari sehari
/// sebelum catatan pertama [first].
DateTime spanStart(Span s, DateTime now, DateTime first) {
  final edge = DateTime(first.year, first.month, first.day - 1);
  DateTime back(int n) {
    final last = DateTime(now.year, now.month - n + 1, 0).day;
    return DateTime(now.year, now.month - n, min(now.day, last));
  }

  final d = switch (s) {
    Span.month => back(1),
    Span.quarter => back(3),
    Span.ytd => DateTime(now.year - 1, 12, 31),
    Span.year => back(12),
    Span.all => edge,
  };
  return d.isBefore(edge) ? edge : d;
}

/// Nilai investasi di [points] hari yang tersebar rata dari [from] ke [now].
List<(DateTime, int)> valueSeries(
  Iterable<Investment> list,
  DateTime from,
  DateTime now, {
  int points = 13,
}) {
  final a = dayOf(from);
  final span = daysBetween(a, dayOf(now));
  final n = min(points, span + 1);
  if (n < 2) return const [];
  return [
    for (var k = 0; k < n; k++)
      if (DateTime(a.year, a.month, a.day + (span * k / (n - 1)).round())
          case final d)
        (d, portfolio(list, d).value),
  ];
}

/// Nilai sekarang bila semua uang yang sama ditaruh di tempat berbunga
/// [yearly] persen setahun, pada tanggal yang sama.
int benchmarkValue(List<MoneyFlow> flows, double yearly, DateTime now) => flows
    .fold(
      0.0,
      (s, f) =>
          s +
          f.amount * pow(1 + yearly / 100, daysBetween(f.on, dayOf(now)) / 365),
    )
    .round();

/// Rekap satu tahun kalender.
class InvestYear {
  InvestYear(this.year);
  final int year;

  /// Uang yang dipakai membeli dan yang diterima dari penjualan.
  int bought = 0, sold = 0;

  /// Nilai penjualan sebelum biaya (dasar pajak penjualan saham dan kripto).
  int soldGross = 0;

  /// Untung/rugi terjual serta dividen, bunga, dan kupon bersih.
  int realized = 0, income = 0;

  /// Biaya beli dan jual, serta potongan dari hasil.
  int fees = 0, withheld = 0;
}

/// Rekap per tahun, terbaru dulu. Tahun tanpa catatan uang dilewati.
List<InvestYear> investYears(Iterable<Investment> list, DateTime until) {
  final by = <int, InvestYear>{};
  InvestYear of(DateTime d) => by.putIfAbsent(d.year, () => InvestYear(d.year));
  for (final i in list) {
    for (final t in i.trades) {
      if (!t.hasMoney || dayOf(t.at).isAfter(dayOf(until))) continue;
      final y = of(t.at);
      switch (t.kind) {
        case TradeKind.buy:
          y.bought += t.cash;
          y.fees += t.fee;
        case TradeKind.sell:
          y.sold += t.cash;
          y.soldGross += t.amount;
          y.fees += t.fee;
        default:
          y.income += t.cash;
          y.withheld += t.fee;
      }
    }
    investStat(
      i,
      until,
      onSell: (x) => of(x.trade.at).realized += x.gain.round(),
    );
  }
  return by.values.toList()..sort((a, b) => b.year.compareTo(a.year));
}

/// Dividen, bunga, dan kupon bersih 12 bulan terakhir.
int incomeLastYear(Iterable<Investment> list, DateTime now) {
  final from = DateTime(now.year - 1, now.month, now.day);
  return [
    for (final i in list)
      for (final t in i.trades)
        if (t.kind == TradeKind.income &&
            dayOf(t.at).isAfter(from) &&
            !dayOf(t.at).isAfter(dayOf(now)))
          t.cash,
  ].fold(0, (a, b) => a + b);
}
