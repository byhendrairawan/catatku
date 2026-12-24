/// Hitungan untuk daftar keinginan.
library;

import '../data/models.dart';

/// Sisa hari menahan diri (0 = sudah boleh diputuskan).
int wishDaysLeft(Wish w, DateTime now) {
  final a = DateTime.utc(now.year, now.month, now.day);
  final b = DateTime.utc(w.readyAt.year, w.readyAt.month, w.readyAt.day);
  final d = b.difference(a).inDays;
  return d < 0 ? 0 : d;
}

/// Harga setara berapa hari jatah aman belanja. Null bila jatahnya nol.
int? wishInDays(int price, int safePerDay) =>
    safePerDay <= 0 ? null : (price / safePerDay).ceil();

/// Uang yang tidak jadi keluar karena keinginannya dilewatkan.
int wishSaved(Iterable<Wish> list) => list
    .where((w) => w.status == WishStatus.skipped)
    .fold(0, (a, w) => a + w.price);
