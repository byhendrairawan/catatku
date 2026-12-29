/// Hal-hal yang membuat catatan terasa berarti: harga dalam jam kerja,
/// celengan receh, "worth it", kenangan, dan cerita mingguan. Dihitung dari
/// catatan pribadi saja (buku usaha tidak ikut).
library;

import 'dart:math' show max, min;

import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart';
import 'month.dart' show businessOnly;

/// Catatan pribadi milik sendiri di semua buku non-usaha, terbaru dulu.
Iterable<Txn> _own(Repository r) {
  final biz = businessOnly(r);
  return r.allTxns.where(
    (t) =>
        !t.deleted &&
        t.personal &&
        !t.foreign &&
        t.extra['sample'] != true &&
        !biz.contains(t.bookId),
  );
}

// ---------------------------------------------------------------- jam kerja

/// Jam kerja per hari dan rata-rata hari kerja per bulan (5 hari seminggu).
const workDay = 8, workDays = 22;

/// Pemasukan sebulan untuk patokan jam kerja: nilai tengah dari tiga bulan
/// penuh terakhir yang ada pemasukannya, atau yang diisi sendiri. 0 = belum
/// ada patokan.
int workIncome(Repository r, DateTime now) {
  final own = (r.settings.extra['work_income'] as num?)?.toInt() ?? 0;
  if (own > 0) return own;
  return r.memo('work:${now.year}-${now.month}', () {
    final by = <int, int>{};
    final from = DateTime(now.year, now.month - 6);
    final to = DateTime(now.year, now.month);
    for (final t in _own(r)) {
      final d = t.occurredAt;
      if (d.isBefore(from)) break;
      if (t.kind != TxKind.income || !d.isBefore(to)) continue;
      final k = d.year * 12 + d.month;
      by[k] = (by[k] ?? 0) + t.amount;
    }
    final keys = by.keys.toList()..sort((a, b) => b.compareTo(a));
    final v = [for (final k in keys.take(3)) by[k]!]..sort();
    if (v.isEmpty) return 0;
    return v.length.isOdd
        ? v[v.length ~/ 2]
        : (v[v.length ~/ 2 - 1] + v[v.length ~/ 2]) ~/ 2;
  });
}

/// "3 jam kerja", "2 hari kerja", atau "1,5 bulan kerja". Null bila belum ada
/// patokan atau nilainya di bawah setengah jam.
String? workText(int price, int monthly) {
  if (price <= 0 || monthly <= 0) return null;
  final hours = price / (monthly / (workDays * workDay));
  String n(double v) {
    final s = v < 10 ? (v * 2).round() / 2 : v.roundToDouble();
    return s == s.roundToDouble()
        ? '${s.round()}'
        : s.toStringAsFixed(1).replaceAll('.', ',');
  }

  if (hours < .5) return null;
  if (hours < workDay) return '${n(hours)} jam kerja';
  final days = hours / workDay;
  if (days < workDays) return '${n(days)} hari kerja';
  final months = days / workDays;
  return months > 999 ? null : '${n(months)} bulan kerja';
}

/// [price] dalam jam kerja, bila fiturnya menyala.
String? workPrice(Repository r, int price, DateTime now) =>
    r.settings.extra['work_price'] == false
    ? null
    : workText(price, workIncome(r, now));

// ---------------------------------------------------------------- receh

/// Celengan receh sebuah target. Disimpan di [Goal.extra] supaya jumlah yang
/// sudah dipindahkan sama di semua perangkat.
class CoinJar {
  CoinJar({required this.to, required DateTime since, this.taken = 0})
    : since = dayOf(since);

  /// Dibulatkan ke kelipatan ini.
  final int to;

  /// Belanja mulai tanggal ini ikut dibulatkan.
  final DateTime since;

  /// Receh yang sudah dipindahkan ke target.
  int taken;

  static const steps = [1000, 2000, 5000, 10000];

  static CoinJar? of(Goal g) {
    final j = g.extra['receh'];
    if (j is! Map) return null;
    final to = (j['to'] as num?)?.toInt() ?? 0;
    final since = DateTime.tryParse('${j['since']}');
    if (to <= 0 || since == null) return null;
    return CoinJar(
      to: to,
      since: since,
      taken: (j['taken'] as num?)?.toInt() ?? 0,
    );
  }

  void saveTo(Goal g) =>
      g.extra['receh'] = {'to': to, 'since': ymd(since), 'taken': taken};

  /// Selisih ke kelipatan berikutnya: 18.500 dibulatkan ke 20.000 = 1.500.
  int coinOf(int amount) => (to - amount % to) % to;

