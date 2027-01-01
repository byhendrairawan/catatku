/// Perjalanan: liburan atau mudik dengan anggaran dan tanggalnya sendiri.
/// Disimpan di pengaturan (ikut tersinkron), catatannya tetap catatan biasa.
library;

import 'dart:math';

import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart';
import 'visuals.dart' show FlowNode;

class Trip {
  Trip({
    required this.id,
    required this.name,
    required this.start,
    required this.end,
    this.budget = 0,
  });

  final String id;
  String name;
  DateTime start, end;
  int budget;

  /// Tanda di catatan, mis. "#bali" untuk "Bali". Bila ada catatan bertanda
  /// ini, hanya catatan itu yang dihitung.
  String get tag =>
      name.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '').padRight(1, 'x');

  DateRange get range => DateRange(dayOf(start), dayOf(end));
  int get days => end.difference(start).inDays + 1;

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'start': ymd(start),
    'end': ymd(end),
    'budget': budget,
  };

  static Trip? fromJson(Object? j) {
    if (j is! Map) return null;
    final s = DateTime.tryParse('${j['start']}');
    final e = DateTime.tryParse('${j['end']}');
    if (s == null || e == null || j['id'] == null) return null;
    return Trip(
      id: '${j['id']}',
      name: '${j['name'] ?? 'Perjalanan'}',
      start: s,
      end: e,
      budget: (j['budget'] as num?)?.toInt() ?? 0,
    );
  }
}

List<Trip> tripsOf(Settings s) =>
    [for (final j in (s.extra['trips'] as List? ?? const [])) ?Trip.fromJson(j)]
      ..sort((a, b) => b.start.compareTo(a.start));

void saveTrips(Settings s, List<Trip> l) => l.isEmpty
    ? s.extra.remove('trips')
    : s.extra['trips'] = [for (final t in l) t.toJson()];

class TripSpend {
  const TripSpend(
    this.trip,
    this.spent,
    this.count,
    this.categories,
    this.today,
  );
  final Trip trip;
  final int spent, count;
  final List<FlowNode> categories;
  final DateTime today;

  int get left => trip.budget - spent;

  /// Hari yang sudah dan belum lewat (hari ini termasuk yang belum).
  int get daysGone => today.isBefore(trip.range.start)
      ? 0
      : min(trip.days, today.difference(trip.range.start).inDays);
  int get daysLeft => trip.days - daysGone;
  int get perDayLeft => daysLeft <= 0 ? 0 : max(0, left) ~/ daysLeft;
  int get perDaySpent => daysGone <= 0 ? spent : spent ~/ daysGone;
}

/// Belanja selama perjalanan. Bila ada catatan bertanda #[Trip.tag], hanya
/// yang bertanda yang dihitung; selain itu semua belanja pribadi di tanggalnya.
TripSpend tripSpend(Repository r, Trip trip, DateTime now) {
  final range = trip.range;
  final all = [
    for (final t in r.allTxns)
      if (t.kind == TxKind.expense &&
          t.personal &&
          range.contains(t.occurredAt))
        t,
  ];
  final tagged = [
    for (final t in all)
      if (tagsOf(t.memo).contains(trip.tag)) t,
  ];
  final use = tagged.isEmpty ? all : tagged;
  final sums = <String, int>{};
  var spent = 0;
  for (final t in use) {
    spent += t.amount;
    for (final (id, v) in t.parts) {
      final root = r.parentMap[id] ?? id ?? '';
      sums[root] = (sums[root] ?? 0) + v;
    }
  }
  final cats = [
    for (final e in sums.entries)
      FlowNode(
        r.category(e.key)?.name ?? 'Tanpa kategori',
        e.value,
        r.category(e.key)?.color ?? 0xFF868E96,
        categoryId: e.key.isEmpty ? null : e.key,
      ),
  ]..sort((a, b) => b.amount.compareTo(a.amount));
  return TripSpend(trip, spent, use.length, cats, dayOf(now));
}
