/// Catatan yang berpasangan. Reimburse: pengeluaran memakai uang sendiri yang nanti diganti kantor.
///
/// Aturannya supaya saldo selalu benar dan tidak ada uang masuk dobel:
/// * Pengeluaran reimburse mengurangi saldo dompet yang dipakai membayar,
///   tetapi tidak dihitung sebagai belanja pribadi.
/// * Tiap uang penggantian yang masuk dicatat sebagai satu pemasukan ke dompet
///   tujuan. Boleh dicicil: pengeluaran tetap "menunggu diganti" sampai jumlah
///   pemasukannya menutup seluruhnya.
/// * Id pemasukannya diturunkan dari id pengeluaran, jadi mencatat pembayaran
///   yang sama dari dua perangkat sekaligus tetap menghasilkan satu catatan.
/// * Pengeluaran dan penggantiannya selalu berpasangan: menghapus pengeluaran
///   ikut menghapus semua penggantiannya; menghapus atau mengubah penggantian
///   menghitung ulang sisanya; buku penggantian mengikuti pengeluarannya, begitu
///   juga jumlahnya bila dilunasi sekaligus.
library;

import 'package:uuid/uuid.dart';

import '../domain/calc.dart' show maxAmount;
import 'models.dart';
import 'repository.dart';

/// Id tetap pemasukan yang melunasi satu pengeluaran sekaligus.
String reimburseIncomeId(String expenseId) =>
    const Uuid().v5(Namespace.url.value, 'catatku:reimb:$expenseId');

/// Id tetap cicilan ke-[n] yang jumlahnya sama ([amount]).
String _partId(String expenseId, int amount, int n) =>
    const Uuid().v5(Namespace.url.value, 'catatku:reimb:$expenseId:$amount:$n');

/// Pemasukan penggantian terbaru (yang belum dihapus) untuk [expenseId].
Txn? reimburseIncomeOf(Repository r, String expenseId) =>
    r.reimbursementsOf(expenseId).firstOrNull;

/// Status reimburse [e] menurut uang di [incomes] yang tidak dihapus.
int _statusOf(Txn e, Iterable<Txn> incomes) {
  final paid = incomes
      .where((x) => !x.deleted)
      .fold<int>(0, (a, x) => a + x.amount);
  return paid >= e.amount ? 2 : 1;
}

/// Mencatat uang penggantian untuk [t] yang masuk ke [accountId]. [amount]
/// lebih kecil dari sisanya berarti dicicil; kosong berarti seluruh sisanya.
/// Mengembalikan pemasukan penggantian (yang baru atau yang sudah ada).
Future<Txn> settleReimburse(
  Repository r,
  Txn t,
  String? accountId, {
  int? amount,
  String? categoryId,
  DateTime? at,
}) async {
  // Sinkron bisa mengganti barisnya selama lembar pembayaran terbuka.
  final e = r.live(t);
  final have = r.reimbursementsOf(e.id);
  final left = e.amount - have.fold<int>(0, (a, x) => a + x.amount);
  if (have.isNotEmpty && (left <= 0 || e.reimburse == 2)) {
    if (e.reimburse != 2) {
      e.reimburse = 2;
      await r.upsert(e);
    }
    return have.first;
  }
  final v = amount == null || amount > left ? left : amount;
  if (v <= 0) throw ArgumentError.value(amount, 'amount');
  final whole = have.isEmpty && v == left;
  var id = whole ? reimburseIncomeId(e.id) : _partId(e.id, v, 0);
  for (var n = 1; r.txn(id)?.deleted == false; n++) {
    id = _partId(e.id, v, n);
  }
  final from = e.reimburseFrom;
  final income = Txn(
    id: id,
    bookId: e.bookId,
    kind: TxKind.income,
    amount: v,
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
        '${whole ? 'Penggantian' : 'Cicilan penggantian'}${from == null ? '' : ' dari $from'}: '
        '${e.memo.isEmpty ? (r.category(e.categoryId)?.name ?? 'reimburse') : e.memo}',
  )..reimburseOf = e.id;
  // Pengeluarannya hanya disimpan saat lunas, supaya cicilan dari dua
  // perangkat tidak saling menimpa.
  await r.upsertAll([if (v == left) e..reimburse = 2, income]);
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
  d.paid = (d.paid - t.amount).clamp(0, maxAmount);
  final i = _paymentIndex(d, t.amount, t.occurredAt);
  if (i >= 0) d.payments.removeAt(i);
}

