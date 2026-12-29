/// Gamifikasi: rangkaian hari mencatat (streak), lencana, dan tantangan hemat.
/// Semuanya dihitung dari data yang ada, jadi tetap benar setelah sinkron,
/// impor, atau transaksi yang diubah belakangan.
library;

import 'calc.dart' show daysBetween;
import '../data/models.dart';

DateTime _day(DateTime d) => dayOf(d);

/// Transaksi yang dicatat sendiri (bukan data contoh atau tagihan otomatis).
bool _manual(Txn t) =>
    !t.deleted && t.extra['sample'] != true && t.recurringId == null;

class Streak {
  const Streak(this.current, this.best, this.today, {this.rest = 0});

  /// Hari mencatat berurutan sampai hari ini (atau kemarin bila hari ini belum
  /// mencatat: rangkaian belum putus sampai hari berganti). Hari libur tidak
  /// ikut dihitung, tetapi juga tidak memutus.
  final int current;
  final int best;

  /// Sudah mencatat atau menandai tidak belanja hari ini.
  final bool today;

  /// Jatah libur yang tersisa.
  final int rest;
}

/// Tiap sekian hari mencatat mendapat satu jatah libur, paling banyak
/// [maxRest] yang tersimpan.
const restEvery = 7, maxRest = 2;

/// [free]: hari yang ditandai tidak belanja, dihitung seperti hari mencatat.
/// Hari yang terlewat memakai jatah libur; bila jatahnya kurang, rangkaian
/// mulai lagi dari awal.
Streak recordStreak(
  Iterable<Txn> txns,
  DateTime now, {
  Iterable<DateTime> free = const [],
}) {
  final days = <DateTime>{for (final d in free) _day(d)};
  // Catatan sehari biasanya berurutan: tanggal yang sama cukup sekali dihitung,
  // supaya tetap ringan untuk catatan bertahun-tahun.
  DateTime? last;
  for (final t in txns) {
    final at = t.occurredAt;
    if (last != null &&
        at.day == last.day &&
        at.month == last.month &&
        at.year == last.year) {
      continue;
    }
    if (_manual(t)) days.add(last = _day(at));
  }
  final today = _day(now);
  final sorted = days.where((x) => !x.isAfter(today)).toList()..sort();
  var best = 0, run = 0, rest = 0;
  DateTime? prev;
  // Hari kosong di antara dua tanggal. UTC supaya tidak meleset saat DST.
  int gap(DateTime a, DateTime b) =>
      DateTime.utc(
        b.year,
        b.month,
        b.day,
      ).difference(DateTime.utc(a.year, a.month, a.day)).inDays -
      1;
  for (final x in sorted) {
    final missed = prev == null ? 0 : gap(prev, x);
    if (missed > rest) {
      run = rest = 0;
    } else {
      rest -= missed;
    }
    run++;
    if (run % restEvery == 0 && rest < maxRest) rest++;
    if (run > best) best = run;
    prev = x;
  }
  final done = days.contains(today);
  // Hari ini belum lewat, jadi belum memakai jatah.
  final missed = prev == null || done ? 0 : gap(prev, today);
  if (missed > rest) run = rest = 0;
  return Streak(run, best, done, rest: missed > rest ? 0 : rest - missed);
}

/// Hari terakhir rangkaian [s] masih menyala bila tidak ada catatan lagi:
/// sampai jatah liburnya habis, ditambah hari berikutnya yang belum lewat.
DateTime streakAlive(Streak s, DateTime now) =>
    DateTime(now.year, now.month, now.day + s.rest + (s.today ? 1 : 0));

// ---------------------------------------------------------------- tantangan

enum ChallengeStatus { active, won, lost, upcoming }

class ChallengeState {
  const ChallengeState(this.status, this.progress, this.detail, this.dayIndex);
  final ChallengeStatus status;

  /// 0..1 untuk bilah kemajuan.
  final double progress;
  final String detail;

