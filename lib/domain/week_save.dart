/// Nabung 52 minggu: tiap minggu menyisihkan jumlah yang naik sedikit demi
/// sedikit (atau turun, atau tetap), dicentang di papan 52 kotak. Disimpan di
/// `extra` milik [Goal], jadi versi lama tetap melihat target biasa.
library;

import '../data/models.dart';

enum WeekShape {
  up('Naik', 'Mulai kecil, naik tiap minggu'),
  down('Turun', 'Mulai besar, makin ringan ke akhir'),
  flat('Tetap', 'Jumlahnya sama tiap minggu');

  const WeekShape(this.label, this.hint);
  final String label, hint;
}

const weekCount = 52;

class WeekPlan {
  WeekPlan({
    required this.step,
    required this.start,
    this.shape = WeekShape.up,
    Set<int>? done,
  }) : done = done ?? {};

  /// Kenaikan per minggu; untuk [WeekShape.flat] jumlah tiap minggu.
  final int step;

  /// Hari pertama minggu ke-1.
  final DateTime start;
  final WeekShape shape;

  /// Kotak yang sudah diisi, mulai dari 0.
  final Set<int> done;

  static WeekPlan? of(Goal g) {
    final j = g.extra['weeks'];
    if (j is! Map) return null;
    final step = (j['step'] as num?)?.toInt() ?? 0;
    final start = DateTime.tryParse('${j['start']}');
    if (step <= 0 || start == null) return null;
    return WeekPlan(
      step: step,
      start: DateTime(start.year, start.month, start.day),
      shape: WeekShape.values.asNameMap()[j['shape']] ?? WeekShape.up,
      done: {
        for (final x in (j['done'] as List?) ?? const [])
          if (x is num && x >= 0 && x < weekCount) x.toInt(),
      },
    );
  }

  void saveTo(Goal g) => g.extra['weeks'] = {
    'step': step,
    'start': ymd(start),
    'shape': shape.name,
    'done': done.toList()..sort(),
  };

  int amountOf(int week) => switch (shape) {
    WeekShape.up => step * (week + 1),
    WeekShape.down => step * (weekCount - week),
    WeekShape.flat => step,
  };

  int get total =>
      [for (var i = 0; i < weekCount; i++) amountOf(i)]
          .fold(0, (a, b) => a + b);

  DateTime dayOf(int week) =>
      DateTime(start.year, start.month, start.day + week * 7);

  /// Hari terakhir minggu ke-52.
  DateTime get end =>
      DateTime(start.year, start.month, start.day + weekCount * 7 - 1);

  /// Minggu yang sedang berjalan pada [now]; -1 bila belum mulai, 52 bila
  /// sudah selesai.
  int weekAt(DateTime now) {
    final d = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
    return d < 0 ? -1 : (d ~/ 7).clamp(0, weekCount);
  }

  /// Kotak yang belum diisi padahal minggunya sudah lewat.
  int lateAt(DateTime now) {
    final w = weekAt(now);
    return [
      for (var i = 0; i < w; i++)
        if (!done.contains(i)) i,
    ].length;
  }

  /// Minggu terdekat mulai [today] yang hari mulainya belum lewat dan belum
  /// diisi, untuk pengingat.
  int? nextFrom(DateTime today) {
    for (var i = 0; i < weekCount; i++) {
      if (!done.contains(i) && !dayOf(i).isBefore(today)) return i;
    }
    return null;
  }
}

/// Mengisi atau mengosongkan kotak [week] beserta setorannya. Mengembalikan
/// false bila uangnya sudah telanjur ditarik sehingga tidak bisa dikosongkan.
bool toggleWeek(Goal g, int week, DateTime now, {String? accountId}) {
  final w = WeekPlan.of(g);
  if (w == null) return false;
  final amount = w.amountOf(week);
  if (w.done.contains(week)) {
    if (g.saved < amount) return false;
    w.done.remove(week);
    // Setoran yang sama persis dihapus supaya riwayatnya bersih; bila sudah
    // tidak ada, dicatat sebagai penarikan.
    // Dari dompet yang sama lebih dulu, supaya riwayat dompet lain utuh.
    var i = g.deposits.lastIndexWhere(
      (d) => d.amount == amount && d.accountId == accountId,
    );
    if (i < 0) i = g.deposits.lastIndexWhere((d) => d.amount == amount);
    i >= 0
        ? g.deposits.removeAt(i)
        : g.deposits.add(GoalDeposit(now, -amount, accountId: accountId));
    g.saved -= amount;
  } else {
    w.done.add(week);
    g.deposits.add(GoalDeposit(now, amount, accountId: accountId));
    g.saved += amount;
  }
  w.saveTo(g);
  return true;
}
