import '../domain/business.dart';
import '../domain/pos.dart';
import 'models.dart';
import 'repository.dart';
import 'seed.dart';

/// Kategori yang dipakai mode usaha (dibuat bila belum ada).
Future<void> ensureBusinessCategories(Repository r) async {
  final add = <Entity>[];
  var sort = r.allCategories.length;
  for (final (kind, name, icon) in [
    (TxKind.income, 'Penjualan', 'store'),
    (TxKind.income, 'Modal usaha', 'vault'),
    (TxKind.expense, 'Pembelian stok', 'package'),
    (TxKind.expense, 'Prive', 'user'),
  ]) {
    if (r.byPath(kind, name) != null) continue;
    add.add(
      Category(
        id: newId(),
        name: name,
        icon: icon,
        color: palette[sort % palette.length],
        kind: kind,
        sort: sort++,
      ),
    );
  }
  if (add.isNotEmpty) await r.upsertAll(add);
}

/// Menjadikan buku sebagai buku usaha (atau membuat buku "Usaha" baru).
Future<Book> enableBusiness(Repository r, {Book? book}) async {
  final b =
      book ??
      Book(
        id: newId(),
        name: 'Usaha',
        icon: 'shop',
        color: palette[5],
        sort: r.books.length,
      );
  b.business = true;
  await r.upsert(b);
  await ensureBusinessCategories(r);
  return b;
}

/// Menyimpan nota: menyesuaikan stok dan mencatat pembayaran baru [payNow].
Future<void> saveInvoice(
  Repository r,
  Invoice inv, {
  Invoice? previous,
  int payNow = 0,
  String? accountId,
  DateTime? paidAt,
}) async {
  final products = {for (final p in r.productsOf(inv.bookId)) p.id: p};
  final changed = applyInvoiceStock(inv, products, previous: previous);
  final out = <Entity>[...changed];
  if (payNow > 0) {
    final pay = payNow.clamp(0, inv.remaining);
    if (pay > 0) {
      inv.paid += pay;
      out.add(paymentTxn(r, inv, pay, accountId, paidAt ?? DateTime.now()));
    }
  }
  out.add(inv);
  await r.upsertAll(out);
}

Txn paymentTxn(
  Repository r,
  Invoice inv,
  int amount,
  String? accountId,
  DateTime at,
) {
  final sale = inv.kind == InvoiceKind.sale;
  final who = r.contact(inv.contactId)?.name;
  return Txn(
    id: newId(),
    bookId: inv.bookId,
    kind: sale ? TxKind.income : TxKind.expense,
    amount: amount,
    categoryId: sale
        ? r.byPath(TxKind.income, 'Penjualan')?.id
        : r.byPath(TxKind.expense, 'Pembelian stok')?.id,
    accountId: accountId ?? r.accounts.firstOrNull?.id,
    occurredAt: at,
    memo: '${inv.number}${who == null ? '' : ' · $who'}',
  )..invoiceId = inv.id;
}

/// Menyimpan keranjang kasir sebagai nota penjualan. Tanpa [payLater] nota
/// langsung lunas ke [accountId]; [cash] = uang yang diserahkan pembeli.
Future<Invoice> checkoutCart(
  Repository r,
  Book book,
  Cart cart, {
  String? accountId,
  int cash = 0,
  bool payLater = false,
  DateTime? at,
}) async {
  final now = at ?? DateTime.now();
  final inv = Invoice(
    id: newId(),
    bookId: book.id,
    number: nextInvoiceNumber(r.invoicesOf(book.id), InvoiceKind.sale, now),
    contactId: cart.contactId,
    date: now,
    lines: [for (final l in cart.lines) InvoiceLine.fromJson(l.toJson())],
    discount: cart.discountAmount,
    memo: cart.memo,
  );
  if (!payLater) inv.cashGiven = cash;
  await saveInvoice(
    r,
    inv,
    payNow: payLater ? 0 : inv.total,
    accountId: accountId,
    paidAt: now,
  );
  return inv;
}

/// Mencatat pembayaran (pelunasan sebagian/penuh) untuk nota yang sudah ada.
Future<void> payInvoice(
  Repository r,
  Invoice inv,
  int amount,
  String? accountId, {
  DateTime? at,
}) async {
  final pay = amount.clamp(0, inv.remaining);
  if (pay <= 0) return;
  inv.paid += pay;
  await r.upsertAll([
    paymentTxn(r, inv, pay, accountId, at ?? DateTime.now()),
    inv,
  ]);
}

/// Menghapus nota: stok dikembalikan dan transaksi pembayarannya ikut dihapus.
Future<void> deleteInvoice(Repository r, Invoice inv) async {
  final products = {for (final p in r.productsOf(inv.bookId)) p.id: p};
  final gone = Invoice.fromJson(inv.toJson())..deleted = true;
  final changed = applyInvoiceStock(gone, products, previous: inv);
  final pays = r.allTxns
      .where((t) => t.invoiceId == inv.id && !t.deleted)
      .toList();
  for (final t in pays) {
    t.deleted = true;
  }
  inv.deleted = true;
  await r.upsertAll([...changed, ...pays, inv]);
}

/// Setoran modal atau prive di buku usaha.
Future<void> recordEquity(
  Repository r,
  Book book, {
  required bool capital,
  required int amount,
  String? accountId,
  DateTime? at,
  String memo = '',
}) async {
  await ensureBusinessCategories(r);
  await r.upsert(
    Txn(
      id: newId(),
      bookId: book.id,
      kind: capital ? TxKind.income : TxKind.expense,
      amount: amount,
      categoryId: capital
          ? r.byPath(TxKind.income, 'Modal usaha')?.id
          : r.byPath(TxKind.expense, 'Prive')?.id,
      accountId: accountId ?? r.accounts.firstOrNull?.id,
      occurredAt: at ?? DateTime.now(),
      memo: memo.isEmpty ? (capital ? 'Setor modal' : 'Ambil prive') : memo,
    )..equity = capital ? 'capital' : 'drawing',
  );
}
