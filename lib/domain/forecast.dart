/// Proyeksi saldo: perkiraan uang yang bisa dipakai (tunai, bank, e-wallet)
/// beberapa minggu ke depan dari gaji/tagihan berulang, cicilan, utang,
/// tagihan kartu, dan rata-rata belanja harian.
library;

import '../data/models.dart';
import 'arisan.dart' show ArisanDue;
import 'calc.dart';
import 'credit_card.dart';
import 'vehicle.dart';

class ForecastEvent {
  const ForecastEvent(this.date, this.label, this.amount, {this.categoryId});
  final DateTime date;
  final String label;

  /// Positif = uang masuk, negatif = uang keluar.
  final int amount;
  final String? categoryId;
}

class Forecast {
  const Forecast({
    required this.start,
    required this.days,
    required this.balances,
    required this.events,
    required this.dailySpend,
    required this.hasIncome,
  });

  /// Saldo hari ini.
  final int start;

  /// Tanggal dan perkiraan saldo di akhir tanggal itu; yang pertama hari ini.
  final List<DateTime> days;
  final List<int> balances;
  final List<ForecastEvent> events;

  /// Rata-rata belanja harian yang ikut dihitung (0 = tidak dihitung).
  final int dailySpend;

  /// Ada pemasukan terjadwal di rentang ini.
  final bool hasIncome;

  int get end => balances.last;
  int get lowestIndex {
    var k = 0;
    for (var i = 1; i < balances.length; i++) {
      if (balances[i] < balances[k]) k = i;
    }
    return k;
  }

  int get lowest => balances[lowestIndex];
  DateTime get lowestDay => days[lowestIndex];

  /// Hari pertama saldo diperkirakan minus (null = aman).
  DateTime? get shortDay {
    final i = balances.indexWhere((b) => b < 0);
    return i < 0 ? null : days[i];
  }
}

/// Akun yang uangnya bisa langsung dipakai.
bool isLiquid(Account a) =>
    a.type == AccountType.asset && a.kind != 'investment';

/// Rata-rata belanja harian [window] hari terakhir, tanpa tagihan berulang,
/// pembayaran utang, dan catatan [skip] seperti iuran arisan (semuanya sudah
/// dihitung per tanggal). Hari dengan
/// belanja luar biasa besar dibatasi supaya satu pembelian besar tidak
/// membuat proyeksi terlalu suram.
int typicalDailySpend(
  Iterable<Txn> txns,
  DateTime now,
  Set<String> accountIds, {
  int window = 60,
  Set<String> skip = const {},
}) {
  final today = DateTime.utc(now.year, now.month, now.day);
  final per = List.filled(window, 0);
  // Yang jauh lebih lama hanya menandakan datanya sudah cukup panjang.
  final long = DateTime(now.year, now.month, now.day - window - 2);
  var oldest = 0;
  for (final t in txns) {
    if (t.deleted || t.kind == TxKind.transfer) continue;
    final d = t.occurredAt;
    if (d.isBefore(long)) {
      oldest = window + 1;
      continue;
    }
    final ago = today.difference(DateTime.utc(d.year, d.month, d.day)).inDays;
    if (ago < 1) continue;
    if (ago > oldest) oldest = ago;
    if (ago > window ||
        t.kind != TxKind.expense ||
        !accountIds.contains(t.accountId) ||
        t.recurringId != null ||
        skip.contains(t.id) ||
        t.loan ||
        t.extra['debt_id'] != null) {
      continue;
    }
    per[ago - 1] += t.amount;
  }
  final n = oldest < window ? oldest : window;
  if (n < 7) return 0; // data belum cukup untuk menebak kebiasaan
  final used = per.sublist(0, n)..sort();
  final cap = used[((n - 1) * .9).floor()];
  return used.fold(0, (a, v) => a + (v > cap ? cap : v)) ~/ n;
}

