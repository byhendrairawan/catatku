/// Logika murni (tanpa UI) supaya mudah dites.
library;

import '../data/models.dart';

enum PeriodType { day, week, month, year }

class DateRange {
  const DateRange(this.start, this.end);
  final DateTime start; // tanggal, inklusif
  final DateTime end; // tanggal, inklusif
  bool contains(DateTime t) {
    final d = DateTime(t.year, t.month, t.day);
    return !d.isBefore(start) && !d.isAfter(end);
  }

  List<DateTime> get days {
    final out = <DateTime>[];
    for (var d = start; !d.isAfter(end); d = DateTime(d.year, d.month, d.day + 1)) {
      out.add(d);
    }
    return out;
  }

  @override
  bool operator ==(Object other) => other is DateRange && other.start == start && other.end == end;
  @override
  int get hashCode => Object.hash(start, end);
  @override
  String toString() => '${ymd(start)}..${ymd(end)}';
}

/// Rentang periode yang memuat [now], digeser [offset] periode.
/// [monthStart] = tanggal awal bulan keuangan (1..28), [weekStart] = 1 (Senin) .. 7 (Minggu).
DateRange periodRange(PeriodType type, int offset, DateTime now, {int monthStart = 1, int weekStart = DateTime.monday}) {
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
      return DateRange(DateTime(t.year + offset, 1, 1), DateTime(t.year + offset, 12, 31));
  }
}

DateRange cycleRange(Budget b, DateTime now, {int monthStart = 1, int weekStart = DateTime.monday}) {
  if (b.cycle == Cycle.custom) {
    return DateRange(b.startDate ?? now, b.endDate ?? now);
  }
  final type = {Cycle.day: PeriodType.day, Cycle.week: PeriodType.week, Cycle.month: PeriodType.month, Cycle.year: PeriodType.year}[b.cycle]!;
  return periodRange(type, 0, now, monthStart: monthStart, weekStart: weekStart);
}

/// Menghitung ekspresi keypad, mis. "12000+3500×2". Perkalian/pembagian didahulukan.
/// Hasil dibulatkan ke bilangan bulat; ekspresi tidak valid menghasilkan 0.
int evalExpression(String s) {
  final tokens = RegExp(r'\d+(?:\.\d+)?|[+\-×÷*/]').allMatches(s).map((m) => m.group(0)!).toList();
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
  return terms.fold<double>(0, (a, b) => a + b).round();
}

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

int sumKind(Iterable<Txn> txns, TxKind kind) => txns.where((t) => !t.deleted && t.kind == kind).fold(0, (s, t) => s + t.amount);

class BudgetUsage {
  BudgetUsage(this.range, this.spent, this.items);
  final DateRange range;
  final int spent;
  final Map<String, int> items; // categoryId -> terpakai
  double ratio(int limit) => limit <= 0 ? 0 : spent / limit;
}

BudgetUsage budgetUsage(Budget b, Iterable<Txn> txns, DateTime now, {int monthStart = 1, int weekStart = DateTime.monday}) {
  final r = cycleRange(b, now, monthStart: monthStart, weekStart: weekStart);
  final ids = b.items.map((e) => e.categoryId).toSet();
  var spent = 0;
  final per = <String, int>{for (final id in ids) id: 0};
  for (final t in txns) {
    if (t.deleted || t.kind != TxKind.expense || !r.contains(t.occurredAt)) continue;
    if (b.bookId != null && t.bookId != b.bookId) continue;
    if (ids.isEmpty || ids.contains(t.categoryId)) spent += t.amount;
    if (t.categoryId != null && per.containsKey(t.categoryId)) per[t.categoryId!] = per[t.categoryId!]! + t.amount;
  }
  return BudgetUsage(r, spent, per);
}

DateTime advance(DateTime d, Frequency f, {int? anchorDay}) => switch (f) {
      Frequency.day => DateTime(d.year, d.month, d.day + 1),
      Frequency.week => DateTime(d.year, d.month, d.day + 7),
      Frequency.month => _addMonths(d, 1, anchorDay ?? d.day),
      Frequency.year => _addMonths(d, 12, anchorDay ?? d.day),
    };

DateTime _addMonths(DateTime d, int n, int day) {
  final first = DateTime(d.year, d.month + n, 1);
  final last = DateTime(first.year, first.month + 1, 0).day;
  return DateTime(first.year, first.month, day > last ? last : day);
}

/// Membuat transaksi yang jatuh tempo dari aturan berulang dan memajukan next_date.
List<Txn> dueRecurring(RecurringRule r, DateTime today, String Function() newId) {
  final out = <Txn>[];
  final limit = DateTime(today.year, today.month, today.day);
  var guard = 0;
  while (!r.nextDate.isAfter(limit) && guard < 400) {
    out.add(Txn(
      id: newId(), bookId: r.bookId, kind: r.kind, amount: r.amount, categoryId: r.categoryId, accountId: r.accountId,
      occurredAt: DateTime(r.nextDate.year, r.nextDate.month, r.nextDate.day, 8), memo: r.memo, recurringId: r.id, dirty: true,
    ));
    r.nextDate = advance(r.nextDate, r.frequency, anchorDay: r.anchorDay);
    guard++;
  }
  return out;
}

String csvEscape(Object? v) {
  final s = '${v ?? ''}';
  return RegExp(r'[",\n;]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
}

/// Gabungkan baris dari server ke data lokal: menang yang paling baru;
/// perubahan lokal yang belum terkirim (dirty) dan lebih baru tetap dipertahankan.
bool shouldAcceptRemote(Entity? local, DateTime remoteUpdatedAt) {
  if (local == null) return true;
  if (!local.dirty) return true;
  return remoteUpdatedAt.isAfter(local.updatedAt);
}