  /// Receh yang terkumpul dan belum dipindahkan.
  int waiting(Repository r) {
    var sum = 0;
    for (final t in _own(r)) {
      if (dayOf(t.occurredAt).isBefore(since)) break;
      if (t.kind == TxKind.expense && t.recurringId == null) {
        sum += coinOf(t.amount);
      }
    }
    // Catatan yang dihapus setelah recehnya dipindahkan tidak membuat minus.
    return max(0, sum - taken);
  }
}

// ---------------------------------------------------------------- worth it

enum Worth {
  yes('puas', 'Puas'),
  no('sesal', 'Menyesal'),
  skip('lewat', 'Lewati');

  const Worth(this.id, this.label);
  final String id, label;

  static Worth? of(Txn t) {
    for (final w in values) {
      if (w.id == t.extra['worth']) return w;
    }
    return null;
  }
}

/// Kategori yang bukan pilihan: menanyakan puas atau tidaknya hanya mengganggu.
const _needs = {
  'Tagihan',
  'Listrik',
  'Internet & Pulsa',
  'Rumah',
  'Kesehatan',
  'Biaya bank & admin',
  'Pendidikan',
  'Pekerjaan',
  'Orang tua & keluarga',
  'Hajatan',
  'Zakat & sedekah',
  'Ibadah',
  'Cicilan',
  'Asuransi',
  'Pajak',
  'Investasi',
  'Dokumen & surat',
};

/// Belanja yang cukup besar untuk ditanyakan: minimal seharga sehari kerja,
/// dan tidak kurang dari Rp100.000.
int bigSpend(Repository r, DateTime now) {
  final m = workIncome(r, now);
  return m <= 0 ? 200000 : max(100000, m ~/ workDays);
}

/// Belanja besar 3 sampai 14 hari lalu yang belum dijawab, atau null.
Txn? askWorth(Repository r, DateTime now) {
  if (r.settings.extra['worth_off'] == true) return null;
  final today = dayOf(now);
  final from = DateTime(today.year, today.month, today.day - 14);
  final to = DateTime(today.year, today.month, today.day - 3);
  final least = bigSpend(r, now);
  Txn? best;
  for (final t in _own(r)) {
    final d = dayOf(t.occurredAt);
    if (d.isBefore(from)) break;
    if (d.isAfter(to) ||
        t.kind != TxKind.expense ||
        t.amount < least ||
        t.recurringId != null ||
        t.extra['debt_id'] != null ||
        t.eventId != null ||
        Worth.of(t) != null) {
      continue;
    }
    final root = r.category(r.rootId(t.categoryId));
    if (root != null && _needs.contains(root.name)) continue;
    if (best == null || t.amount > best.amount) best = t;
  }
  return best;
}

/// Jumlah belanja yang dijawab puas dan yang disesali di [range].
({int yes, int no}) worthSum(Repository r, DateRange range) {
  var yes = 0, no = 0;
  final biz = businessOnly(r);
  for (final t in r.allBetween(range.start, range.end)) {
    if (t.kind != TxKind.expense || biz.contains(t.bookId)) continue;
    switch (Worth.of(t)) {
      case Worth.yes:
        yes += t.amount;
      case Worth.no:
        no += t.amount;
      case _:
    }
  }
  return (yes: yes, no: no);
}

// ---------------------------------------------------------------- kenangan

class Memory {
  const Memory(this.txn, this.when);
  final Txn txn;

  /// "Setahun lalu", "2 tahun lalu", "6 bulan lalu".
  final String when;
}

/// Catatan di tanggal yang sama beberapa waktu lalu. Yang ada fotonya
/// didahulukan, lalu yang jumlahnya terbesar. Hanya yang punya cerita (foto
/// atau catatan) yang ditampilkan.
Memory? memoryOf(Repository r, DateTime now) {
  final biz = businessOnly(r);
  Txn? pick(DateTime day) {
    Txn? best;
    for (final t in r.allBetween(day, day)) {
      if (t.deleted ||
          !t.personal ||
          t.foreign ||
          biz.contains(t.bookId) ||
          t.kind != TxKind.expense ||
          t.recurringId != null ||
          t.extra['sample'] == true ||
          // Yang disesali tidak perlu diingatkan lagi.
          Worth.of(t) == Worth.no ||
          (t.memo.trim().isEmpty && t.attachment == null)) {
        continue;
      }
      if (best == null ||
          (t.attachment != null && best.attachment == null) ||
          ((t.attachment != null) == (best.attachment != null) &&
              t.amount > best.amount)) {
        best = t;
      }
    }
    return best;
  }

  for (final (months, ago) in [
    for (var y = 1; y <= 10; y++) (y * 12, y == 1 ? 'Setahun' : '$y tahun'),
    (6, '6 bulan'),
    (3, '3 bulan'),
  ]) {
    final day = DateTime(now.year, now.month - months, now.day);
    // 31 atau 29 Februari yang tidak ada di bulan itu dilewati.
    if (day.day != now.day) continue;
    final t = pick(day);
    if (t != null) return Memory(t, '$ago lalu');
  }
  return null;
}