Forecast forecastBalance({
  required Iterable<Account> accounts,
  required List<Txn> txns,
  required Iterable<RecurringRule> rules,
  required Iterable<Debt> debts,
  required DateTime now,
  required String Function(String? categoryId) categoryName,
  int days = 30,
  bool withDaily = true,
  Iterable<ArisanDue> arisans = const [],
  Set<String> arisanPayments = const {},
  Iterable<ForecastEvent> salaries = const [],
}) {
  final today = DateTime(now.year, now.month, now.day);
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  final until = DateTime(now.year, now.month, now.day + days);
  final liquid = accounts.where(isLiquid).toList();
  final ids = {for (final a in liquid) a.id};
  final cards = {
    for (final a in accounts)
      if (a.type == AccountType.liability) a.id,
  };
  final events = <ForecastEvent>[...salaries];

  // Bayar kartu yang dijadwalkan: mengurangi tagihan kartunya di bawah supaya
  // tidak dikurangkan dua kali.
  final toCard = <String, List<Txn>>{};
  var start = liquid.fold(0, (s, a) => s + a.initialBalance);
  for (final t in txns) {
    if (t.deleted) continue;
    var d = 0;
    if (ids.contains(t.accountId)) {
      d += t.kind == TxKind.income ? t.amount : -t.amount;
    }
    if (t.kind == TxKind.transfer && ids.contains(t.toAccountId)) d += t.amount;
    if (d == 0) continue;
    if (t.occurredAt.isBefore(tomorrow)) {
      start += d;
    } else {
      if (t.kind == TxKind.transfer && cards.contains(t.toAccountId)) {
        (toCard[t.toAccountId!] ??= []).add(t);
      }
      // Catatan bertanggal nanti: baru memengaruhi saldo pada harinya.
      events.add(
        ForecastEvent(
          dayOf(t.occurredAt),
          t.memo.isNotEmpty ? t.memo : categoryName(t.categoryId),
          d,
          categoryId: t.categoryId,
        ),
      );
    }
  }

  for (final r in rules) {
    if (r.deleted || !r.active) continue;
    // Transfer hanya terasa bila keluar atau masuk dompet harian. Pembayaran
    // kartu sudah dihitung dari tagihannya di bawah.
    final move = r.kind == TxKind.transfer;
    final into = ids.contains(r.toAccountId);
    if (move &&
        (into == ids.contains(r.accountId) || cards.contains(r.toAccountId))) {
      continue;
    }
    // Dibayar dengan kartu kredit/paylater: masuk lewat tagihan kartunya.
    if (!move && r.accountId != null && !ids.contains(r.accountId)) continue;
    var d = dayOf(r.nextDate);
    final last = r.until;
    for (var guard = 0; !d.isAfter(until) && guard < 400; guard++) {
      if (last != null && d.isAfter(last)) break;
      if (d.isAfter(today) || r.ask) {
        events.add(
          ForecastEvent(
            // Yang belum diisi jumlahnya dianggap dibayar besok.
            d.isAfter(today) ? d : tomorrow,
            r.memo.isNotEmpty
                ? r.memo
                : move
                ? 'Transfer rutin'
                : categoryName(r.categoryId),
            r.kind == TxKind.income || (move && into) ? r.amount : -r.amount,
            categoryId: r.categoryId,
          ),
        );
      }
      d = advance(d, r.frequency, anchorDay: r.anchorDay, every: r.every);
    }
  }

  for (final d in debts) {
    if (d.deleted || d.settled || d.kind != DebtKind.owe) continue;
    if (d.isInstallment) {
      for (final (:n, date: due, :pay) in installmentsLeft(d)) {
        if (due.isAfter(until)) break;
        events.add(
          ForecastEvent(
            // Yang sudah lewat dianggap dibayar besok.
            due.isAfter(today) ? due : tomorrow,
            'Cicilan ${d.person} ke-$n',
            -pay,
          ),
        );
      }
    } else if (d.due != null && !d.due!.isAfter(until)) {
      events.add(
        ForecastEvent(
          d.due!.isAfter(today) ? d.due! : tomorrow,
          'Utang ke ${d.person}',
          -d.remaining,
        ),
      );
    }
  }

  // Hanya yang sudah dicetak: belanja setelahnya masuk tagihan berikutnya.
  final used = <String, int>{};
  for (final c in cardBills(accounts, txns, now)) {
    if (c.due.isAfter(until)) continue;
    var amount = c.amount;
    for (final t in toCard[c.account.id] ?? const <Txn>[]) {
      if (amount <= 0) break;
      if (dayOf(t.occurredAt).isAfter(c.due)) continue;
      final left = t.amount - (used[t.id] ?? 0);
      final take = left < amount ? left : amount;
      if (take <= 0) continue;
      used[t.id] = (used[t.id] ?? 0) + take;
      amount -= take;
    }
    if (amount <= 0) continue;
    events.add(
      ForecastEvent(
        c.due.isAfter(today) ? c.due : tomorrow,
        'Tagihan ${c.account.name}',
        -amount,
      ),
    );
  }

  for (final x in arisans) {
    if (x.date.isAfter(until)) continue;
    events.add(
      ForecastEvent(
        x.date.isAfter(today) ? x.date : tomorrow,
        'Arisan ${x.arisan.name} putaran ${x.round + 1}',
        -x.arisan.amount,
      ),
    );
  }

  events.sort((a, b) => a.date.compareTo(b.date));
  final daily = withDaily
      ? typicalDailySpend(txns, now, ids, skip: arisanPayments)
      : 0;
  final dates = <DateTime>[today];
  final bal = <int>[start];
  var cur = start, k = 0;
  for (var i = 1; i <= days; i++) {
    final d = DateTime(now.year, now.month, now.day + i);
    cur -= daily;
    while (k < events.length && !events[k].date.isAfter(d)) {
      cur += events[k++].amount;
    }
    dates.add(d);
    bal.add(cur);
  }
  return Forecast(
    start: start,
    days: dates,
    balances: bal,
    events: [
      for (final e in events)
        if (!e.date.isAfter(until)) e,
    ],
    dailySpend: daily,
    hasIncome: events.any((e) => e.amount > 0 && !e.date.isAfter(until)),
  );
}