/// Penanda pada penggantian yang terhapus bersama pengeluarannya. Cicilan yang
/// dihapus sendiri tidak ditandai, jadi tidak ikut kembali.
const _goneKey = 'reimb_gone';

/// Penggantian di Tempat sampah, menurut pengeluarannya.
Map<String, List<Txn>> _trashedIncomes(Repository r) {
  final out = <String, List<Txn>>{};
  for (final x in r.allOf(tTxns).cast<Txn>()) {
    final of = x.reimburseOf;
    if (of != null && x.deleted && !x.purged) (out[of] ??= []).add(x);
  }
  return out;
}

/// Dari [trashed], yang terhapus bersama pengeluaran [e]. Catatan sebelum
/// versi 1.55 belum ditandai, tetapi penggantiannya selalu satu.
List<Txn> _goneWith(Txn e, List<Txn>? trashed) {
  if (trashed == null || !e.deleted) return const [];
  final marked = trashed.where((x) => x.extra[_goneKey] == true).toList();
  return marked.isEmpty && e.reimburse == 2 ? trashed : marked;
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

  final expenses = <String>{};
  for (final t in list) {
    if (t.deleted) continue;
    touch(tTxns, t);
    t.deleted = true;
    if (t.kind == TxKind.expense) {
      expenses.add(t.id);
      for (final x in r.reimbursementsOf(t.id)) {
        if (x.deleted) continue;
        touch(tTxns, x);
        x.deleted = true;
      }
    }
    if (t.reimburseOf case final of?) expenses.add(of);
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
  for (final id in expenses) {
    final e = r.txn(id);
    if (e == null || e.reimburse == 0) continue;
    final incomes = r.reimbursementsOf(id);
    if (!e.deleted) {
      // Penggantiannya dihapus: kembali menunggu sebesar yang hilang.
      if (e.reimburse == 2 && _statusOf(e, incomes) == 1) {
        touch(tTxns, e);
        e.reimburse = 1;
      }
    } else if (out.containsKey(id)) {
      for (final x in incomes) {
        if (out.containsKey(x.id)) x.extra[_goneKey] = true;
      }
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
          !t.foreign &&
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
  final from = r.txn(t.reimburseOf ?? '');
  if (from != null && !from.purged && from.reimburse == 0) {
    // Reimburse-nya sudah dimatikan: uangnya kembali sebagai pemasukan biasa,
    // bukan menyalakan reimburse itu lagi.
    t.reimburseOf = null;
  }
  final expense = t.reimburseOf == null
      ? (t.kind == TxKind.expense && t.reimburse > 0 ? t : null)
      : r.txn(t.reimburseOf!);
  final mates = expense == null
      ? const <Txn>[]
      : _goneWith(expense, _trashedIncomes(r)[expense.id]);
  void revive(Txn x) {
    x.deleted = false;
    x.extra.remove(_goneKey);
    // Buku atau dompetnya mungkin sudah dihapus.
    if (r.book(x.bookId)?.deleted != false) x.bookId = r.defaultBookId;
    if (r.account(x.accountId)?.deleted != false) x.accountId = null;
    if (r.account(x.toAccountId)?.deleted != false) x.toAccountId = null;
    out.add(x);
  }

  revive(t);
  if (expense != null && !expense.purged) {
    if (expense.deleted) revive(expense);
    for (final x in mates) {
      if (x.deleted) revive(x);
    }
    out.add(
      expense
        ..reimburse = _statusOf(expense, [
          for (final x in r.allOf(tTxns).cast<Txn>())
            if (x.reimburseOf == expense.id && x.kind == TxKind.income) x,
        ]),
    );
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
  final trashed = _trashedIncomes(r);
  final out = <Txn>{};
  for (final t in list) {
    out.add(t);
    final e = t.reimburseOf == null ? t : r.txn(t.reimburseOf!);
    if (e == null || e.purged) continue;
    final mates = _goneWith(e, trashed[e.id]);
    if (e == t || mates.contains(t)) out.addAll([e, ...mates]);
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
        extra: {
          'purged': true,
          'sample': true,
          'attachment': ?t.attachment,
          'shared_as': ?t.sharedAs,
        },
      ),
  ]);
  return gone.length;
}

/// Barang yang uang jualnya dicatat di [t].
OwnedAsset? assetSoldBy(Repository r, Txn t) =>
    r.assets.where((a) => a.saleTxnId == t.id && a.endedAt != null).firstOrNull;

/// Menyelaraskan pasangan reimburse, pembayaran utang, dan penjualan barang
/// setelah [t] disimpan dari layar ubah. [before] = isi catatan sebelum diubah.
Future<void> syncReimburseAfterEdit(Repository r, Txn t, {Txn? before}) async {
  final sold = before == null ? null : assetSoldBy(r, t);
  if (sold != null) {
    // Jumlah atau tanggal uang jualnya diubah: harga jual barangnya ikut.
    final day = dayOf(t.occurredAt);
    if (t.kind != TxKind.income) {
      await r.upsert(sold..saleTxnId = null);
    } else if (sold.soldFor != t.amount || sold.endedAt != day) {
      await r.upsert(
        sold
          ..soldFor = t.amount
          ..endedAt = day.isBefore(dayOf(sold.boughtAt)) ? sold.endedAt : day,
      );
    }
  }
  if (before != null && t.loanOf != null && t.kind != before.kind) {
    // Bukan uang pinjaman lagi.
    await r.upsert(t..loanOf = null);
  }
  final lent = before == null ? null : r.debt(t.loanOf);
  if (lent != null && !lent.deleted && !lent.isInstallment) {
    // Uang pinjamannya dibetulkan: utang atau piutangnya ikut, seperti
    // sebaliknya di layar utang. Yang memang sudah berbeda dibiarkan.
    final resized = before!.amount == lent.amount && t.amount != lent.amount;
    final moved =
        dayOf(before.occurredAt) == dayOf(lent.startDate) &&
        dayOf(t.occurredAt) != dayOf(lent.startDate);
    if (resized) lent.amount = t.amount;
    if (moved) lent.startDate = dayOf(t.occurredAt);
    if (resized || moved) await r.upsert(lent);
  }
  final debt = r.debt(debtIdOf(t));
  if (before != null && debtIdOf(t) != null && t.kind != before.kind) {
    // Bukan pembayaran utang lagi: yang sudah terhitung dibatalkan.
    t.extra
      ..remove('debt_id')
      ..remove('pokok');
    if (debt != null && !debt.deleted) _unpay(debt, before);
    await r.upsertAll([t, if (debt != null && !debt.deleted) debt]);
  } else if (debt != null && !debt.deleted && before != null) {
    final delta = t.amount - before.amount;
    final moved = dayOf(t.occurredAt) != dayOf(before.occurredAt);
    if (delta != 0 || moved) {
      debt.paid = (debt.paid + delta).clamp(0, maxAmount);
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
  final of = t.reimburseOf;
  if (of != null) {
    // Uang penggantiannya yang diubah: sisa reimburse-nya dihitung ulang.
    final moved = t.kind != TxKind.income;
    if (moved) await r.upsert(t..reimburseOf = null);
    final e = r.txn(of);
    if (e == null || e.deleted || e.reimburse == 0) return;
    if (!moved && before?.amount == t.amount) return;
    final status = _statusOf(e, r.reimbursementsOf(of));
    if (status != e.reimburse) await r.upsert(e..reimburse = status);
    return;
  }
  final incomes = r.reimbursementsOf(t.id);
  if (incomes.isEmpty) return;
  if (t.kind != TxKind.expense || t.reimburse == 0) {
    // Bukan pengeluaran reimburse lagi: penggantiannya tidak berlaku.
    await r.upsertAll([for (final x in incomes) x..deleted = true]);
    return;
  }
  final out = <Txn>{};
  final resized = before == null || before.amount != t.amount;
  final only = incomes.length == 1 ? incomes.single : null;
  if (only != null &&
      t.reimburse == 2 &&
      resized &&
      (before == null || only.amount == before.amount)) {
    // Dilunasi sekaligus: jumlahnya mengikuti pengeluarannya.
    if (only.amount != t.amount) out.add(only..amount = t.amount);
  } else if (resized || t.reimburse == 1) {
    final status = _statusOf(t, incomes);
    if (status != t.reimburse) out.add(t..reimburse = status);
  }
  for (final x in incomes) {
    if (x.bookId != t.bookId) out.add(x..bookId = t.bookId);
  }
  if (out.isNotEmpty) await r.upsertAll(out);
}

/// Mengosongkan catatan anggota lain di buku [bookId], saat buku yang pernah
/// dibagikan itu dihapus.
Future<void> purgeForeign(Repository r, String bookId) => r.upsertAll([
  for (final t in r.foreignTxns)
    if (t.bookId == bookId)
      Txn(
        id: t.id,
        bookId: bookId,
        kind: TxKind.expense,
        amount: 0,
        occurredAt: DateTime(2000),
        deleted: true,
        extra: {
          'purged': true,
          'sample': true,
          'by': '',
          'shared_as': ?t.sharedAs,
        },
      ),
]);
