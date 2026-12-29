/// Tagihan kartu kredit dan paylater: pemakaian, tanggal cetak, jatuh tempo.
library;

import 'dart:math' show min;

import '../data/models.dart';
import 'calc.dart';

class CreditInfo {
  CreditInfo({
    required this.used,
    required this.limit,
    this.nextStatement,
    this.nextDue,
  });
  final int used;
  final int limit;
  final DateTime? nextStatement;
  final DateTime? nextDue;
  int get available => (limit - used).clamp(0, limit);
  double get ratio => limit <= 0 ? 0 : used / limit;
}

DateTime _nextDay(DateTime today, int day) {
  DateTime at(int y, int m) {
    final last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, day > last ? last : day);
  }

  final thisMonth = at(today.year, today.month);
  return thisMonth.isBefore(today)
      ? at(today.year, today.month + 1)
      : thisMonth;
}

/// [balance] = saldo yang sudah dihitung; tanpa itu dijumlah dari [txns].
CreditInfo creditInfo(
  Account a,
  Iterable<Txn> txns,
  DateTime now, {
  int? balance,
}) {
  final bal = balance ?? accountBalance(a, txns);
  final today = DateTime(now.year, now.month, now.day);
  return CreditInfo(
    used: bal < 0 ? -bal : 0,
    limit: a.creditLimit,
    nextStatement: a.statementDay > 0 ? _nextDay(today, a.statementDay) : null,
    nextDue: a.dueDay > 0 ? _nextDay(today, a.dueDay) : null,
  );
}

/// Tagihan kartu kredit atau paylater yang belum dibayar.
class CardBill {
  const CardBill(this.account, this.due, this.amount);
  final Account account;
  final DateTime due;
  final int amount;
}

/// Tagihan cetakan lalu yang sudah lewat tempo sebelum [next] dan belum
/// dibayar sama sekali. Yang sudah dibayar sebagian sisanya masuk tagihan
/// berikutnya, seperti di kartu aslinya. Saldo awal tidak dihitung karena
/// tanggalnya tidak diketahui.
CardBill? _lateBill(
  Account a,
  Iterable<Txn> txns,
  DateTime next,
  DateTime today,
) {
  if (a.statementDay <= 0) return null;
  DateTime at(DateTime m, int day) {
    final last = DateTime(m.year, m.month + 1, 0).day;
    return DateTime(m.year, m.month, day > last ? last : day);
  }

  final due = at(DateTime(next.year, next.month - 1), a.dueDay);
  if (!due.isBefore(today)) return null;
  var printed = at(due, a.statementDay);
  if (!printed.isBefore(due)) {
    printed = at(DateTime(due.year, due.month - 1), a.statementDay);
  }
  var charged = 0, owed = -a.initialBalance;
  for (final t in txns) {
    if (t.deleted) continue;
    final day = dayOf(t.occurredAt);
    if (day.isAfter(today)) continue;
    final paid =
        t.accountId == a.id && t.kind == TxKind.income ||
        t.kind == TxKind.transfer && t.toAccountId == a.id;
    if (paid) {
      if (day.isAfter(printed)) return null;
      owed -= t.amount;
    } else if (t.accountId == a.id && !day.isAfter(printed)) {
      owed += t.amount;
      charged += t.amount;
    }
  }
  final amount = min(owed, charged);
  return amount > 0 ? CardBill(a, due, amount) : null;
}

/// Tagihan kartu yang jatuh tempo berikutnya. Bila tanggal cetaknya diisi,
/// yang ditagih adalah pemakaian sampai cetak terakhir dikurangi pembayaran
/// sesudahnya; belanja setelah cetak masuk tagihan bulan depan. Yang sudah
/// lunas tidak ikut.
List<CardBill> cardBills(
  Iterable<Account> accounts,
  Iterable<Txn> txns,
  DateTime now,
) {
  final today = dayOf(now);
  final out = <CardBill>[];
  for (final a in accounts) {
    if (a.deleted || a.type != AccountType.liability || a.dueDay <= 0) continue;
    final due = _nextDay(today, a.dueDay);
    final late = _lateBill(a, txns, due, today);
    if (late != null) out.add(late);
    // Cetak terakhir sebelum jatuh tempo itu.
    DateTime? printed;
    if (a.statementDay > 0) {
      for (var i = 0; i < 2 && printed == null; i++) {
        final last = DateTime(due.year, due.month - i + 1, 0).day;
        final d = DateTime(
          due.year,
          due.month - i,
          a.statementDay > last ? last : a.statementDay,
        );
        if (d.isBefore(due)) printed = d;
      }
    }
    // Belum dicetak: pemakaian sampai sekarang.
    final until = printed == null || printed.isAfter(today) ? today : printed;
    var owed = -a.initialBalance;
    for (final t in txns) {
      if (t.deleted) continue;
      final day = dayOf(t.occurredAt);
      if (day.isAfter(today)) continue;
      final later = day.isAfter(until);
      if (t.accountId == a.id) {
        if (t.kind == TxKind.income) {
          owed -= t.amount;
        } else if (!later) {
          owed += t.amount;
        }
      }
      if (t.kind == TxKind.transfer && t.toAccountId == a.id) owed -= t.amount;
    }
    // Yang menunggak sudah ditagih sendiri.
    owed -= late?.amount ?? 0;
    if (owed > 0) out.add(CardBill(a, due, owed));
  }
  return out..sort((a, b) => a.due.compareTo(b.due));
}