  /// Hari ke berapa (1..days), 0 bila belum mulai.
  final int dayIndex;
}

/// Menilai tantangan terhadap transaksi. [money] memformat jumlah.
ChallengeState evaluateChallenge(
  Challenge c,
  Iterable<Txn> txns,
  DateTime now, {
  String Function(int)? money,
  Set<String>? categoryIds,
}) {
  final m = money ?? (v) => '$v';
  final cats = categoryIds ?? {?c.categoryId};
  final start = _day(c.start), end = _day(c.end), today = _day(now);
  // Tantangan dimulai di tengah hari: transaksi hari pertama yang sudah
  // tercatat sebelum tantangan dibuat tidak ikut dihitung.
  final since = c.since;
  bool before(Txn t) =>
      since != null &&
      _day(t.occurredAt) == start &&
      t.updatedAt.isBefore(since);
  if (today.isBefore(start)) {
    return const ChallengeState(ChallengeStatus.upcoming, 0, 'Belum mulai', 0);
  }
  final finished = today.isAfter(end);
  final last = finished ? end : today;
  final dayIndex = daysBetween(start, last) + 1;
  final inRange = [
    for (final t in txns)
      if (!t.deleted &&
          t.personal &&
          t.kind != TxKind.transfer &&
          !_day(t.occurredAt).isBefore(start) &&
          !_day(t.occurredAt).isAfter(last) &&
          !before(t))
        t,
  ];
  final spentByDay = <DateTime, int>{};
  for (final t in inRange) {
    if (t.kind == TxKind.expense) {
      final k = _day(t.occurredAt);
      spentByDay[k] = (spentByDay[k] ?? 0) + t.amount;
    }
  }
  switch (c.kind) {
    case ChallengeKind.nospend:
      // Hari ini baru dihitung sesudah lewat (belum tentu tetap tanpa belanja).
      var free = 0;
      // DateTime(y, m, d + 1), bukan add(1 hari): tetap tengah malam saat DST.
      for (
        var d = start;
        !d.isAfter(last);
        d = DateTime(d.year, d.month, d.day + 1)
      ) {
        final passed = d.isBefore(today) || finished;
        if (passed && !spentByDay.containsKey(d)) free++;
      }
      final need = c.target <= 0 ? 1 : c.target;
      final daysLeft = finished ? 0 : daysBetween(today, end) + 1;
      final st = free >= need
          ? ChallengeStatus.won
          : free + daysLeft < need
          ? ChallengeStatus.lost
          : ChallengeStatus.active;
      return ChallengeState(
        st,
        (free / need).clamp(0, 1).toDouble(),
        '$free dari $need hari tanpa belanja',
        dayIndex,
      );
    case ChallengeKind.catcap:
      var spent = 0;
      for (final t in inRange) {
        if (t.kind != TxKind.expense) continue;
        for (final (id, a) in t.parts) {
          if (cats.contains(id)) spent += a;
        }
      }
      final st = spent > c.amount
          ? ChallengeStatus.lost
          : finished
          ? ChallengeStatus.won
          : ChallengeStatus.active;
      return ChallengeState(
        st,
        c.amount <= 0 ? 1 : (spent / c.amount).clamp(0, 1).toDouble(),
        'Terpakai ${m(spent)} dari ${m(c.amount)}',
        dayIndex,
      );
    case ChallengeKind.dailycap:
      final over = spentByDay.entries.where((e) => e.value > c.amount).length;
      final st = over > 0
          ? ChallengeStatus.lost
          : finished
          ? ChallengeStatus.won
          : ChallengeStatus.active;
      final todaySpent = spentByDay[today] ?? 0;
      return ChallengeState(
        st,
        (dayIndex / c.days).clamp(0, 1).toDouble(),
        st == ChallengeStatus.lost
            ? 'Batas harian ${m(c.amount)} terlewati'
            : finished
            ? 'Semua hari di bawah ${m(c.amount)}'
            : 'Hari ini ${m(todaySpent)} dari ${m(c.amount)}',
        dayIndex,
      );
    case ChallengeKind.save:
      var net = 0;
      for (final t in inRange) {
        net += t.kind == TxKind.income ? t.amount : -t.amount;
      }
      final st = !finished
          ? ChallengeStatus.active
          : net >= c.amount
          ? ChallengeStatus.won
          : ChallengeStatus.lost;
      return ChallengeState(
        st,
        c.amount <= 0 ? 1 : (net / c.amount).clamp(0, 1).toDouble(),
        'Tersisihkan ${m(net < 0 ? 0 : net)} dari ${m(c.amount)}',
        dayIndex,
      );
  }
}

