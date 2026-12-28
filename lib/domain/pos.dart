import '../data/models.dart';
import 'calc.dart';

/// Keranjang kasir. Barisnya memakai [InvoiceLine] supaya langsung bisa
/// disimpan sebagai nota penjualan.
class Cart {
  Cart({
    List<InvoiceLine>? lines,
    this.discount = 0,
    this.percent = false,
    this.contactId,
    this.memo = '',
  }) : lines = lines ?? [];

  List<InvoiceLine> lines;

  /// Nominal rupiah, atau persen (0..100) bila [percent].
  /// Persennya boleh pecahan, mis. 7,5.
  num discount;
  bool percent;
  String? contactId;
  String memo;

  bool get isEmpty => lines.isEmpty;
  int get subtotal => lines.fold(0, (a, l) => a + l.total);

  /// Diskon dalam rupiah, tidak pernah melebihi subtotal.
  int get discountAmount {
    final v = percent
        ? (subtotal * discount.clamp(0, 100) / 100).round()
        : discount.round();
    return v.clamp(0, subtotal);
  }

  int get total => subtotal - discountAmount;

  /// Jumlah barang. Barang timbangan (jumlah pecahan) dihitung satu.
  int get itemCount => lines.fold(
    0,
    (a, l) => a + (l.qty == l.qty.roundToDouble() ? l.qty.round() : 1),
  );

  num qtyOf(String productId) => lines
      .where((l) => l.productId == productId)
      .fold<num>(0, (a, l) => a + l.qty);

  /// Menambah satu [p]. Baris yang harganya sudah diubah dibiarkan, jadi
  /// barang dengan harga normal masuk ke baris sendiri.
  void add(Product p) {
    final l = lines
        .where((l) => l.productId == p.id && l.price == p.price)
        .firstOrNull;
    if (l != null) {
      l.qty += 1;
    } else {
      lines.add(
        InvoiceLine(
          productId: p.id,
          name: p.name,
          price: p.price,
          cost: p.cost,
        ),
      );
    }
  }

  /// Barang tanpa data produk, cukup nama dan harga.
  void addFree(String name, int price) => lines.add(
    InvoiceLine(
      name: name.trim().isEmpty ? 'Barang lain' : name.trim(),
      price: price,
    ),
  );

  /// Mengubah jumlah; nol atau kurang berarti baris dihapus.
  void setQty(InvoiceLine l, num qty) =>
      qty <= 0 ? lines.remove(l) : l.qty = qty;

  Json toJson() => {
    'lines': [for (final l in lines) l.toJson()],
    'discount': discount,
    'percent': percent,
    'contact_id': contactId,
    'memo': memo,
  };
  factory Cart.fromJson(Json j) => Cart(
    lines: [
      for (final l in (j['lines'] as List?) ?? const [])
        InvoiceLine.fromJson(Map<String, dynamic>.from(l as Map)),
    ],
    discount: (j['discount'] as num?) ?? 0,
    percent: j['percent'] == true,
    contactId: j['contact_id'] as String?,
    memo: j['memo'] as String? ?? '',
  );
}

/// Pesanan yang ditahan di kasir (mis. pelanggan masih memilih barang).
class HeldOrder {
  HeldOrder(this.bookId, this.name, this.at, this.cart);
  final String bookId, name;
  final DateTime at;
  final Cart cart;
  Json toJson() => {
    'book_id': bookId,
    'name': name,
    'at': at.toIso8601String(),
    'cart': cart.toJson(),
  };
  factory HeldOrder.fromJson(Json j) => HeldOrder(
    j['book_id'] as String? ?? '',
    j['name'] as String? ?? '',
    DateTime.tryParse(j['at'] as String? ?? '') ?? DateTime.now(),
    Cart.fromJson(Map<String, dynamic>.from(j['cart'] as Map? ?? const {})),
  );
}

/// Usulan uang yang diserahkan pembeli: uang pas, lalu pembulatan ke pecahan
/// rupiah berikutnya (37.500 menjadi 38.000, 40.000, 50.000, 100.000).
List<int> cashSuggestions(int total, {int max = 5}) {
  if (total <= 0) return const [];
  final out = <int>{total};
  for (final n in const [1000, 5000, 10000, 20000, 50000, 100000]) {
    out.add((total + n - 1) ~/ n * n);
  }
  return (out.toList()..sort()).take(max).toList();
}

