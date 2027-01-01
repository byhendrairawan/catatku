/// Pemeriksa kesehatan data: catatan yang menunjuk dompet, kategori, atau buku
/// yang sudah tidak ada (biasanya karena dihapus di perangkat lain saat
/// perangkat ini mencatat). Catatan seperti ini tidak ikut terhitung di saldo
/// dompet mana pun. Hanya yang rusak yang diubah, dan hanya saat diminta.
library;

import '../data/models.dart';
import '../data/repository.dart';

class BrokenRefs {
  const BrokenRefs(this.noAccount, this.noCategory, this.noBook);

  /// Dompet asal atau tujuan transfer sudah tidak ada.
  final List<Txn> noAccount;

  /// Kategori sudah tidak ada (catatan yang dibagi ke beberapa kategori tidak
  /// diperiksa: bagiannya tidak bisa dikosongkan tanpa mengubah maksudnya).
  final List<Txn> noCategory;

  /// Bukunya sudah tidak ada.
  final List<Txn> noBook;

  bool get isEmpty => noAccount.isEmpty && noCategory.isEmpty && noBook.isEmpty;
  int get count => {...noAccount, ...noCategory, ...noBook}.length;
}

BrokenRefs findBroken(Repository r) {
  bool goneAcc(String? id) {
    if (id == null) return false;
    final a = r.account(id);
    return a == null || a.deleted;
  }

  bool goneCat(String? id) => id != null && r.liveCategory(id) == null;
  final acc = <Txn>[], cat = <Txn>[], book = <Txn>[];
  for (final t in r.allTxns) {
    if (goneAcc(t.accountId) ||
        t.kind == TxKind.transfer && goneAcc(t.toAccountId)) {
      acc.add(t);
    }
    if (t.kind != TxKind.transfer &&
        t.splits.isEmpty &&
        goneCat(t.categoryId)) {
      cat.add(t);
    }
    final b = r.book(t.bookId);
    if (b == null || b.deleted) book.add(t);
  }
  return BrokenRefs(acc, cat, book);
}

/// Memindahkan catatan yang rusak: dompet yang hilang diganti [accountId],
/// kategori yang hilang dikosongkan (Tanpa kategori), dan buku yang hilang
/// diganti buku utama. Jumlah, tanggal, dan catatannya tidak diubah.
/// Mengembalikan salinan sebelum diubah, untuk tombol Batalkan.
Future<List<Txn>> repairBroken(
  Repository r,
  BrokenRefs b, {
  required String accountId,
}) async {
  bool goneAcc(String? id) {
    if (id == null) return false;
    final a = r.account(id);
    return a == null || a.deleted;
  }

  final before = <Txn>[];
  final fixed = <Txn>[];
  for (final t0 in {...b.noAccount, ...b.noCategory, ...b.noBook}) {
    final t = r.live(t0);
    before.add(Txn.fromJson(t.toJson()));
    if (goneAcc(t.accountId)) t.accountId = accountId;
    if (t.kind == TxKind.transfer && goneAcc(t.toAccountId)) {
      // Transfer ke dompet yang sama tidak bermakna: tujuannya dikosongkan
      // hanya bila asal sudah dompet pengganti.
      t.toAccountId = t.accountId == accountId ? null : accountId;
    }
    if (t.kind != TxKind.transfer &&
        t.splits.isEmpty &&
        t.categoryId != null &&
        r.liveCategory(t.categoryId) == null) {
      t.categoryId = null;
    }
    final bk = r.book(t.bookId);
    if (bk == null || bk.deleted) t.bookId = r.defaultBookId;
    fixed.add(t);
  }
  await r.upsertAll(fixed);
  return before;
}