// ---------------------------------------------------------------- lukisan

/// Jumlah hari yang pernah dicatat, termasuk hari tanpa belanja yang ditandai.
/// Hari yang terlewat tidak mengurangi apa pun.
int recordedDays(Iterable<Txn> txns, {Iterable<DateTime> free = const []}) => {
  for (final t in txns)
    if (_manual(t)) _day(t.occurredAt),
  for (final d in free) _day(d),
}.length;

/// Tahap tumbuhnya lukisan Beranda: (hari mencatat, yang tumbuh).
const gardenStages = [
  (1, 'Tunas'),
  (3, 'Rumput dan bunga'),
  (7, 'Bunga warna-warni'),
  (14, 'Semak'),
  (30, 'Pohon muda'),
  (60, 'Pohon rindang'),
  (100, 'Rumah kecil'),
  (200, 'Kawanan burung'),
  (365, 'Pohon berbunga emas'),
];

/// Tahap yang sudah dicapai, 0 sampai jumlah [gardenStages].
int gardenStage(int days) => gardenStages.where((s) => days >= s.$1).length;

// ---------------------------------------------------------------- lencana

class BadgeDef {
  const BadgeDef(this.id, this.title, this.desc, this.icon, this.color);
  final String id, title, desc, icon;
  final int color;
}

const badges = [
  BadgeDef(
    'first',
    'Langkah pertama',
    'Catat transaksi pertamamu',
    'flag',
    0xFF0CA678,
  ),
  BadgeDef(
    'streak7',
    'Seminggu rajin',
    'Mencatat 7 hari berturut-turut',
    'fire',
    0xFFF76707,
  ),
  BadgeDef(
    'streak30',
    'Sebulan konsisten',
    'Mencatat 30 hari berturut-turut',
    'fire',
    0xFFE8590C,
  ),
  BadgeDef(
    'streak100',
    'Pencatat sejati',
    'Mencatat 100 hari berturut-turut',
    'crown',
    0xFFB7892B,
  ),
  BadgeDef(
    'count100',
    '100 catatan',
    'Mencatat 100 transaksi',
    'star',
    0xFF1C7ED6,
  ),
  BadgeDef(
    'count1000',
    '1.000 catatan',
    'Mencatat 1.000 transaksi',
    'medal',
    0xFF7048E8,
  ),
  BadgeDef(
    'nospend5',
    'Dompet istirahat',
    '5 hari tanpa belanja dalam sebulan',
    'nospend',
    0xFF0B7285,
  ),
  BadgeDef(
    'goal',
    'Target tercapai',
    'Menyelesaikan satu target tabungan',
    'piggy',
    0xFFE64980,
  ),
  BadgeDef(
    'debtfree',
    'Lunas!',
    'Melunasi satu utang',
    'handshake',
    0xFF2F9E44,
  ),
  BadgeDef(
    'saver3',
    'Penabung',
    'Pemasukan lebih besar dari pengeluaran 3 bulan berturut-turut',
    'plant',
    0xFF5C940D,
  ),
  BadgeDef(
    'challenge1',
    'Penantang',
    'Menyelesaikan satu tantangan hemat',
    'trophy',
    0xFFF59F00,
  ),
  BadgeDef(
    'challenge5',
    'Juara hemat',
    'Menyelesaikan 5 tantangan hemat',
    'rocket',
    0xFFD6336C,
  ),
];