/// Mencari produk dari hasil pindai atau kode yang diketik (harus sama persis).
Product? productByCode(List<Product> products, String code) {
  final c = _code(code);
  if (c.isEmpty) return null;
  return products.where((p) => _code(p.sku) == c).firstOrNull;
}

/// UPC-A (12 angka) dibaca sebagian kamera sebagai EAN-13 berawalan nol.
String _code(String s) {
  final c = s.trim().toLowerCase();
  return RegExp(r'^0\d{12}$').hasMatch(c) ? c.substring(1) : c;
}

/// Kamera membaca barcode yang sama berkali-kali selama masih terlihat.
/// Kode yang sama baru dihitung lagi setelah hilang dari kamera [gap].
class ScanGate {
  ScanGate({this.gap = const Duration(milliseconds: 1500)});
  final Duration gap;
  String? _last;
  DateTime? _at;

  bool accept(String code, DateTime now) {
    final again = code == _last && _at != null && now.difference(_at!) < gap;
    _last = code;
    _at = now;
    return !again;
  }
}

/// Menyaring produk menurut kelompok dan kata kunci nama atau kode.
List<Product> filterProducts(
  List<Product> products, {
  String query = '',
  String? group,
}) {
  final words = query.toLowerCase().split(' ').where((w) => w.isNotEmpty);
  return [
    for (final p in products)
      if ((group == null || p.group == group) &&
          words.every('${p.name} ${p.sku}'.toLowerCase().contains))
        p,
  ];
}

/// Kelompok produk yang dipakai, urut abjad.
List<String> productGroups(List<Product> products) => {
  for (final p in products)
    if (p.group.isNotEmpty) p.group,
}.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

/// Ringkasan penjualan satu hari untuk tutup kasir.
class PosRecap {
  PosRecap({
    required this.count,
    required this.sales,
    required this.profit,
    required this.unpaid,
    required this.received,
    required this.items,
    required this.cashFlow,
  });

  /// Jumlah nota penjualan dan nilainya.
  final int count, sales;

  /// Laba kotor (penjualan dikurangi harga modal).
  final int profit;

  /// Bagian nota hari itu yang belum dibayar.
  final int unpaid;

  /// Pembayaran nota yang diterima hari itu per akun, terbesar dulu.
  final List<(String?, int)> received;

  /// Barang terjual: nama, jumlah, nilai.
  final List<(String, num, int)> items;

  /// Selisih uang masuk dan keluar di akun tunai buku usaha hari itu.
  final int cashFlow;
  int get average => count == 0 ? 0 : (sales / count).round();
}

PosRecap posRecap(
  List<Invoice> invoices,
  List<Txn> bookTxns,
  DateTime day, {
  required bool Function(String? accountId) isCash,
}) {
  final range = DateRange(dayOf(day), dayOf(day));
  final sales = [
    for (final i in invoices)
      if (!i.deleted && i.kind == InvoiceKind.sale && range.contains(i.date)) i,
  ];
  final received = <String?, int>{};
  var cash = 0;
  for (final t in bookTxns) {
    if (t.deleted || !range.contains(t.occurredAt)) continue;
    if (t.kind == TxKind.transfer) {
      if (isCash(t.accountId)) cash -= t.amount;
      if (isCash(t.toAccountId)) cash += t.amount;
      continue;
    }
    final income = t.kind == TxKind.income;
    if (isCash(t.accountId)) cash += income ? t.amount : -t.amount;
    if (income && t.invoiceId != null) {
      received[t.accountId] = (received[t.accountId] ?? 0) + t.amount;
    }
  }
  final items = <String, (num, int)>{};
  for (final i in sales) {
    for (final l in i.lines) {
      final o = items[l.name] ?? (0, 0);
      items[l.name] = (o.$1 + l.qty, o.$2 + l.total);
    }
  }
  return PosRecap(
    count: sales.length,
    sales: sales.fold(0, (a, i) => a + i.total),
    profit: sales.fold(0, (a, i) => a + i.total - i.cogs),
    unpaid: sales.fold(0, (a, i) => a + i.remaining),
    received: [for (final e in received.entries) (e.key, e.value)]
      ..sort((a, b) => b.$2.compareTo(a.$2)),
    items: [for (final e in items.entries) (e.key, e.value.$1, e.value.$2)]
      ..sort((a, b) => b.$3.compareTo(a.$3)),
    cashFlow: cash,
  );
}