/// Satu pengandaian: beli sesuatu, tagihan baru, atau pemasukan tambahan.
class WhatIf {
  const WhatIf(this.label, this.amount, this.date, {this.monthly = false});
  final String label;

  /// Positif = uang masuk, negatif = uang keluar.
  final int amount;
  final DateTime date;
  final bool monthly;
}

/// Perkiraan [f] bila semua [ideas] terjadi dan belanja harian dikurangi
/// [cut] persen. Tidak menyimpan apa pun.
Forecast tryWhatIf(Forecast f, List<WhatIf> ideas, {int cut = 0}) {
  final today = f.days.first, last = f.days.last;
  final extra = <ForecastEvent>[];
  for (final x in ideas) {
    // Yang dipilih hari ini atau sudah lewat dianggap terjadi besok.
    var d = dayOf(x.date);
    if (!d.isAfter(today)) d = DateTime(today.year, today.month, today.day + 1);
    final anchor = d.day;
    while (!d.isAfter(last)) {
      extra.add(ForecastEvent(d, x.label, x.amount));
      if (!x.monthly) break;
      d = advance(d, Frequency.month, anchorDay: anchor);
    }
  }
  final saved = f.dailySpend * cut ~/ 100;
  final balances = [
    for (final (i, d) in f.days.indexed)
      f.balances[i] +
          saved * i +
          extra
              .where((e) => !e.date.isAfter(d))
              .fold<int>(0, (a, e) => a + e.amount),
  ];
  return Forecast(
    start: f.start,
    days: f.days,
    balances: balances,
    events: [...f.events, ...extra]..sort((a, b) => a.date.compareTo(b.date)),
    dailySpend: f.dailySpend - saved,
    hasIncome: f.hasIncome || extra.any((e) => e.amount > 0),
  );
}