/// Kemajuan tiap lencana: (sekarang, target). Lencana didapat bila sekarang >= target.
Map<String, (int, int)> badgeProgress({
  required List<Txn> txns,
  required List<Goal> goals,
  required List<Debt> debts,
  required List<Challenge> challenges,
  required DateTime now,
  Set<String>? Function(Challenge c)? challengeCats,
  Iterable<Txn>? challengeTxns,
  Iterable<DateTime> free = const [],
}) {
  final manual = txns.where(_manual).toList();
  // Belanja dan pemasukan buku usaha bukan kebiasaan pribadi.
  final own = challengeTxns ?? txns;
  final s = recordStreak(manual, now, free: free);
  // Hari tanpa belanja terbanyak dalam satu bulan (hanya hari yang sudah lewat
  // dan sesudah transaksi pertama).
  var bestFree = 0;
  if (manual.isNotEmpty) {
    final spent = <DateTime>{
      for (final t in own)
        if (!t.deleted && t.kind == TxKind.expense && t.personal)
          _day(t.occurredAt),
    };
    final first = manual
        .map((t) => _day(t.occurredAt))
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final today = _day(now);
    final perMonth = <int, int>{};
    for (
      var d = first;
      d.isBefore(today);
      d = DateTime(d.year, d.month, d.day + 1)
    ) {
      if (!spent.contains(d)) {
        final k = d.year * 12 + d.month;
        perMonth[k] = (perMonth[k] ?? 0) + 1;
      }
    }
    for (final v in perMonth.values) {
      if (v > bestFree) bestFree = v;
    }
  }
  // Bulan penuh berturut-turut dengan selisih positif.
  final net = <int, int>{};
  for (final t in own) {
    if (t.deleted || !t.personal || t.kind == TxKind.transfer) continue;
    if (t.extra['sample'] == true) continue;
    final k = t.occurredAt.year * 12 + t.occurredAt.month;
    net[k] = (net[k] ?? 0) + (t.kind == TxKind.income ? t.amount : -t.amount);
  }
  final thisMonth = now.year * 12 + now.month;
  var bestRun = 0, run = 0;
  final ks = net.keys.where((k) => k < thisMonth).toList()..sort();
  int? prev;
  for (final k in ks) {
    final ok = net[k]! > 0;
    run = ok ? (prev != null && k == prev + 1 ? run + 1 : 1) : 0;
    if (run > bestRun) bestRun = run;
    prev = k;
  }
  final won = challenges
      .where(
        (c) =>
            evaluateChallenge(
              c,
              own,
              now,
              categoryIds: challengeCats?.call(c),
            ).status ==
            ChallengeStatus.won,
      )
      .length;
  return {
    'first': (manual.length, 1),
    'streak7': (s.best, 7),
    'streak30': (s.best, 30),
    'streak100': (s.best, 100),
    'count100': (manual.length, 100),
    'count1000': (manual.length, 1000),
    'nospend5': (bestFree, 5),
    'goal': (goals.where((g) => g.done && g.extra['sample'] != true).length, 1),
    'debtfree': (
      debts
          .where(
            (d) =>
                d.kind == DebtKind.owe &&
                d.settled &&
                d.extra['sample'] != true,
          )
          .length,
      1,
    ),
    'saver3': (bestRun, 3),
    'challenge1': (won, 1),
    'challenge5': (won, 5),
  };
}

/// Templat tantangan yang bisa dipilih.
class ChallengeTemplate {
  const ChallengeTemplate(
    this.kind,
    this.title,
    this.desc,
    this.icon,
    this.color, {
    this.days = 7,
    this.target = 0,
  });
  final ChallengeKind kind;
  final String title, desc, icon;
  final int color, days, target;
}

