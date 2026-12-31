/// Logika murni (tanpa UI) supaya mudah dites.
library;

import 'dart:math';

import 'package:uuid/uuid.dart';

import '../data/models.dart';
import 'loan.dart' show effectiveRateOf;
import 'vehicle.dart' show installmentDate;

/// Jumlah terbesar yang dihitung (2 pangkat 52, aman di semua perangkat).
/// Ditulis sebagai angka: geseran bit di atas 32 menjadi 0 di versi web.
const maxAmount = 4503599627370496;

enum PeriodType { day, week, month, year }

int daysBetween(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

class DateRange {
  const DateRange(this.start, this.end);
  final DateTime start; // tanggal, inklusif
  final DateTime end; // tanggal, inklusif
  bool contains(DateTime t) {
    final d = dayOf(t);
    return !d.isBefore(start) && !d.isAfter(end);
  }

  List<DateTime> get days {
    final out = <DateTime>[];
    for (
      var d = start;
      !d.isAfter(end);
      d = DateTime(d.year, d.month, d.day + 1)
    ) {
      out.add(d);
    }
    return out;
  }

  @override
  bool operator ==(Object other) =>
      other is DateRange && other.start == start && other.end == end;
  @override
  int get hashCode => Object.hash(start, end);
  @override
  String toString() => '${ymd(start)}..${ymd(end)}';
}

/// Rentang periode yang memuat [now], digeser [offset] periode.
/// [monthStart] = tanggal awal bulan keuangan (1..28), [weekStart] = 1 (Senin) .. 7 (Minggu).
DateRange periodRange(
  PeriodType type,
  int offset,
  DateTime now, {
  int monthStart = 1,
  int weekStart = DateTime.monday,
}) {
  final t = DateTime(now.year, now.month, now.day);
  switch (type) {
    case PeriodType.day:
      final d = DateTime(t.year, t.month, t.day + offset);
      return DateRange(d, d);
    case PeriodType.week:
      final diff = (t.weekday - weekStart + 7) % 7;
      final a = DateTime(t.year, t.month, t.day - diff + offset * 7);
      return DateRange(a, DateTime(a.year, a.month, a.day + 6));
    case PeriodType.month:
      var m = t.month;
      if (t.day < monthStart) m--;
      final a = DateTime(t.year, m + offset, monthStart);
      final b = DateTime(t.year, m + offset + 1, monthStart - 1);
      return DateRange(a, b);
    case PeriodType.year:
      return DateRange(
        DateTime(t.year + offset, 1, 1),
        DateTime(t.year + offset, 12, 31),
      );
  }
}

DateRange cycleRange(
  Budget b,
  DateTime now, {
  int monthStart = 1,
  int weekStart = DateTime.monday,
}) {
  if (b.cycle == Cycle.custom) {
    return DateRange(dayOf(b.startDate ?? now), dayOf(b.endDate ?? now));
  }
  final type = {
    Cycle.day: PeriodType.day,
    Cycle.week: PeriodType.week,
    Cycle.month: PeriodType.month,
    Cycle.year: PeriodType.year,
  }[b.cycle]!;
  return periodRange(
    type,
    0,
    now,
    monthStart: monthStart,
    weekStart: weekStart,
  );
}

/// Menghitung ekspresi keypad, mis. "12000+3500×2". Perkalian/pembagian didahulukan.
/// Hasil dibulatkan ke bilangan bulat; ekspresi tidak valid menghasilkan 0.
int evalExpression(String s) {
  final tokens = RegExp(r'\d+(?:\.\d+)?|[+\-×÷*/]')
      .allMatches(s)
      .map((m) => m.group(0)!)
      .toList();
  if (tokens.isEmpty) return 0;
  final terms = <double>[];
  var sign = 1.0;
  double? acc;
  String? mul;
  for (final t in tokens) {
    if (t == '+' || t == '-') {
      if (acc != null) terms.add(sign * acc);
      sign = t == '-' ? -1 : 1;
      acc = null;
      mul = null;
    } else if (t == '×' || t == '*' || t == '÷' || t == '/') {
      mul = (t == '÷' || t == '/') ? '÷' : '×';
    } else {
      final v = double.parse(t);
      if (acc == null) {
        acc = v;
      } else if (mul == '×') {
        acc *= v;
      } else if (mul == '÷') {
        acc = v == 0 ? acc : acc / v;
      } else {
        acc = v; // dua angka tanpa operator: ambil yang terakhir
      }
      mul = null;
    }
  }
  if (acc != null) terms.add(sign * acc);
  // Di atas ini angkanya tidak lagi tepat (dan bisa tak hingga).
  const most = 999999999999999.0;
  final v = terms.fold<double>(0, (a, b) => a + b);
  return v.isNaN ? 0 : v.clamp(-most, most).round();
}

/// Perubahan jumlah uang di semua dompet karena [t]. Transfer antar dompet
/// tidak mengubahnya; beli/jual investasi (transfer satu sisi) mengubahnya.
int cashDelta(Txn t) => switch (t.kind) {
  TxKind.income => t.amount,
  TxKind.expense => -t.amount,
  TxKind.transfer =>
    (t.toAccountId == null ? 0 : t.amount) -
        (t.accountId == null ? 0 : t.amount),
};

/// Saldo akun: saldo awal + pemasukan − pengeluaran − transfer keluar + transfer masuk.
int accountBalance(Account a, Iterable<Txn> txns) {
  var b = a.initialBalance;
  for (final t in txns) {
    if (t.deleted) continue;
    if (t.accountId == a.id) {
      b += t.kind == TxKind.income ? t.amount : -t.amount;
    }
    if (t.kind == TxKind.transfer && t.toAccountId == a.id) b += t.amount;
  }
  return b;
}

/// Saldo semua [accounts] sekaligus (id akun -> saldo), sekali lewat [txns].
Map<String, int> accountBalances(
  Iterable<Account> accounts,
  Iterable<Txn> txns,
) {
  final out = {for (final a in accounts) a.id: a.initialBalance};
  void add(String? id, int v) {
    final cur = out[id];
    if (cur != null) out[id!] = cur + v;
  }

  for (final t in txns) {
    if (t.deleted) continue;
    add(t.accountId, t.kind == TxKind.income ? t.amount : -t.amount);
    if (t.kind == TxKind.transfer) add(t.toAccountId, t.amount);
  }
  return out;
}

/// Jumlah pemasukan/pengeluaran pribadi (reimburse kantor tidak dihitung).
int sumKind(Iterable<Txn> txns, TxKind kind) => txns
    .where((t) => !t.deleted && t.kind == kind && t.personal)
    .fold(0, (s, t) => s + t.amount);

/// Total per kategori, memperhitungkan split. Hanya transaksi pribadi.
Map<String?, int> byCategory(Iterable<Txn> txns, TxKind kind) {
  final out = <String?, int>{};
  for (final t in txns) {
    if (t.deleted || t.kind != kind || !t.personal) continue;
    for (final (c, a) in t.parts) {
      out[c] = (out[c] ?? 0) + a;
    }
  }
  return out;
}

/// Menggabungkan subkategori ke kategori utamanya.
Map<String?, int> rollUp(Map<String?, int> agg, Map<String, String> parents) {
  final out = <String?, int>{};
  for (final e in agg.entries) {
    final k = parents[e.key] ?? e.key;
    out[k] = (out[k] ?? 0) + e.value;
  }
  return out;
}

class BudgetUsage {
  BudgetUsage(
    this.range,
    this.spent,
    this.items, {
    this.carry = 0,
    this.shift = 0,
  });
  final DateRange range;
  final int spent;
  final Map<String, int> items; // categoryId -> terpakai

  /// Sisa periode lalu yang dibawa (anggaran bergulir).
  final int carry;

  /// Jatah yang digeser dari (+) atau ke (-) anggaran lain periode ini.
  final int shift;
  int cap(int limit) => limit + carry + shift;
  double ratio(int limit) => cap(limit) <= 0 ? 0 : spent / cap(limit);
}

/// Pemakaian anggaran [b] pada periode yang memuat [now]. [since] = waktu
/// catatan pertama di aplikasi; tanpa itu dicari dari [txns].
BudgetUsage budgetUsage(
  Budget b,
  Iterable<Txn> txns,
  DateTime now, {
  int monthStart = 1,
  int weekStart = DateTime.monday,
  Map<String, String> parents = const {},
  DateTime? since,
}) {
  final r = cycleRange(b, now, monthStart: monthStart, weekStart: weekStart);
  final ids = b.items.map((e) => e.categoryId).toSet();
  (int, Map<String, int>) tally(DateRange r) {
    var spent = 0;
    final per = <String, int>{for (final id in ids) id: 0};
    for (final t in txns) {
      if (t.deleted || t.kind != TxKind.expense || !t.personal) continue;
      if (!r.contains(t.occurredAt)) continue;
      if (b.bookId != null && t.bookId != b.bookId) continue;
      for (final (raw, a) in t.parts) {
        // Subkategori dihitung ke anggaran induknya.
        final c = raw != null && !ids.contains(raw) && parents.containsKey(raw)
            ? parents[raw]
            : raw;
        if (ids.isEmpty || ids.contains(c)) spent += a;
        if (c != null && per.containsKey(c)) per[c] = per[c]! + a;
      }
    }
    return (spent, per);
  }

  final (spent, per) = tally(r);
  var carry = 0;
  if (b.rollover && b.cycle != Cycle.custom) {
    final prev = cycleRange(
      b,
      DateTime(r.start.year, r.start.month, r.start.day - 1),
      monthStart: monthStart,
      weekStart: weekStart,
    );
    // Sebelum mulai mencatat tidak ada sisa yang bisa dibawa: pengguna baru
    // jangan sampai mendapat batas dua kali lipat.
    since ??= txns
        .where((t) => !t.deleted)
        .map((t) => t.occurredAt)
        .fold<DateTime?>(null, (a, d) => a == null || d.isBefore(a) ? d : a);
    final from = b.rolloverFrom;
    if (since != null &&
        !dayOf(since).isAfter(prev.end) &&
        (from == null || !from.isAfter(prev.end))) {
      final (ps, _) = tally(prev);
      final limit = b.limit + b.shiftAt(prev.start);
      carry = (limit - ps).clamp(0, limit < 0 ? 0 : limit);
    }
  }
  return BudgetUsage(r, spent, per, carry: carry, shift: b.shiftAt(r.start));
}

/// Anggaran bulanan menyeluruh (tanpa pilihan kategori) untuk acuan "aman
/// dibelanjakan per hari". Anggaran per kategori tidak dipakai karena hanya
/// membatasi sebagian belanja; memakainya membuat batas aman jadi 0 padahal
/// masih ada sisa pemasukan. [bookId] = buku yang sedang dilihat (null = semua).
/// Null bila tidak ada anggaran menyeluruh.
///
/// [books] = buku yang belanjanya dihitung saat semua buku dilihat; tanpa
/// anggaran semua buku, batasnya baru ada bila tiap buku itu punya anggaran.
int? overallMonthlyBudget(
  Iterable<Budget> budgets,
  String? bookId, {
  Iterable<String>? books,
  int Function(Budget b)? capOf,
}) {
  final perBook = <String?, int>{};
  for (final b in budgets) {
    if (b.deleted || b.cycle != Cycle.month || b.items.isNotEmpty) continue;
    if (bookId != null && b.bookId != null && b.bookId != bookId) continue;
    final k = b.bookId;
    // [capOf]: batas periode ini, termasuk sisa bulan lalu yang dibawa.
    final cap = capOf?.call(b) ?? b.limit;
    if (cap > (perBook[k] ?? 0)) perBook[k] = cap;
  }
  if (perBook.isEmpty) return null;
  // Buku yang punya anggaran sendiri memakai itu, bukan ditambah anggaran
  // semua buku.
  if (bookId != null) return perBook[bookId] ?? perBook[null];
  // Anggaran semua buku sudah memuat belanja di setiap buku, jadi tidak
  // ditambah lagi dengan anggaran per buku.
  if (perBook[null] case final all?) return all;
  // Hanya sebagian buku yang dibatasi: jumlahnya bukan batas semua belanja.
  if (books == null || !books.every(perBook.containsKey)) return null;
  return books.fold<int>(0, (a, id) => a + perBook[id]!);
}

/// Menambah [n] bulan; tanggal yang tidak ada di bulan tujuan (31 Feb)
/// dibulatkan ke tanggal terakhir bulan itu, bukan meluap ke bulan berikutnya.
DateTime addMonths(DateTime d, int n) => _addMonths(d, n, d.day);

DateTime advance(DateTime d, Frequency f, {int? anchorDay, int every = 1}) {
  // Nol atau minus membuat tanggalnya tidak pernah maju.
  if (every < 1) every = 1;
  return switch (f) {
    Frequency.day => DateTime(d.year, d.month, d.day + every),
    Frequency.week => DateTime(d.year, d.month, d.day + 7 * every),
    Frequency.month => _addMonths(d, every, anchorDay ?? d.day),
    Frequency.year => _addMonths(d, 12 * every, anchorDay ?? d.day),
  };
}

DateTime _addMonths(DateTime d, int n, int day) {
  final first = DateTime(d.year, d.month + n, 1);
  final last = DateTime(first.year, first.month + 1, 0).day;
  return DateTime(first.year, first.month, day > last ? last : day);
}

/// Id tetap untuk transaksi berulang pada satu tanggal. Dua perangkat yang
/// sama-sama membuat tagihan ini menghasilkan id yang sama, jadi setelah
/// sinkron tidak muncul catatan ganda.
String recurringTxnId(String ruleId, DateTime date) =>
    const Uuid().v5(Namespace.url.value, 'catatku:rec:$ruleId:${ymd(date)}');

/// Membuat transaksi yang jatuh tempo dari aturan berulang dan memajukan next_date.
/// Waktu ubah transaksi diisi waktu jadwalnya (bukan sekarang) supaya hasil
/// suntingan/penghapusan pengguna di perangkat lain selalu menang saat sinkron.
/// Yang dijeda tidak bergerak; yang punya batas berhenti di tanggal itu.
List<Txn> dueRecurring(RecurringRule r, DateTime today) {
  final out = <Txn>[];
  // Yang jumlahnya ditanya dulu dicatat dari lembar tagihannya.
  if (r.paused || r.ask) return out;
  final limit = DateTime(today.year, today.month, today.day);
  // Hanya tanggalnya yang dihitung: jam di nextDate (mis. dari "besok" saat
  // aturan dibuat) tidak boleh menunda catatan ke hari berikutnya.
  r.nextDate = DateTime(r.nextDate.year, r.nextDate.month, r.nextDate.day);
  var guard = 0;
  while (!r.nextDate.isAfter(limit) && !r.ended && guard < 400) {
    final at = DateTime(r.nextDate.year, r.nextDate.month, r.nextDate.day, 8);
    out.add(
      Txn(
        id: recurringTxnId(r.id, r.nextDate),
        bookId: r.bookId,
        kind: r.kind,
        amount: r.amount,
        categoryId: r.categoryId,
        accountId: r.accountId,
        toAccountId: r.kind == TxKind.transfer ? r.toAccountId : null,
        occurredAt: at,
        memo: r.memo,
        recurringId: r.id,
        updatedAt: at.toUtc(),
        dirty: true,
      ),
    );
    r.nextDate = advance(
      r.nextDate,
      r.frequency,
      anchorDay: r.anchorDay,
      every: r.every,
    );
    guard++;
  }
  return out;
}

/// Memajukan jadwal [r] satu kali.
void nextTurn(RecurringRule r) => r.nextDate = advance(
  r.nextDate,
  r.frequency,
  anchorDay: r.anchorDay,
  every: r.every,
);

/// Memajukan jadwal [r] ke tanggal pertama yang belum lewat, tanpa mencatat
/// yang terlewat.
void skipMissed(RecurringRule r, DateTime now) {
  final today = dayOf(now);
  while (dayOf(r.nextDate).isBefore(today)) {
    r.nextDate = advance(
      r.nextDate,
      r.frequency,
      anchorDay: r.anchorDay,
      every: r.every,
    );
  }
}

/// Satu sel CSV. Teks yang diawali tanda rumus (mis. `=HYPERLINK(...)` dari
/// catatan hasil impor) diberi tanda petik, supaya Excel dan sejenisnya tidak
/// menjalankannya. Angka biasa seperti -5000 dibiarkan.
String csvEscape(Object? v) {
  var s = '${v ?? ''}';
  if (RegExp(r'^[=+\-@\t\r]').hasMatch(s) && num.tryParse(s) == null) {
    s = "'$s";
  }
  return RegExp(r'[",\r\n;]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
}

// ---------- insight bulanan

class MonthInsight {
  MonthInsight({
    required this.spent,
    required this.income,
    required this.prevSpentToDate,
    required this.spentToDate,
    required this.projected,
    required this.dailyAvg,
    required this.safePerDay,
    required this.daysLeft,
    required this.topCategoryId,
    required this.topAmount,
    this.reserved = 0,
    this.setAside = 0,
    this.cap = 0,
    this.spentToday = 0,
    this.todayQuota = 0,
  });

  /// Acuan batas belanja periode ini: anggaran bulanan atau pemasukan.
  final int cap;

  /// Belanja hari ini di luar tagihan rutin dan cicilan, yang sudah lebih dulu
  /// disisihkan lewat [reserved].
  final int spentToday;

  /// Jatah belanja hari ini sejak pagi; 0 bila tidak ada yang bisa dibagi.
  final int todayQuota;

  /// Jatah per hari mulai besok; 0 di hari terakhir atau bila uangnya habis.
  int get tomorrowQuota {
    final room = cap - spent - reserved - setAside;
    return daysLeft < 2 || room <= 0 ? 0 : room ~/ (daysLeft - 1);
  }

  /// Sisa jatah hari ini; minus bila sudah lewat.
  int get todayLeft => todayQuota - spentToday;

  /// Tagihan, cicilan, dan utang yang masih harus dibayar sampai akhir
  /// periode; sudah dikurangkan dari [safePerDay].
  final int reserved;

  /// Uang yang disisihkan untuk target tabungan dan pokok pinjaman periode
  /// ini; minus bila lebih banyak yang ditarik atau dipinjam.
  final int setAside;
  final int spent,
      income,
      prevSpentToDate,
      projected,
      dailyAvg,
      safePerDay,
      daysLeft,
      topAmount;
  final String? topCategoryId;

  /// Pengeluaran sampai hari ini, tanpa catatan bertanggal nanti.
  final int spentToDate;

  /// Perubahan pengeluaran dibanding periode lalu pada titik hari yang sama (null bila periode lalu kosong).
  double? get changePct => prevSpentToDate <= 0
      ? null
      : (spentToDate - prevSpentToDate) / prevSpentToDate;
  int get net => income - spent;
}

/// Ringkasan cerdas untuk periode berjalan:
/// proyeksi akhir periode, rata-rata harian, batas aman per hari, dan kategori terbesar.
/// [reserved] = kewajiban yang belum dibayar sampai akhir periode; [loanDue] =
/// bagiannya yang berupa pokok pinjaman, yang bukan belanja.
/// [setAside] = uang yang disisihkan untuk target tabungan dan pinjaman. [paidAhead] = id
/// catatan yang uangnya sudah disisihkan lebih dulu (iuran arisan).
/// [budget] bila diisi dipakai sebagai acuan batas aman; tanpa itu dipakai pemasukan periode ini.
MonthInsight monthInsight(
  Iterable<Txn> txns,
  DateRange cur,
  DateRange prev,
  DateTime now, {
  int? budget,
  int reserved = 0,
  int loanDue = 0,
  int setAside = 0,
  Set<String> paidAhead = const {},
}) {
  final today = DateTime(now.year, now.month, now.day);
  final elapsed = daysBetween(cur.start, today) + 1;
  final total = daysBetween(cur.start, cur.end) + 1;
  final daysLeft = (total - elapsed + 1).clamp(1, total);
  final inCur = [
    for (final t in txns)
      if (cur.contains(t.occurredAt)) t,
  ];
  final spent = sumKind(inCur, TxKind.expense);
  final income = sumKind(inCur, TxKind.income);
  final prevCut = DateTime(
    prev.start.year,
    prev.start.month,
    prev.start.day + elapsed - 1,
    23,
    59,
    59,
  );
  final prevSpent = sumKind(
    txns.where(
      (t) => prev.contains(t.occurredAt) && !t.occurredAt.isAfter(prevCut),
    ),
    TxKind.expense,
  );
  final per = byCategory(inCur, TxKind.expense)..remove(null);
  final top = per.entries.fold<MapEntry<String?, int>?>(
    null,
    (a, e) => a == null || e.value > a.value ? e : a,
  );
  // Catatan bertanggal nanti sudah masuk [spent], tetapi bukan kebiasaan
  // harian: rata-rata dan perbandingannya dihitung dari yang sudah terjadi.
  final sofar = sumKind(
    inCur.where((t) => !dayOf(t.occurredAt).isAfter(today)),
    TxKind.expense,
  );
  final dailyAvg = (sofar / elapsed.clamp(1, total)).round();
  final cap = budget ?? income;
  final room = cap - spent - reserved - setAside;
  final safe = room <= 0 ? 0 : (room / daysLeft).floor();
  // Tagihan dan cicilan yang dibayar hari ini bukan belanja harian: kemarin
  // uangnya sudah disisihkan, jadi jatah hari ini tidak ikut termakan.
  bool daily(Txn t) =>
      t.recurringId == null &&
      t.extra['debt_id'] == null &&
      !paidAhead.contains(t.id);
  final spentToday = sumKind(
    inCur.where((t) => dayOf(t.occurredAt) == today && daily(t)),
    TxKind.expense,
  );
  // Yang diteruskan sampai akhir periode hanya belanja harian. Sewa yang
  // dibayar tanggal 1 tidak terulang tiap hari, sedangkan tagihan yang belum
  // dibayar pasti keluar.
  final habit = sumKind(
    inCur.where((t) => !dayOf(t.occurredAt).isAfter(today) && daily(t)),
    TxKind.expense,
  );
  final morning = room + spentToday;
  return MonthInsight(
    cap: cap,
    spentToday: spentToday,
    todayQuota: morning <= 0 ? 0 : morning ~/ daysLeft,
    spent: spent,
    income: income,
    prevSpentToDate: prevSpent,
    projected:
        (habit / elapsed.clamp(1, total) * total).round() +
        spent -
        habit +
        reserved -
        loanDue,
    spentToDate: sofar,
    dailyAvg: dailyAvg,
    safePerDay: safe,
    daysLeft: daysLeft,
    topCategoryId: top?.key,
    topAmount: top?.value ?? 0,
    reserved: reserved,
    setAside: setAside,
  );
}

// ---------- langganan & tagihan

/// Biaya aturan berulang bila disetarakan per bulan. Yang dijeda atau sudah
/// selesai tidak membebani lagi.
int monthlyCost(RecurringRule r) => !r.active ? 0 : ratePerMonth(r);

/// Biaya setahun, dihitung langsung (bukan biaya per bulan dikali 12) supaya
/// tagihan tahunan Rp100.000 tetap Rp100.000, bukan Rp99.996.
int yearlyCost(RecurringRule r) => !r.active
    ? 0
    : switch (r.frequency) {
        Frequency.day => (r.amount * 365 / r.every).round(),
        Frequency.week => (r.amount * 52 / r.every).round(),
        Frequency.month => (r.amount * 12 / r.every).round(),
        Frequency.year => (r.amount / r.every).round(),
      };

int ratePerMonth(RecurringRule r) => switch (r.frequency) {
  Frequency.day => (r.amount * 365 / 12 / r.every).round(),
  Frequency.week => (r.amount * 52 / 12 / r.every).round(),
  Frequency.month => (r.amount / r.every).round(),
  Frequency.year => (r.amount / 12 / r.every).round(),
};

class Upcoming {
  Upcoming(this.rule, this.date);
  final RecurringRule rule;
  final DateTime date;
}

/// Jadwal tagihan/langganan dalam [days] hari ke depan, urut tanggal. Tagihan
/// yang jumlahnya ditanya dulu ikut walau tanggalnya lewat, karena belum
/// tercatat.
List<Upcoming> upcomingBills(
  Iterable<RecurringRule> rules,
  DateTime now, {
  int days = 30,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final until = DateTime(now.year, now.month, now.day + days);
  final out = <Upcoming>[];
  for (final r in rules.where(
    (r) => !r.deleted && r.kind == TxKind.expense && r.active,
  )) {
    // Hanya tanggalnya: jam di nextDate membuat tagihan di hari terakhir
    // terlewat.
    var d = dayOf(r.nextDate);
    final last = r.until;
    var guard = 0;
    while (!d.isAfter(until) &&
        (last == null || !dayOf(d).isAfter(last)) &&
        guard < 400) {
      if (r.ask || !d.isBefore(today)) out.add(Upcoming(r, d));
      d = advance(d, r.frequency, anchorDay: r.anchorDay, every: r.every);
      guard++;
    }
  }
  out.sort((a, b) => a.date.compareTo(b.date));
  return out;
}

// ---------- target tabungan

/// Setoran per bulan yang dibutuhkan agar target tercapai tepat waktu (null bila tanpa tenggat/sudah tercapai).
int? goalMonthlyNeed(Goal g, DateTime now) {
  if (g.deadline == null || g.done) return null;
  final months =
      (g.deadline!.year - now.year) * 12 +
      g.deadline!.month -
      now.month +
      (g.deadline!.day >= now.day ? 1 : 0);
  return ((g.target - g.saved) / months.clamp(1, 1200)).ceil();
}

/// Sisa utang/piutang [d] pada akhir hari [at]. Cicilan yang diisi "sudah
/// dibayar sekian kali" tidak punya tanggal; untuk hari yang sudah lewat
/// sebelum [now], bayarnya dianggap tiap jatuh tempo.
int debtLeftAt(Debt d, DateTime at, {DateTime? now}) {
  if (dayOf(d.startDate).isAfter(at)) return 0;
  var later = 0, dated = 0;
  for (final p in d.payments) {
    dated += p.amount;
    if (dayOf(p.at).isAfter(at)) later += p.amount;
  }
  final undated = d.paid - dated;
  if (undated > 0 &&
      d.isInstallment &&
      dayOf(at).isBefore(dayOf(now ?? DateTime.now()))) {
    var n = 0;
    while (n < d.tenor && !installmentDate(d, n + 1).isAfter(at)) {
      n++;
    }
    later += max(0, undated - n * d.installment);
  }
  return (d.amount - d.paid + later).clamp(0, d.amount);
}

/// Sisa pokok cicilan pada [at], tanpa bunga yang belum jatuh tempo. Tanpa
/// isian pokok pinjaman hasilnya sama dengan [debtLeftAt].
int principalLeftAt(Debt d, DateTime at, {DateTime? now}) {
  final left = debtLeftAt(d, at, now: now);
  final p = d.principal;
  if (!d.isInstallment || p <= 0 || p >= d.amount || left <= 0) return left;
  final k = (d.amount - left) / d.installment;
  final i = effectiveRateOf(p, d.installment, d.tenor) / 1200;
  if (i <= 0) return min(left, p);
  final g = pow(1 + i, k);
  return (p * g - d.installment * (g - 1) / i).round().clamp(0, left);
}

/// Utang yang harus dibayar bila dilunasi pada [now]: untuk cicilan berbunga
/// yang pokoknya diisi, sisa pokoknya; selain itu sisa utangnya.
int owedNow(Debt d, DateTime now) =>
    d.isInstallment && d.principal > 0 && d.principal < d.amount
    ? principalLeftAt(d, dayOf(now), now: now)
    : d.remaining;

/// Sisa utang dan sisa piutang yang belum lunas.
/// Utang cicilan dihitung sisa pokoknya, tanpa bunga yang belum jatuh tempo.
({int owe, int lent}) openDebtTotals(Iterable<Debt> debts, {DateTime? now}) {
  var owe = 0, lent = 0;
  final at = now ?? DateTime.now();
  for (final d in debts) {
    if (d.settled) continue;
    d.kind == DebtKind.lend ? lent += d.remaining : owe += owedNow(d, at);
  }
  return (owe: owe, lent: lent);
}

/// Total uang yang dimiliki dan total utang dari daftar saldo akun. Yang
/// dilihat tandanya, bukan jenis akunnya: dompet minus adalah utang, kartu
/// kredit lebih bayar adalah uang.
({int assets, int debts}) netWorthParts(Iterable<int> balances) {
  var assets = 0, debts = 0;
  for (final v in balances) {
    v >= 0 ? assets += v : debts -= v;
  }
  return (assets: assets, debts: debts);
}