// ---------------------------------------------------------------- mingguan

class WeekStory {
  const WeekStory({
    required this.range,
    required this.running,
    required this.count,
    required this.spent,
    required this.before,
    required this.income,
    required this.days,
    required this.free,
    required this.top,
    required this.named,
    required this.topAmount,
    required this.biggest,
    required this.daily,
  });
  final DateRange range;
  final bool running;
  final int count, spent, income;

  /// Belanja minggu sebelumnya sampai hari yang sama; null bila minggu itu
  /// belum ada catatannya.
  final int? before;

  /// Hari yang ada catatannya, dan hari tanpa belanja yang sudah lewat.
  final int days, free;
  final String? top;

  /// [top] benar-benar kategori, bukan "Tanpa kategori".
  final bool named;
  final int topAmount;
  final Txn? biggest;

  /// Belanja per hari, tujuh angka.
  final List<int> daily;

  bool get ready => count >= 3;
}

/// Cerita minggu ke-[offset] (0 = minggu ini).
WeekStory weekStory(Repository r, int offset, DateTime now) {
  final s = r.settings;
  DateRange range(int o) =>
      periodRange(PeriodType.week, o, now, weekStart: s.weekStart);
  final w = range(offset);
  final today = dayOf(now);
  final running = w.contains(today);
  final biz = businessOnly(r);
  List<Txn> of(DateTime a, DateTime b) => [
    for (final t in r.allBetween(a, b))
      if (!t.deleted &&
          t.personal &&
          !t.foreign &&
          t.extra['sample'] != true &&
          !biz.contains(t.bookId))
        t,
  ];
  int index(DateTime d) => DateTime.utc(
    d.year,
    d.month,
    d.day,
  ).difference(DateTime.utc(w.start.year, w.start.month, w.start.day)).inDays;

  final list = of(w.start, w.end);
  final daily = List.filled(7, 0);
  final noted = <DateTime>{};
  Txn? biggest;
  for (final t in list) {
    noted.add(dayOf(t.occurredAt));
    if (t.kind != TxKind.expense) continue;
    daily[index(t.occurredAt).clamp(0, 6)] += t.amount;
    if (biggest == null || t.amount > biggest.amount) biggest = t;
  }
  for (final d in r.freeDays) {
    if (w.contains(d) && !d.isAfter(today)) noted.add(d);
  }
  final past = running ? index(today) + 1 : 7;
  // Hari sebelum catatan pertama bukan hari tanpa belanja.
  final first = _own(r).lastOrNull?.occurredAt;
  final skip = first == null ? 0 : index(first);
  final p = range(offset - 1);
  final prev = of(
    p.start,
    DateTime(p.start.year, p.start.month, p.start.day + past - 1),
  );
  final cats = <String?, int>{};
  byCategory(list, TxKind.expense).forEach((id, v) {
    final root = r.rootId(id) ?? id;
    cats[root] = (cats[root] ?? 0) + v;
  });
  MapEntry<String?, int>? top;
  for (final e in cats.entries) {
    if (top == null || e.value > top.value) top = e;
  }
  return WeekStory(
    range: w,
    running: running,
    count: list.length,
    spent: sumKind(list, TxKind.expense),
    before: prev.isEmpty ? null : sumKind(prev, TxKind.expense),
    income: sumKind(list, TxKind.income),
    days: noted.length,
    // Hari ini belum tentu bebas belanja sampai malam.
    free: [
      for (var i = max(0, skip); i < min(past - (running ? 1 : 0), 7); i++)
        if (daily[i] == 0) i,
    ].length,
    top: top == null ? null : r.category(top.key)?.name ?? 'Tanpa kategori',
    named: r.category(top?.key) != null,
    topAmount: top?.value ?? 0,
    biggest: biggest,
    daily: daily,
  );
}

/// Minggu yang ceritanya ditawarkan di Beranda: minggu ini di hari
/// terakhirnya, minggu lalu di hari pertama. Null di hari lain.
int? storySeason(DateTime now, {int weekStart = DateTime.monday}) {
  final i = (now.weekday - weekStart) % 7;
  return i == 6
      ? 0
      : i == 0
      ? -1
      : null;
}
