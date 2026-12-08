/// Catatan yang berpasangan. Reimburse: pengeluaran memakai uang sendiri yang nanti diganti kantor.
///
/// Aturannya supaya saldo selalu benar dan tidak ada uang masuk dobel:
/// * Pengeluaran reimburse mengurangi saldo dompet yang dipakai membayar,
///   tetapi tidak dihitung sebagai belanja pribadi.
/// * Saat ditandai "Diganti", tepat satu pemasukan penggantian dicatat ke
///   dompet tujuan. Id-nya diturunkan dari id pengeluaran, jadi menandai dua
///   kali, atau dari dua perangkat sekaligus, tetap menghasilkan satu catatan.
/// * Pengeluaran dan penggantiannya selalu berpasangan: menghapus pengeluaran
///   ikut menghapus penggantiannya; menghapus penggantian mengembalikan
///   pengeluaran ke "menunggu diganti"; jumlah dan buku penggantian mengikuti
///   pengeluarannya saat diubah.
library;

import 'package:uuid/uuid.dart';

import 'models.dart';
import 'repository.dart';

/// Id tetap pemasukan penggantian untuk satu pengeluaran.
String reimburseIncomeId(String expenseId) =>
    const Uuid().v5(Namespace.url.value, 'catatku:reimb:$expenseId');

/// Pemasukan penggantian (yang belum dihapus) untuk pengeluaran [expenseId].
Txn? reimburseIncomeOf(Repository r, String expenseId) =>
    r.allTxns.where((x) => x.reimburseOf == expenseId).firstOrNull;

/// Menandai [t] sudah diganti dan mencatat uang masuknya ke [accountId].
/// Mengembalikan pemasukan penggantian (yang baru atau yang sudah ada).
Future<Txn> settleReimburse(
  Repository r,
  Txn t,
  String? accountId, {
  String? categoryId,
  DateTime? at,
}) async {
  final have = reimburseIncomeOf(r, t.id);
  if (have != null) {
    if (t.reimburse != 2) {
      t.reimburse = 2;
      await r.upsert(t);
    }
    return have;
  }
  t.reimburse = 2;
  final income = Txn(
    id: reimburseIncomeId(t.id),
    bookId: t.bookId,
    kind: TxKind.income,
    amount: t.amount,
    categoryId:
        categoryId ??
        r
            .categoriesOf(TxKind.income)
            .where((c) => c.name.toLowerCase() == 'reimburse')
            .firstOrNull
            ?.id,
    accountId: accountId,
    occurredAt: at ?? DateTime.now(),
    memo:
        'Penggantian: ${t.memo.isEmpty ? (r.category(t.categoryId)?.name ?? 'reimburse') : t.memo}',
  )..reimburseOf = t.id;
  await r.upsertAll([t, income]);
  return income;
}

/// Salinan data (tabel, isi) sebelum diubah, untuk tombol "Batalkan".
typedef TxnSnapshot = List<(String, Json)>;

/// Utang/cicilan yang dibayar oleh transaksi ini (dibuat dari layar utang).
String? debtIdOf(Txn t) => t.extra['debt_id'] as String?;

/// Mengurangi pembayaran utang sebesar [amount] (pembayaran terakhir yang
/// cocok dihapus dari riwayat).
void _unpay(Debt d, int amount) {
  d.paid = (d.paid - amount).clamp(0, 1 << 52);
  final i = d.payments.lastIndexWhere((p) => p.amount == amount);
  if (i >= 0) d.payments.removeAt(i);
}

/// Menghapus [t] beserta pasangannya. Mengembalikan salinan semua catatan
/// yang ikut berubah (sebelum diubah) supaya bisa dikembalikan.
Future<TxnSnapshot> deleteTxnLinked(Repository r, Txn t) async {
  final before = <(String, Json)>[(tTxns, t.toJson())];
  final out = <Entity>[t..deleted = true];
  final income = t.kind == TxKind.expense ? reimburseIncomeOf(r, t.id) : null;
  if (income != null) {
    before.add((tTxns, income.toJson()));
    out.add(income..deleted = true);
  }
  final expense = r.allTxns
      .where((x) => x.id == t.reimburseOf && x.id != t.id)
      .firstOrNull;
  if (expense != null && expense.reimburse == 2) {
    // Penggantiannya dihapus: pengeluaran kembali menunggu diganti.
    before.add((tTxns, expense.toJson()));
    out.add(expense..reimburse = 1);
  }
  final debt = r.debt(debtIdOf(t));
  if (debt != null && !debt.deleted) {
    // Pembayaran utang dihapus: sisa utangnya kembali bertambah.
    before.add((tDebts, debt.toJson()));
    _unpay(debt, t.amount);
    out.add(debt);
  }
  await r.upsertAll(out);
  for (final x in out.whereType<Txn>()) {
    await r.syncInvoicePaid(x.invoiceId);
  }
  return before;
}

/// Mengembalikan data dari [snap] seperti sebelum dihapus.
Future<void> restoreTxns(Repository r, TxnSnapshot snap) async {
  final list = [for (final (tbl, j) in snap) entityFromJson(tbl, j)];
  await r.upsertAll(list);
  for (final x in list.whereType<Txn>()) {
    await r.syncInvoicePaid(x.invoiceId);
  }
}

/// Menyelaraskan pasangan reimburse dan pembayaran utang setelah [t]
/// disimpan dari layar ubah. [before] = isi catatan sebelum diubah.
Future<void> syncReimburseAfterEdit(Repository r, Txn t, {Txn? before}) async {
  final debt = r.debt(debtIdOf(t));
  if (debt != null && !debt.deleted && before != null) {
    final delta = t.amount - before.amount;
    if (delta != 0) {
      debt.paid = (debt.paid + delta).clamp(0, 1 << 52);
      final i = debt.payments.lastIndexWhere((p) => p.amount == before.amount);
      if (i >= 0) {
        debt.payments[i] = GoalDeposit(debt.payments[i].at, t.amount);
      }
      await r.upsert(debt);
    }
  }
  final income = reimburseIncomeOf(r, t.id);
  if (income != null) {
    if (t.kind != TxKind.expense || t.reimburse != 2) {
      // Bukan pengeluaran reimburse lagi: penggantiannya tidak berlaku.
      await r.upsert(income..deleted = true);
      return;
    }
    if (income.amount != t.amount || income.bookId != t.bookId) {
      income
        ..amount = t.amount
        ..bookId = t.bookId;
      await r.upsert(income);
    }
  }
}
