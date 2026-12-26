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

/// Pembayaran di riwayat utang yang berasal dari transaksi sebesar [amount]
/// pada [at]: yang di hari yang sama dulu, lalu yang jumlahnya sama. Cicilan
/// tiap bulan jumlahnya sama, jadi jumlah saja tidak cukup. -1 bila tidak ada.
int _paymentIndex(Debt d, int amount, DateTime at) {
  final day = dayOf(at);
  final i = d.payments.lastIndexWhere(
    (p) => p.amount == amount && dayOf(p.at) == day,
  );
  return i >= 0 ? i : d.payments.lastIndexWhere((p) => p.amount == amount);
}

/// Membatalkan pembayaran utang yang dicatat oleh [t].
void _unpay(Debt d, Txn t) {
  d.paid = (d.paid - t.amount).clamp(0, 1 << 52);
  final i = _paymentIndex(d, t.amount, t.occurredAt);
  if (i >= 0) d.payments.removeAt(i);
}

/// Menghapus [t] beserta pasangannya. Mengembalikan salinan semua catatan
/// yang ikut berubah (sebelum diubah) supaya bisa dikembalikan.
Future<TxnSnapshot> deleteTxnLinked(Repository r, Txn t) =>
    deleteTxnsLinked(r, [t]);

/// Menghapus banyak catatan sekaligus dalam satu penyimpanan, dengan aturan
/// pasangan yang sama seperti [deleteTxnLinked].
Future<TxnSnapshot> deleteTxnsLinked(Repository r, Iterable<Txn> list) async {
  final before = <String, (String, Json)>{};
  final out = <String, Entity>{};
  // Salinan pertama yang disimpan: catatan bisa tersentuh dua kali, mis.
  // pengeluaran dan penggantiannya sama-sama dipilih.
  void touch(String table, Entity e) {
    before.putIfAbsent(e.id, () => (table, e.toJson()));
    out[e.id] = e;
  }

  final incomes = {
    for (final x in r.allTxns)
      if (x.reimburseOf != null) x.reimburseOf!: x,
  };
  for (final t in list) {
    if (t.deleted) continue;
    touch(tTxns, t);
    t.deleted = true;
    final income = t.kind == TxKind.expense ? incomes[t.id] : null;
    if (income != null && !income.deleted) {
      touch(tTxns, income);
      income.deleted = true;
    }
    final of = t.reimburseOf;
    final expense = of == null || of == t.id ? null : r.byId(tTxns, of) as Txn?;
    if (expense != null && !expense.deleted && expense.reimburse == 2) {
      // Penggantiannya dihapus: pengeluaran kembali menunggu diganti.
      touch(tTxns, expense);
      expense.reimburse = 1;
    }
    final inv = r.investment(t.investId);
    final trade = inv?.trades.where((x) => x.id == t.id).firstOrNull;
    if (inv != null && !inv.deleted && trade != null) {
      // Uangnya dihapus: catatan jual/belinya ikut, disimpan di transaksi
      // supaya bisa kembali dari Tempat sampah.
      touch(tInvestments, inv);
      inv.trades.remove(trade);
      t.extra['invest_trade'] = trade.toJson();
    }
    final debt = r.debt(debtIdOf(t));
    if (debt != null && !debt.deleted) {
      // Pembayaran utang dihapus: sisa utangnya kembali bertambah.
      touch(tDebts, debt);
      _unpay(debt, t);
    }
  }
  if (out.isEmpty) return const [];
  await r.upsertAll(out.values);
  await _syncInvoices(r, out.values);
  return before.values.toList();
}

Future<void> _syncInvoices(Repository r, Iterable<Entity> list) async {
  final ids = {for (final x in list.whereType<Txn>()) ?x.invoiceId};
  for (final id in ids) {
    await r.syncInvoicePaid(id);
  }
}

