/// Pantau langganan: total tagihan rutin dan yang belum dicatat sebagai rutin.
library;

import '../data/models.dart';
import 'calc.dart';

/// Pengeluaran yang berulang teratur tapi belum jadi transaksi berulang.
class FoundSubscription {
  FoundSubscription(this.key, this.last, this.previous, this.yearly);

  /// Nama yang sudah dirapikan, dipakai untuk "abaikan".
  final String key;
  final Txn last;

  /// Nominal pembayaran sebelumnya.
  final int previous;
  final bool yearly;
  int get rise => last.amount - previous;
  int get monthly => yearly ? (last.amount / 12).round() : last.amount;
}

final _noise = RegExp(
  r'#\S+|\b(jan(uari)?|feb(ruari)?|mar(et)?|apr(il)?|mei|jun[i]?|jul[i]?|agu(stus)?|ags|sep(tember)?|okt(ober)?|nov(ember)?|des(ember)?)\b|\d+|[^\p{L}\s]',
  caseSensitive: false,
  unicode: true,
);

/// "Netflix Des 2026" dan "netflix nov" dianggap langganan yang sama.
String subKey(String memo) => memo
    .toLowerCase()
    .replaceAll(_noise, ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Mencari pembayaran yang jaraknya sebulan (tiga kali berturut-turut) atau
/// setahun (dua kali) dengan nominal yang mirip dan masih berjalan.
List<FoundSubscription> findSubscriptions(
  Iterable<Txn> txns,
  Iterable<RecurringRule> rules,
  DateTime now, {
  Set<String> ignored = const {},
}) {
  final known = {for (final r in rules) subKey(r.memo)}..remove('');
  final groups = <String, List<Txn>>{};
  for (final t in txns) {
    if (t.kind != TxKind.expense || !t.personal || t.deleted) continue;
    if (t.recurringId != null || t.invoiceId != null) continue;
    if (t.eventId != null || t.extra['debt_id'] != null) continue;
    if (t.occurredAt.isAfter(now)) continue;
    final k = subKey(t.memo);
    if (k.isEmpty || known.contains(k) || ignored.contains(k)) continue;
    (groups[k] ??= []).add(t);
  }
  final out = <FoundSubscription>[];
  for (final e in groups.entries) {
    final l = e.value..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    if (l.length < 2) continue;
    int gap(int i) => daysBetween(l[i + 1].occurredAt, l[i].occurredAt);
    bool alike(int n) {
      final v = [for (final t in l.take(n)) t.amount]..sort();
      return v.first > 0 && v.last <= v.first * 1.3;
    }

    final age = daysBetween(l.first.occurredAt, now);
    bool monthGap(int g) => g >= 25 && g <= 36;
    if (l.length >= 3 &&
        monthGap(gap(0)) &&
        monthGap(gap(1)) &&
        age <= 40 &&
        alike(3)) {
      out.add(FoundSubscription(e.key, l[0], l[1].amount, false));
    } else if (gap(0) >= 350 && gap(0) <= 380 && age <= 380 && alike(2)) {
      out.add(FoundSubscription(e.key, l[0], l[1].amount, true));
    }
  }
  return out..sort((a, b) => b.monthly.compareTo(a.monthly));
}

int daysBetween(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// Aturan berulang dari langganan yang ditemukan. Jadwalnya selalu di depan,
/// supaya bulan yang sudah dicatat sendiri tidak tercatat dua kali.
RecurringRule ruleFrom(FoundSubscription s, String id, DateTime now) {
  final t = s.last;
  final f = s.yearly ? Frequency.year : Frequency.month;
  final from = dayOf(t.occurredAt);
  var next = advance(from, f);
  while (!next.isAfter(dayOf(now))) {
    next = advance(next, f, anchorDay: from.day);
  }
  return RecurringRule(
    id: id,
    bookId: t.bookId,
    amount: t.amount,
    categoryId: t.categoryId,
    accountId: t.accountId,
    frequency: f,
    nextDate: next,
    anchorDay: from.day,
    memo: t.memo,
  );
}
