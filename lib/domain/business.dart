import '../data/models.dart';
import 'calc.dart';

/// Nomor nota berikutnya, mis. "INV-202612-007" (penjualan) atau "BELI-202612-002".
String nextInvoiceNumber(
  List<Invoice> invoices,
  InvoiceKind kind,
  DateTime at,
) {
  final prefix =
      '${kind == InvoiceKind.sale ? 'INV' : 'BELI'}-${at.year}${at.month.toString().padLeft(2, '0')}-';
  var max = 0;
  for (final i in invoices) {
    if (!i.number.startsWith(prefix)) continue;
    final n = int.tryParse(i.number.substring(prefix.length)) ?? 0;
    if (n > max) max = n;
  }
  return '$prefix${(max + 1).toString().padLeft(3, '0')}';
}

/// Menerapkan nota ke stok produk. [previous] = versi lama (saat diubah) yang
/// pengaruhnya dibatalkan dulu. Penjualan mengurangi stok dan mencatat HPP per
/// baris; pembelian menambah stok dan memperbarui HPP rata-rata tertimbang.
/// Mengembalikan produk yang berubah.
List<Product> applyInvoiceStock(
  Invoice inv,
  Map<String, Product> products, {
  Invoice? previous,
}) {
  final changed = <String, Product>{};
  void touch(Product p) => changed[p.id] = p;
  if (previous != null && !previous.deleted) {
    for (final l in previous.lines) {
      final p = products[l.productId];
      if (p == null || !p.trackStock) continue;
      if (previous.kind == InvoiceKind.sale) {
        p.stock += l.qty;
      } else {
        // Batalkan pengaruh pembelian lama pada HPP rata-rata tertimbang,
        // supaya menyimpan ulang nota tidak menggeser HPP.
        final rest = p.stock - l.qty;
        if (rest > 0 && p.stock > 0) {
          final c = ((p.stock * p.cost - l.qty * l.cost) / rest).round();
          if (c >= 0) p.cost = c;
        }
        p.stock = rest;
      }
      touch(p);
    }
  }
  if (!inv.deleted) {
    for (final l in inv.lines) {
      final p = products[l.productId];
      if (p == null) continue;
      if (inv.kind == InvoiceKind.sale) {
        if (l.cost == 0) l.cost = p.cost;
        if (p.trackStock) {
          p.stock -= l.qty;
          touch(p);
        }
      } else {
        // Ongkir dan diskon nota ikut ke harga pokok, dibagi menurut nilai
        // tiap baris. Tanpa ini laba terlalu besar (ongkir) atau terlalu kecil
        // (diskon), karena pembayaran nota tidak dihitung sebagai biaya.
        l.cost = landedCost(inv, l);
        if (p.trackStock) {
          final have = p.stock > 0 ? p.stock : 0;
          final total = have + l.qty;
          if (total > 0) {
            p.cost = ((have * p.cost + l.qty * l.cost) / total).round();
          }
          p.stock += l.qty;
        } else {
          p.cost = l.cost;
        }
        touch(p);
      }
    }
  }
  return changed.values.toList();
}

/// Harga pokok satu barang di nota pembelian: harganya ditambah bagian ongkir
/// dan dikurangi bagian diskon nota.
int landedCost(Invoice inv, InvoiceLine l) {
  final sub = inv.subtotal;
  if (sub <= 0 || inv.total == sub) return l.price.round();
  return (l.price * inv.total / sub).round();
}

// ---------------------------------------------------------------- laporan

class ProfitLoss {
  ProfitLoss({
    required this.sales,
    required this.cogs,
    required this.otherIncome,
    required this.expenses,
    required this.expenseByCategory,
  });

  /// Penjualan dari nota (diakui saat nota dibuat, lunas atau belum).
  final int sales;

  /// Harga pokok penjualan.
  final int cogs;

  /// Pendapatan usaha lain di luar nota.
  final int otherIncome;

  /// Biaya operasional (di luar pembelian stok, modal, dan prive).
  final int expenses;
  final Map<String?, int> expenseByCategory;