/// Mengubah banyak catatan sekaligus. [change] mengembalikan false bila
/// catatan itu tidak perlu atau tidak bisa diubah. Hasilnya salinan catatan
/// yang berubah, untuk tombol "Batalkan".
Future<TxnSnapshot> editTxns(
  Repository r,
  Iterable<Txn> list,
  bool Function(Txn t) change,
) async {
  final before = <(String, Json)>[];
  final out = <Txn>[];
  for (final t in list) {
    if (t.deleted) continue;
    final old = t.toJson();
    if (!change(t)) continue;
    before.add((tTxns, old));
    out.add(t);
  }
  if (out.isNotEmpty) await r.upsertAll(out);
  return before;
}

/// Pindahkan ke kategori [categoryId]. Transfer, jenis lain, dan catatan
/// split dilewati.
bool setCategory(Txn t, TxKind kind, String categoryId) {
  if (t.kind != kind || t.splits.isNotEmpty || t.categoryId == categoryId) {
    return false;
  }
  t.categoryId = categoryId;
  return true;
}

/// Pindahkan ke dompet [accountId]. Transfer dilewati karena punya dua dompet.
bool setAccount(Txn t, String accountId) {
  if (t.kind == TxKind.transfer || t.accountId == accountId) return false;
  t.accountId = accountId;
  return true;
}

/// Tambahkan [tag] (tanpa #) ke catatan bila belum ada.
bool addTag(Txn t, String tag) {
  if (t.tags.any((x) => x.toLowerCase() == tag.toLowerCase())) return false;
  t.memo = '${t.memo} #$tag'.trim();
  return true;
}

/// Mengembalikan data dari [snap] seperti sebelum dihapus.
Future<void> restoreTxns(Repository r, TxnSnapshot snap) async {
  final list = [for (final (tbl, j) in snap) entityFromJson(tbl, j)];
  await r.upsertAll(list);
  await _syncInvoices(r, list);
}

