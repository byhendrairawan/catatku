/// Level belanja sebulan: hemat atau boros, dengan julukannya. Patokannya
/// bagian pemasukan yang terpakai. Bulan tanpa pemasukan dibandingkan dengan
/// rata-rata belanja sampai tiga bulan sebelumnya.
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart';
import 'compare.dart' show CompareRow, topChanges;

/// Urut dari yang paling boros, jadi `index + 1` adalah tingkatnya.
enum SpendLevel {
  leaking('Dompet Bocor', 'Sangat boros', 'wallet', 0xFFD92D20),
  spender('Tukang Jajan', 'Boros', 'bag', 0xFFE8590C),
  balanced('Si Imbang', 'Seimbang', 'scales', 0xFF1C7ED6),
  saver('Juru Irit', 'Hemat', 'piggy', 0xFF0CA678),
  master('Raja Hemat', 'Sangat hemat', 'crown', 0xFFF59F00);

  const SpendLevel(this.nick, this.label, this.icon, this.color);

  /// Julukan, mis. "Juru Irit", dan golongannya, mis. "Hemat".
  final String nick, label, icon;
  final int color;

  int get step => index + 1;
}

enum SpendBasis { income, average }

/// Batas atas (bagian dari patokan) untuk sangat hemat, hemat, seimbang, dan
/// boros. Lewat dari yang terakhir berarti sangat boros. Sisa 20% pemasukan
/// sama dengan patokan "sehat" di Cek kesehatan.
List<double> spendLimits(SpendBasis b) => switch (b) {
  SpendBasis.income => const [.6, .8, .9, 1],
  SpendBasis.average => const [.7, .9, 1.1, 1.3],
};

SpendLevel spendLevelOf(double ratio, SpendBasis basis) {
  final i = spendLimits(basis).indexWhere((x) => ratio <= x);
  return i < 0 ? SpendLevel.leaking : SpendLevel.values[4 - i];
}

/// Belanja yang tercatat minimal sekian kali supaya sebulan bisa dinilai;
/// kurang dari itu biasanya bulannya baru sebagian dicatat.
const minSpendNotes = 5;

class SpendReport {
  const SpendReport({
    required this.range,
    required this.running,
    required this.income,
    required this.spent,
    required this.count,
    required this.basis,
    required this.base,
    required this.top,
    required this.changes,
    required this.prevSpent,
  });
  final DateRange range;

  /// Bulannya belum selesai, jadi levelnya masih bisa berubah.
  final bool running;
  final int income, spent;

  /// Banyak catatan belanja.
  final int count;
  final SpendBasis basis;

  /// Patokannya: pemasukan bulan itu, atau rata-rata belanja sebelumnya.
  /// 0 bila belum ada yang bisa dijadikan patokan.
  final int base;

  /// Kategori utama terbesar: (id, jumlah).
  final List<(String?, int)> top;

  /// Kategori yang paling mendorong naik atau turun dari bulan sebelumnya.
  final List<CompareRow> changes;
  final int prevSpent;

  double get ratio => base <= 0 ? 0 : spent / base;

  /// Null bila catatannya belum cukup untuk dinilai.
  SpendLevel? get level =>
      base <= 0 || count < minSpendNotes ? null : spendLevelOf(ratio, basis);

  /// Batas belanja (rupiah) supaya tetap di [l].
  int limitOf(SpendLevel l) => (spendLimits(basis)[4 - l.index] * base).floor();

  /// Yang masih bisa dibelanjakan sebelum turun satu level. Null di level
  /// terbawah.
  int? get room {
    final l = level;
    return l == null || l == SpendLevel.leaking ? null : limitOf(l) - spent;
  }

  /// Yang perlu dikurangi untuk naik satu level. Null di level teratas.
  int? get toClimb {
    final l = level;
    if (l == null || l == SpendLevel.master) return null;
    return spent - limitOf(SpendLevel.values[l.index + 1]);
  }
}

/// Laporan bulan ke-[offset] (0 = bulan ini, -1 = bulan lalu) dari semua buku
/// pribadi. Buku usaha, transfer, dan uang kantor tidak ikut.
SpendReport spendReport(Repository r, int offset, DateTime now) {
  final biz = {
    for (final b in r.books)
      if (b.business) b.id,
  };
  DateRange month(int o) =>
      periodRange(PeriodType.month, o, now, monthStart: r.settings.monthStart);
  List<Txn> list(DateRange x) => [
    for (final t in r.allBetween(x.start, x.end))
      if (!biz.contains(t.bookId)) t,
  ];
  int notes(List<Txn> l) =>
      l.where((t) => t.kind == TxKind.expense && t.personal).length;

  final range = month(offset);
  final cur = list(range), prev = list(month(offset - 1));
  final income = sumKind(cur, TxKind.income);
  var basis = SpendBasis.income, base = income;
  if (income <= 0) {
    basis = SpendBasis.average;
    final first = r.allTxns.lastOrNull?.occurredAt;
    final past = [
      for (var i = 1; i <= 3; i++)
        // Bulan pertama yang baru dicatat dari tengah membuat rata-ratanya
        // terlalu kecil, jadi dilewati.
        if (first != null &&
            dayOf(first).difference(month(offset - i).start).inDays < 7)
          if (list(month(offset - i)) case final l
              when notes(l) >= minSpendNotes)
            sumKind(l, TxKind.expense),
    ];
    base = past.isEmpty
        ? 0
        : (past.fold<int>(0, (a, v) => a + v) / past.length).round();
  }
  Map<String?, int> cats(List<Txn> l) =>
      rollUp(byCategory(l, TxKind.expense), r.parentMap);
  final mine = cats(cur), before = cats(prev);
  final top = mine.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final running = !range.end.isBefore(dayOf(now));
  return SpendReport(
    range: range,
    running: running,
    income: income,
    spent: sumKind(cur, TxKind.expense),
    count: notes(cur),
    basis: basis,
    base: base,
    top: [for (final e in top.take(3)) (e.key, e.value)],
    // Bulan yang masih berjalan belum adil dibandingkan dengan sebulan penuh.
    changes: running || before.isEmpty ? const [] : topChanges(mine, before),
    prevSpent: sumKind(prev, TxKind.expense),
  );
}

/// Bulan yang laporannya ditawarkan di Beranda: bulan ini pada hari
/// terakhirnya, bulan lalu selama tujuh hari pertama. Null di luar itu.
int? spendReportSeason(DateTime now, {int monthStart = 1}) {
  final cur = periodRange(PeriodType.month, 0, now, monthStart: monthStart);
  final today = dayOf(now);
  if (today == cur.end) return 0;
  return today.isBefore(
        DateTime(cur.start.year, cur.start.month, cur.start.day + 7),
      )
      ? -1
      : null;
}

/// Hari terakhir bulan ini dan bulan depan, untuk pengingat laporan.
List<DateTime> spendReportDays(DateTime now, {int monthStart = 1}) => [
  for (var i = 0; i < 2; i++)
    periodRange(PeriodType.month, i, now, monthStart: monthStart).end,
];