  int get revenue => sales + otherIncome;
  int get grossProfit => sales - cogs;
  int get netProfit => grossProfit + otherIncome - expenses;
  double get grossMargin => sales == 0 ? 0 : grossProfit / sales;
}

bool _op(Txn t) =>
    !t.deleted &&
    t.equity == null &&
    // Uang pinjaman bukan omzet, dan mengembalikannya bukan biaya.
    !t.loan &&
    t.invoiceId == null &&
    t.reimburse == 0 &&
    // Uang pengganti bukan omzet: pengeluarannya juga tidak dihitung biaya.
    t.reimburseOf == null;

ProfitLoss profitLoss(
  List<Invoice> invoices,
  List<Txn> bookTxns,
  DateRange range,
) {
  final sales = invoices.where(
    (i) => !i.deleted && i.kind == InvoiceKind.sale && range.contains(i.date),
  );
  final txns = bookTxns.where((t) => _op(t) && range.contains(t.occurredAt));
  final exp = txns.where((t) => t.kind == TxKind.expense).toList();
  return ProfitLoss(
    sales: sales.fold(0, (a, i) => a + i.total),
    cogs: sales.fold(0, (a, i) => a + i.cogs),
    otherIncome: txns
        .where((t) => t.kind == TxKind.income)
        .fold(0, (a, t) => a + t.amount),
    expenses: exp.fold(0, (a, t) => a + t.amount),
    expenseByCategory: byCategory(exp, TxKind.expense),
  );
}

class CashFlow {
  CashFlow(
    this.salesIn,
    this.otherIn,
    this.purchasesOut,
    this.expensesOut,
    this.capitalIn,
    this.drawings, [
    this.loansIn = 0,
    this.loansOut = 0,
  ]);
  final int salesIn, otherIn, purchasesOut, expensesOut, capitalIn, drawings;

  /// Pokok pinjaman yang masuk dan keluar, bukan hasil usaha.
  final int loansIn, loansOut;
  int get cashIn => salesIn + otherIn + capitalIn + loansIn;
  int get cashOut => purchasesOut + expensesOut + drawings + loansOut;
  int get net => cashIn - cashOut;
  int get operating => salesIn + otherIn - purchasesOut - expensesOut;
}

CashFlow cashFlow(List<Txn> bookTxns, DateRange range) {
  var salesIn = 0, otherIn = 0, purch = 0, exp = 0, cap = 0, draw = 0;
  var loanIn = 0, loanOut = 0;
  for (final t in bookTxns) {
    if (t.deleted || !range.contains(t.occurredAt)) continue;
    if (t.kind == TxKind.transfer) continue;
    final inc = t.kind == TxKind.income;
    if (t.equity == 'capital') {
      cap += inc ? t.amount : -t.amount;
    } else if (t.equity == 'drawing') {
      draw += inc ? -t.amount : t.amount;
    } else if (t.invoiceId != null) {
      inc ? salesIn += t.amount : purch += t.amount;
    } else if (t.loan) {
      inc ? loanIn += t.amount : loanOut += t.amount;
    } else {
      inc ? otherIn += t.amount : exp += t.amount;
    }
  }
  return CashFlow(salesIn, otherIn, purch, exp, cap, draw, loanIn, loanOut);
}

class BalanceSheet {
  BalanceSheet({
    required this.cash,
    required this.receivables,
    required this.inventory,
    required this.payables,
    required this.capital,
    this.loans = 0,
    this.lent = 0,
  });
  final int cash, receivables, inventory, payables;

  /// Modal disetor dikurangi prive.
  final int capital;

  /// Sisa uang pinjaman yang masuk ke kas usaha, dan yang dipinjamkan darinya.
  final int loans, lent;
  int get assets => cash + receivables + inventory + lent;
  int get debts => payables + loans;
  int get equity => assets - debts;

  /// Laba ditahan (selisih ekuitas dengan modal bersih).
  int get retained => equity - capital;
}

