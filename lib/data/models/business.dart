import 'entity.dart';
import 'txn.dart';

/// Produk atau jasa yang dijual. Stok hanya dilacak bila [trackStock].
class Product extends Entity {
  Product({
    required super.id,
    required this.bookId,
    required this.name,
    this.sku = '',
    this.unit = 'pcs',
    this.price = 0,
    this.cost = 0,
    this.stock = 0,
    this.minStock = 0,
    this.trackStock = true,
    this.sort = 0,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  });
  String bookId;
  String name;
  String sku;
  String unit;

  /// Harga jual.
  int price;

  /// Harga pokok (HPP) per unit, rata-rata tertimbang dari pembelian.
  int cost;
  num stock;
  num minStock;
  bool trackStock;
  int sort;

  bool get lowStock => trackStock && stock <= minStock;

  /// Kelompok di kasir, mis. "Minuman" (kosong = tanpa kelompok).
  String get group => extra['group'] as String? ?? '';
  set group(String v) =>
      v.trim().isEmpty ? extra.remove('group') : extra['group'] = v.trim();

  static const _k = [
    'book_id',
    'name',
    'sku',
    'unit',
    'price',
    'cost',
    'stock',
    'min_stock',
    'track_stock',
    'sort',
  ];
  @override
  Json fields() => {
    'book_id': bookId,
    'name': name,
    'sku': sku,
    'unit': unit,
    'price': price,
    'cost': cost,
    'stock': stock,
    'min_stock': minStock,
    'track_stock': trackStock,
    'sort': sort,
  };
  factory Product.fromJson(Json j) => Product(
    id: j['id'],
    bookId: j['book_id'] ?? '',
    name: j['name'] ?? '',
    sku: j['sku'] ?? '',
    unit: j['unit'] ?? 'pcs',
    price: (j['price'] as num?)?.toInt() ?? 0,
    cost: (j['cost'] as num?)?.toInt() ?? 0,
    stock: (j['stock'] as num?) ?? 0,
    minStock: (j['min_stock'] as num?) ?? 0,
    trackStock: j['track_stock'] ?? true,
    sort: j['sort'] ?? 0,
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}

enum ContactKind { customer, supplier }

class Contact extends Entity {
  Contact({
    required super.id,
    required this.bookId,
    required this.name,
    this.kind = ContactKind.customer,
    this.phone = '',
    this.address = '',
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  });
  String bookId;
  String name;
  ContactKind kind;
  String phone;
  String address;

  static const _k = ['book_id', 'name', 'kind', 'phone', 'address'];
  @override
  Json fields() => {
    'book_id': bookId,
    'name': name,
    'kind': kind.name,
    'phone': phone,
    'address': address,
  };
  factory Contact.fromJson(Json j) => Contact(
    id: j['id'],
    bookId: j['book_id'] ?? '',
    name: j['name'] ?? '',
    kind: ContactKind.values.asNameMap()[j['kind']] ?? ContactKind.customer,
    phone: j['phone'] ?? '',
    address: j['address'] ?? '',
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}

class InvoiceLine {
  InvoiceLine({
    this.productId,
    required this.name,
    this.qty = 1,
    this.price = 0,
    this.cost = 0,
  });
  String? productId;
  String name;
  num qty;
  int price;

  /// HPP per unit saat transaksi (untuk laba kotor).
  int cost;
  int get total => (qty * price).round();
  int get totalCost => (qty * cost).round();
  Json toJson() => {
    'product_id': productId,
    'name': name,
    'qty': qty,
    'price': price,
    'cost': cost,
  };
  factory InvoiceLine.fromJson(Json j) => InvoiceLine(
    productId: j['product_id'],
    name: j['name'] ?? '',
    qty: (j['qty'] as num?) ?? 1,
    price: (j['price'] as num?)?.toInt() ?? 0,
    cost: (j['cost'] as num?)?.toInt() ?? 0,
  );
}

enum InvoiceKind { sale, purchase }

/// Nota penjualan atau pembelian. Pembayaran tercatat sebagai transaksi
/// ([Txn.invoiceId]); sisanya menjadi piutang/utang usaha.
class Invoice extends Entity {
  Invoice({
    required super.id,
    required this.bookId,
    this.kind = InvoiceKind.sale,
    required this.number,
    this.contactId,
    required this.date,
    this.due,
    List<InvoiceLine>? lines,
    this.discount = 0,
    this.shipping = 0,
    this.paid = 0,
    this.memo = '',
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : lines = lines ?? [];
  String bookId;
  InvoiceKind kind;
  String number;
  String? contactId;
  DateTime date;
  DateTime? due;
  List<InvoiceLine> lines;
  int discount;
  int shipping;
  int paid;
  String memo;

  int get subtotal => lines.fold(0, (a, l) => a + l.total);
  int get total {
    final t = subtotal - discount + shipping;
    return t < 0 ? 0 : t;
  }

  /// Uang tunai yang diserahkan pembeli di kasir (0 = tidak dicatat).
  int get cashGiven => (extra['cash_given'] as num?)?.toInt() ?? 0;
  set cashGiven(int v) =>
      v <= 0 ? extra.remove('cash_given') : extra['cash_given'] = v;

  /// Kembalian dari [cashGiven].
  int get change => cashGiven > total ? cashGiven - total : 0;

  int get cogs => lines.fold(0, (a, l) => a + l.totalCost);
  int get remaining => (total - paid).clamp(0, total);
  bool get settled => paid >= total;

  /// Uang yang sudah diterima melebihi total, mis. nota lunas yang kemudian
  /// diubah jadi lebih kecil. Perlu dikembalikan ke pembeli.
  int get overpaid => paid > total ? paid - total : 0;

  static const _k = [
    'book_id',
    'kind',
    'number',
    'contact_id',
    'date',
    'due',
    'lines',
    'discount',
    'shipping',
    'paid',
    'memo',
  ];
  @override
  Json fields() => {
    'book_id': bookId,
    'kind': kind.name,
    'number': number,
    'contact_id': contactId,
    'date': date.toIso8601String(),
    'due': due == null ? null : ymd(due!),
    'lines': lines.map((l) => l.toJson()).toList(),
    'discount': discount,
    'shipping': shipping,
    'paid': paid,
    'memo': memo,
  };
  factory Invoice.fromJson(Json j) => Invoice(
    id: j['id'],
    bookId: j['book_id'] ?? '',
    kind: InvoiceKind.values.asNameMap()[j['kind']] ?? InvoiceKind.sale,
    number: j['number'] ?? '',
    contactId: j['contact_id'],
    date: DateTime.tryParse(j['date'] ?? '') ?? DateTime.now(),
    due: j['due'] == null ? null : parseYmd(j['due']),
    lines: ((j['lines'] as List?) ?? [])
        .map((e) => InvoiceLine.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    discount: (j['discount'] as num?)?.toInt() ?? 0,
    shipping: (j['shipping'] as num?)?.toInt() ?? 0,
    paid: (j['paid'] as num?)?.toInt() ?? 0,
    memo: j['memo'] ?? '',
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}