const challengeTemplates = [
  ChallengeTemplate(
    ChallengeKind.nospend,
    '3 hari tanpa belanja',
    'Kumpulkan 3 hari tanpa pengeluaran dalam seminggu',
    'nospend',
    0xFF0B7285,
    days: 7,
    target: 3,
  ),
  ChallengeTemplate(
    ChallengeKind.nospend,
    '8 hari tanpa belanja',
    'Kumpulkan 8 hari tanpa pengeluaran dalam 30 hari',
    'nospend',
    0xFF1C7ED6,
    days: 30,
    target: 8,
  ),
  ChallengeTemplate(
    ChallengeKind.catcap,
    'Rem jajan satu kategori',
    'Batasi belanja satu kategori (mis. kopi atau jajan) selama seminggu',
    'coffee',
    0xFFE8590C,
    days: 7,
  ),
  ChallengeTemplate(
    ChallengeKind.dailycap,
    'Batas belanja harian',
    'Belanja tiap hari tidak lebih dari batas yang kamu tentukan',
    'gauge',
    0xFF7048E8,
    days: 7,
  ),
  ChallengeTemplate(
    ChallengeKind.save,
    'Sisihkan uang sebulan',
    'Pemasukan dikurangi pengeluaran mencapai target dalam 30 hari',
    'piggy',
    0xFF0CA678,
    days: 30,
  ),
];

/// Berapa hari catatan yang ada sampai kemarin, paling banyak [most].
int _recordedDays(Iterable<Txn> txns, DateTime now, int most) {
  final today = DateTime.utc(now.year, now.month, now.day);
  var days = 0;
  for (final t in txns) {
    if (t.deleted) continue;
    final d = t.occurredAt;
    final ago = today.difference(DateTime.utc(d.year, d.month, d.day)).inDays;
    if (ago > days) days = ago;
    if (days >= most) return most;
  }
  return days;
}

/// Saran batas untuk kategori: 80% dari rata-rata belanja per [days] hari
/// selama 4 periode terakhir, dibulatkan ke ribuan. Yang baru mulai mencatat
/// dihitung dari hari yang ada saja, minimal seminggu.
int suggestCap(
  Iterable<Txn> txns,
  Set<String>? categoryIds,
  int days,
  DateTime now,
) {
  final today = _day(now);
  final from = DateTime(today.year, today.month, today.day - days * 4);
  var total = 0;
  for (final t in txns) {
    if (t.deleted || t.kind != TxKind.expense || !t.personal) continue;
    if (t.occurredAt.isBefore(from) || !t.occurredAt.isBefore(today)) {
      continue;
    }
    for (final (id, a) in t.parts) {
      if (categoryIds == null || categoryIds.contains(id)) total += a;
    }
  }
  final least = days < 7 ? days : 7;
  final had = _recordedDays(txns, now, days * 4);
  final v = total / (had < least ? least : had) * days * .8;
  return (v / 1000).round() * 1000;
}

/// Saran target menabung: 10% dari rata-rata pemasukan per [days] hari selama
/// 3 periode terakhir, minimal Rp100.000.
int suggestSave(Iterable<Txn> txns, int days, DateTime now) {
  final from = DateTime(now.year, now.month, now.day - days * 3);
  var total = 0;
  for (final t in txns) {
    if (t.deleted || t.kind != TxKind.income || !t.personal) continue;
    if (t.occurredAt.isBefore(from) || t.occurredAt.isAfter(now)) continue;
    total += t.amount;
  }
  // Gaji datang sekali sebulan, jadi kurang dari satu periode tidak dikalikan.
  final periods = (_recordedDays(txns, now, days * 3) / days).clamp(1, 3);
  final v = (total / periods * .1 / 10000).round() * 10000;
  return v < 100000 ? 100000 : v;
}