BalanceSheet balanceSheet(
  List<Invoice> invoices,
  List<Product> products,
  List<Txn> bookTxns,
) {
  var cash = 0, capital = 0;
  // Per utang: dipinjam positif, dipinjamkan negatif.
  final loan = <String, int>{};
  final opened = <String, bool>{};
  for (final t in bookTxns) {
    if (t.deleted || t.kind == TxKind.transfer) continue;
    final v = t.kind == TxKind.income ? t.amount : -t.amount;
    cash += v;
    if (t.equity != null) {
      capital += v;
    } else if (t.loan && t.invoiceId == null) {
      final id = t.loanOf ?? '${t.extra['debt_id']}';
      loan[id] = (loan[id] ?? 0) + v;
      if (t.loanOf != null) opened[id] = v > 0;
    }
  }
  // Pelunasan tanpa catatan uang pinjamannya tidak punya pasangan di buku ini.
  var loans = 0, lent = 0;
  for (final MapEntry(key: id, value: borrowed) in opened.entries) {
    final v = loan[id]!;
    if (borrowed && v > 0) loans += v;
    if (!borrowed && v < 0) lent -= v;
  }
  final live = invoices.where((i) => !i.deleted);
  return BalanceSheet(
    cash: cash,
    receivables: live
        .where((i) => i.kind == InvoiceKind.sale)
        .fold(0, (a, i) => a + i.remaining),
    inventory: products
        .where((p) => !p.deleted && p.trackStock && p.stock > 0)
        .fold(0, (a, p) => a + (p.stock * p.cost).round()),
    payables: live
        .where((i) => i.kind == InvoiceKind.purchase)
        .fold(0, (a, i) => a + i.remaining),
    capital: capital,
    loans: loans,
    lent: lent,
  );
}

// ---------------------------------------------------------------- pajak UMKM

/// PPh final UMKM (PP 55/2022 jo. PP 20/2026): 0,5% dari omzet bruto per bulan.
/// Wajib pajak orang pribadi tidak dikenai pajak atas omzet sampai Rp500 juta
/// per tahun (dihitung kumulatif sejak Januari).
const umkmRate = 0.005;
const umkmFreeOmzet = 500000000;

/// Omzet setahun tertinggi untuk memakai PPh final UMKM.
const umkmTurnoverLimit = 4800000000;

class UmkmMonth {
  UmkmMonth(this.month, this.omzet, this.taxable, this.tax);
  final int month, omzet, taxable, tax;
}

/// [omzet] = omzet bruto per bulan (indeks 0 = Januari).
List<UmkmMonth> umkmTax(List<int> omzet, {bool individual = true}) {
  final out = <UmkmMonth>[];
  var cum = 0;
  for (var i = 0; i < omzet.length; i++) {
    final before = cum;
    cum += omzet[i];
    final free = individual ? umkmFreeOmzet : 0;
    final taxable = (cum - (before > free ? before : free)).clamp(0, omzet[i]);
    out.add(UmkmMonth(i + 1, omzet[i], taxable, (taxable * umkmRate).round()));
  }
  return out;
}

/// Omzet bruto per bulan dalam satu tahun: penjualan nota + pendapatan usaha lain.
List<int> monthlyOmzet(List<Invoice> invoices, List<Txn> bookTxns, int year) {
  final v = List.filled(12, 0);
  for (final i in invoices) {
    if (i.deleted || i.kind != InvoiceKind.sale || i.date.year != year) {
      continue;
    }
    v[i.date.month - 1] += i.total;
  }
  for (final t in bookTxns) {
    if (!_op(t) || t.kind != TxKind.income || t.occurredAt.year != year) {
      continue;
    }
    v[t.occurredAt.month - 1] += t.amount;
  }
  return v;
}

/// Produk terlaris menurut omzet dalam rentang.
List<(String, num, int)> topProducts(List<Invoice> invoices, DateRange range) {
  final m = <String, (num, int)>{};
  for (final i in invoices) {
    if (i.deleted || i.kind != InvoiceKind.sale || !range.contains(i.date)) {
      continue;
    }
    for (final l in i.lines) {
      final o = m[l.name] ?? (0, 0);
      m[l.name] = (o.$1 + l.qty, o.$2 + l.total);
    }
  }
  final l = [for (final e in m.entries) (e.key, e.value.$1, e.value.$2)]
    ..sort((a, b) => b.$3.compareTo(a.$3));
  return l;
}