/// Transaksi yang dihapus dalam [keep] terakhir, terbaru di atas. Setelah
/// itu dibersihkan permanen (lihat [Repository.purgeTombstones]). Data contoh
/// dan uang dari nota atau aset investasi yang ikut dihapus tidak ditampilkan.
List<Txn> trashedTxns(
  Repository r, {
  Duration keep = const Duration(days: 90),
  DateTime? now,
}) {
  final from = (now ?? DateTime.now()).toUtc().subtract(keep);
  return [
    for (final t in r.allOf(tTxns).cast<Txn>())
      if (t.deleted &&
          !t.purged &&
          t.updatedAt.isAfter(from) &&
          t.extra['sample'] != true &&
          (t.invoiceId == null || r.invoice(t.invoiceId)?.deleted == false) &&
          (t.investId == null || r.investment(t.investId)?.deleted == false))
        t,
  ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
}

/// Mengembalikan [t] dari Tempat sampah beserta pasangannya: penggantian
/// reimburse, pembayaran utang, dan status nota kembali seperti semula.
Future<void> restoreFromTrash(Repository r, Txn t) async {
  if (!t.deleted || t.purged) return;
  final out = <Entity>{};
  void revive(Txn x) {
    x.deleted = false;
    // Buku atau dompetnya mungkin sudah dihapus.
    if (r.book(x.bookId)?.deleted != false) x.bookId = r.defaultBookId;
    if (r.account(x.accountId)?.deleted != false) x.accountId = null;
    if (r.account(x.toAccountId)?.deleted != false) x.toAccountId = null;
    out.add(x);
  }

  revive(t);
  if (t.reimburseOf != null) {
    final e = r.byId(tTxns, t.reimburseOf!) as Txn?;
    if (e != null && !e.purged) {
      if (e.deleted) revive(e);
      out.add(e..reimburse = 2);
    }
  } else if (t.kind == TxKind.expense && t.reimburse == 2) {
    final income = r
        .allOf(tTxns)
        .cast<Txn>()
        .where((x) => x.reimburseOf == t.id)
        .firstOrNull;
    if (income == null) {
      t.reimburse = 1; // penggantiannya sudah tidak ada
    } else if (income.deleted) {
      revive(income);
    }
  }
  final inv = r.investment(t.investId);
  final trade = t.extra.remove('invest_trade');
  if (inv != null &&
      !inv.deleted &&
      trade is Map &&
      !inv.trades.any((x) => x.id == t.id)) {
    inv.trades.add(InvestTrade.fromJson(Json.from(trade)));
    out.add(inv);
  }
  final debt = r.debt(debtIdOf(t));
  if (debt != null && !debt.deleted) {
    out.add(
      debt
        ..paid += t.amount
        ..payments.add(GoalDeposit(t.occurredAt, t.amount)),
    );
  }
  await r.upsertAll(out);
  await _syncInvoices(r, out);
}

/// [list] beserta pasangan reimburse-nya yang juga ada di Tempat sampah.
/// Keduanya dikembalikan bersama, jadi dihapus permanen bersama pula.
Set<Txn> withTrashedPair(Repository r, Iterable<Txn> list) {
  final incomes = {
    for (final x in r.allOf(tTxns).cast<Txn>())
      if (x.deleted && x.reimburseOf != null) x.reimburseOf!: x,
  };
  final out = <Txn>{};
  for (final t in list) {
    out.add(t);
    final of = t.reimburseOf;
    if (of != null) {
      final e = r.txn(of);
      if (e != null && e.deleted && !e.purged && e.reimburse == 2) out.add(e);
    } else if (t.reimburse == 2) {
      final income = incomes[t.id];
      if (income != null) out.add(income);
    }
  }
  return out;
}

/// Menghapus permanen [list] dari Tempat sampah. Hasilnya banyaknya catatan
/// yang terhapus, termasuk pasangannya.
///
/// Barisnya tidak dibuang, hanya dikosongkan: tanpa penanda ini perangkat lain
/// mengirim catatannya lagi, dan aturan berulang membuatnya ulang. Penandanya
/// dibersihkan oleh [Repository.purgeTombstones]. Foto struk dihapus kemudian
/// oleh cleanPurgedReceipts, jadi rujukannya masih dibawa.
Future<int> purgeTxns(Repository r, Iterable<Txn> list) async {
  // Dibaca ulang: sinkron bisa sudah mengembalikan atau mengganti catatannya
  // selagi pertanyaannya terbuka.
  final now = [
    for (final t in list)
      if (r.txn(t.id) case final x? when x.deleted && !x.purged) x,
  ];
  final gone = withTrashedPair(r, now);
  await r.upsertAll([
    for (final t in gone)
      Txn(
        id: t.id,
        bookId: t.bookId,
        kind: TxKind.expense,
        amount: 0,
        occurredAt: DateTime(2000),
        recurringId: t.recurringId,
        deleted: true,
        // 'sample': versi sebelum 1.49 belum mengenal 'purged', tetapi tidak
        // menampilkan data contoh di Tempat sampahnya.
        extra: {'purged': true, 'sample': true, 'attachment': ?t.attachment},
      ),
  ]);
  return gone.length;
}

/// Menyelaraskan pasangan reimburse dan pembayaran utang setelah [t]
/// disimpan dari layar ubah. [before] = isi catatan sebelum diubah.
Future<void> syncReimburseAfterEdit(Repository r, Txn t, {Txn? before}) async {
  final debt = r.debt(debtIdOf(t));
  if (debt != null && !debt.deleted && before != null) {
    final delta = t.amount - before.amount;
    final moved = dayOf(t.occurredAt) != dayOf(before.occurredAt);
    if (delta != 0 || moved) {
      debt.paid = (debt.paid + delta).clamp(0, 1 << 52);
      final i = _paymentIndex(debt, before.amount, before.occurredAt);
      if (i >= 0) {
        debt.payments[i] = GoalDeposit(
          moved ? t.occurredAt : debt.payments[i].at,
          t.amount,
        );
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
