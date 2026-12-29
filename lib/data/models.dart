/// Model data Catatku. Disimpan sebagai JSON snake_case di database lokal
/// (sembast); semua data tetap di perangkat.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../domain/pos.dart' show HeldOrder;

typedef Json = Map<String, dynamic>;

/// Isi [latest] ditambah yang benar-benar diubah pengguna: kolom di [mine] yang
/// berbeda dari [opened], yaitu isi saat lembar dibuka. Perubahan dari perangkat
/// lain di kolom yang tidak disentuh jadi tidak tertimpa.
Json mergeEdits(Json opened, Json mine, Json latest) => {
  ...latest,
  for (final k in mine.keys)
    if (jsonEncode(mine[k]) != jsonEncode(opened[k])) k: mine[k],
};

/// Nomor rekening atau kartu tanpa spasi, titik, dan strip.
String cleanNumber(String s) => s.replaceAll(RegExp('[^0-9A-Za-z+]'), '');

/// Nomor kartu 16 angka dibaca per empat angka, yang lain apa adanya.
String groupNumber(String n) => RegExp(r'^\d{16}$').hasMatch(n)
    ? n.replaceAllMapped(RegExp(r'\d{4}(?=\d)'), (m) => '${m[0]} ')
    : n;

abstract class Entity {
  Entity({
    required this.id,
    DateTime? updatedAt,
    this.deleted = false,
    this.dirty = false,
    Json? extra,
  }) : updatedAt = updatedAt ?? DateTime.now().toUtc(),
       extra = extra ?? {};

  final String id;
  DateTime updatedAt;
  bool deleted;
  bool dirty;

  /// Kolom tambahan yang tidak dikenal versi ini (mis. penanda data contoh), disimpan apa adanya.
  final Json extra;

  /// Kode harta atau utang di SPT yang dipilih sendiri; null = tebakan.
  String? get taxCode => extra['tax_code'] as String?;
  set taxCode(String? v) =>
      v == null ? extra.remove('tax_code') : extra['tax_code'] = v;

  /// Keterangan tambahan untuk SPT, mis. alamat atau nomor sertifikat. Kunci
  /// yang dipakai ada di TaxTable (domain/tax_codes.dart).
  Map<String, String> get taxInfo => {
    for (final e in (extra['tax_info'] as Map? ?? const {}).entries)
      '${e.key}': '${e.value}',
  };
  set taxInfo(Map<String, String> v) {
    final keep = {
      for (final e in v.entries)
        if (e.value.trim().isNotEmpty) e.key: e.value.trim(),
    };
    keep.isEmpty ? extra.remove('tax_info') : extra['tax_info'] = keep;
  }

  Json fields();

  Json toJson() => {
    ...extra,
    ...fields(),
    'id': id,
    'updated_at': updatedAt.toIso8601String(),
    'deleted': deleted,
    'dirty': dirty,
  };
}

DateTime _ts(Object? v) =>
    v == null ? DateTime.now().toUtc() : DateTime.parse(v as String).toUtc();
Json _extra(Json j, List<String> known) => {
  for (final e in j.entries)
    if (!known.contains(e.key) &&
        !const ['id', 'updated_at', 'deleted', 'dirty'].contains(e.key))
      e.key: e.value,
};

enum TxKind { expense, income, transfer }

enum AccountType { asset, liability }

enum Cycle { day, week, month, year, custom }

enum Frequency { day, week, month, year }

class Book extends Entity {
  Book({
    required super.id,
    required this.name,
    this.icon = 'book',
    this.color = 0xFFFFD9A8,
    this.archived = false,
    this.sort = 0,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  });
  String name;
  String icon;
  int color;
  bool archived;
  int sort;

  /// Buku usaha (mode bisnis/UMKM): punya produk, nota, dan laporan laba rugi.
  bool get business => extra['business'] == true;
  set business(bool v) =>
      v ? extra['business'] = true : extra.remove('business');

  /// Buku bersama: dicatat juga oleh akun lain. Null bila hanya milik sendiri.
  BookShare? get share => BookShare.fromJson(extra['share']);
  set share(BookShare? v) =>
      v == null ? extra.remove('share') : extra['share'] = v.toJson();

  /// Identitas usaha di nota (nama toko, telepon, alamat, catatan kaki mis. no. rekening).
  String get shopName => (extra['shop_name'] as String?) ?? name;
  String get shopPhone => (extra['shop_phone'] as String?) ?? '';
  String get shopAddress => (extra['shop_address'] as String?) ?? '';
  String get invoiceNote => (extra['invoice_note'] as String?) ?? '';

  /// Lebar kertas struk kasir dalam milimeter (58 atau 80).
  int get receiptWidth => extra['receipt_mm'] == 80 ? 80 : 58;
  set receiptWidth(int v) =>
      v == 80 ? extra['receipt_mm'] = 80 : extra.remove('receipt_mm');
  void setShop({
    String? shopName,
    String? phone,
    String? address,
    String? note,
  }) {
    void put(String k, String? v) =>
        v == null || v.trim().isEmpty ? extra.remove(k) : extra[k] = v.trim();
    put('shop_name', shopName);
    put('shop_phone', phone);
    put('shop_address', address);
    put('invoice_note', note);
  }

  static const _k = ['name', 'icon', 'color', 'archived', 'sort'];
  @override
  Json fields() => {
    'name': name,
    'icon': icon,
    'color': colorToHex(color),
    'archived': archived,
    'sort': sort,
  };
  factory Book.fromJson(Json j) => Book(
    id: j['id'],
    name: j['name'] ?? '',
    icon: j['icon'] ?? 'book',
    color: hexToColor(j['color']),
    archived: j['archived'] ?? false,
    sort: j['sort'] ?? 0,
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

/// Sambungan sebuah buku ke buku bersama di server.
class BookShare {
  const BookShare({
    required this.id,
    required this.key,
    required this.name,
    required this.owner,
  });

  /// Id di server dan kunci isinya (base64).
  final String id, key;

  /// Nama yang dilihat anggota lain.
  final String name;

  /// Buku ini dibagikan dari akun ini.
  final bool owner;

  Json toJson() => {'id': id, 'key': key, 'name': name, 'owner': owner};

  static BookShare? fromJson(Object? j) => switch (j) {
    {'id': final String id, 'key': final String key} => BookShare(
      id: id,
      key: key,
      name: '${j['name'] ?? ''}',
      owner: j['owner'] == true,
    ),
    _ => null,
  };
}

class Account extends Entity {
  Account({
    required super.id,
    required this.name,
    this.icon = 'wallet',
    this.color = 0xFFBFE1F6,
    this.type = AccountType.asset,
    this.initialBalance = 0,
    this.currency = 'IDR',
    this.sort = 0,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  });
  String name;
  String icon;
  int color;
  AccountType type;

  /// Untuk liabilitas, saldo awal bernilai negatif (utang).
  int initialBalance;
  String currency;
  int sort;

  /// Jenis akun: cash, bank, ewallet, emoney, credit, paylater, investment, other.
  String get kind =>
      extra['kind'] as String? ??
      (type == AccountType.liability ? 'credit' : 'cash');
  set kind(String v) => extra['kind'] = v;

  /// Limit kartu kredit/paylater (0 = tidak diatur).
  int get creditLimit => (extra['credit_limit'] as num?)?.toInt() ?? 0;
  set creditLimit(int v) => extra['credit_limit'] = v;

  /// Tanggal cetak tagihan dan jatuh tempo (1..31, 0 = tidak diatur).
  int get statementDay => (extra['statement_day'] as num?)?.toInt() ?? 0;
  set statementDay(int v) => extra['statement_day'] = v;
  int get dueDay => (extra['due_day'] as num?)?.toInt() ?? 0;
  set dueDay(int v) => extra['due_day'] = v;

  /// Nomor rekening, akun e-wallet, atau kartu e-money, tanpa spasi. Kosong =
  /// belum diisi. Disimpan sebagai "Nomor akun" di SPT, supaya cukup diisi
  /// sekali.
  String get number => cleanNumber(taxInfo[_numberKey] ?? '');
  set number(String v) => taxInfo = {...taxInfo, _numberKey: cleanNumber(v)};
  static const _numberKey = 'Nomor akun';

  /// Nomor yang disamarkan, cukup untuk mengenali kartunya: "•••• 7890".
  /// Nomor pendek ditampilkan utuh.
  String get maskedNumber {
    final n = number;
    return n.length <= 4 ? n : '•••• ${n.substring(n.length - 4)}';
  }

  /// Pembagian saldo dompet ini ke kantong (lihat domain/pocket.dart).
  List<Pocket> get pockets => [
    for (final p in (extra['kantong'] as List?) ?? const [])
      if (p is Map) Pocket.fromJson(p),
  ];
  set pockets(List<Pocket> v) => v.isEmpty
      ? extra.remove('kantong')
      : extra['kantong'] = [for (final p in v) p.toJson()];

  /// Biaya beli dan jual di aplikasi investasi ini, dalam persen dari nilai
  /// transaksi (0 = isi sendiri tiap kali).
  double get buyFee => (extra['buy_fee'] as num?)?.toDouble() ?? 0;
  set buyFee(double v) =>
      v <= 0 ? extra.remove('buy_fee') : extra['buy_fee'] = v;
  double get sellFee => (extra['sell_fee'] as num?)?.toDouble() ?? 0;
  set sellFee(double v) =>
      v <= 0 ? extra.remove('sell_fee') : extra['sell_fee'] = v;

  /// Dompet utama: dipilih lebih dulu saat mencatat.
  bool get main => extra['main'] == true;
  set main(bool v) => v ? extra['main'] = true : extra.remove('main');

  static const _k = [
    'name',
    'icon',
    'color',
    'type',
    'initial_balance',
    'currency',
    'sort',
  ];
  @override
  Json fields() => {
    'name': name,
    'icon': icon,
    'color': colorToHex(color),
    'type': type.name,
    'initial_balance': initialBalance,
    'currency': currency,
    'sort': sort,
  };
  factory Account.fromJson(Json j) => Account(
    id: j['id'],
    name: j['name'] ?? '',
    icon: j['icon'] ?? 'wallet',
    color: hexToColor(j['color']),
    type: AccountType.values.byName(j['type'] ?? 'asset'),
    initialBalance: (j['initial_balance'] as num?)?.toInt() ?? 0,
    currency: j['currency'] ?? 'IDR',
    sort: j['sort'] ?? 0,
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

class Category extends Entity {
  Category({
    required super.id,
    required this.name,
    this.icon = 'dots',
    this.color = 0xFFE5E5E5,
    this.kind = TxKind.expense,
    this.sort = 0,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  });
  String name;
  String icon;
  int color;
  TxKind kind; // expense | income
  int sort;

  /// Induk untuk subkategori (null = kategori utama).
  String? get parentId => extra['parent_id'] as String?;
  set parentId(String? v) =>
      v == null ? extra.remove('parent_id') : extra['parent_id'] = v;

  static const _k = ['name', 'icon', 'color', 'kind', 'sort'];
  @override
  Json fields() => {
    'name': name,
    'icon': icon,
    'color': colorToHex(color),
    'kind': kind.name,
    'sort': sort,
  };
  factory Category.fromJson(Json j) => Category(
    id: j['id'],
    name: j['name'] ?? '',
    icon: j['icon'] ?? 'dots',
    color: hexToColor(j['color']),
    kind: TxKind.values.byName(j['kind'] ?? 'expense'),
    sort: j['sort'] ?? 0,
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

class Txn extends Entity {
  Txn({
    required super.id,
    required this.bookId,
    required this.kind,
    required this.amount,
    this.categoryId,
    this.accountId,
    this.toAccountId,
    required this.occurredAt,
    this.memo = '',
    this.bookmarked = false,
    this.reimburse = 0,
    this.recurringId,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  });
  String bookId;
  TxKind kind;
  int amount;
  String? categoryId;
  String? accountId;
  String? toAccountId;
  DateTime occurredAt; // waktu lokal
  String memo;
  bool bookmarked;

  /// 0 = bukan, 1 = menunggu diganti, 2 = sudah diganti
  int reimburse;
  String? recurringId;

  /// Pecahan kategori untuk satu transaksi (split). Kosong = pakai [categoryId].
  List<TxSplit> get splits => [
    for (final e in (extra['splits'] as List? ?? const []))
      TxSplit.fromJson(Map<String, dynamic>.from(e as Map)),
  ];
  set splits(List<TxSplit> v) => v.isEmpty
      ? extra.remove('splits')
      : extra['splits'] = v.map((e) => e.toJson()).toList();

  /// Barang yang terbaca dari struknya.
  List<BoughtItem> get items => [
    for (final e in (extra['items'] as List? ?? const []))
      if (e is Map) BoughtItem.fromJson(e),
  ];
  set items(List<BoughtItem> v) => v.isEmpty
      ? extra.remove('items')
      : extra['items'] = [for (final i in v) i.toJson()];

  /// Tag diambil dari #kata di catatan.
  List<String> get tags => tagsOf(memo);

  /// Lampiran foto struk: path berkas (native) atau data URI (web).
  String? get attachment => extra['attachment'] as String?;
  set attachment(String? v) {
    // Diganti atau dilepas: foto lama di server bukan lagi milik catatan ini.
    if (photo != null && v != attachment && v != photo) extra['foto'] = '';
    v == null ? extra.remove('attachment') : extra['attachment'] = v;
  }

  /// Nama foto struk di server sinkron. Null bila tidak ada atau belum dikirim;
  /// isinya mungkin belum ada di perangkat ini (lihat [attachment]).
  String? get photo {
    final v = extra['foto'];
    return v is String && v.isNotEmpty ? v : null;
  }

  /// Punya foto struk, di perangkat ini atau di perangkat lain.
  bool get hasPhoto => attachment != null || photo != null;

  /// Mata uang asing: kode (USD, SGD, ...) dan nominal aslinya.
  String? get fxCurrency => extra['fx_currency'] as String?;
  double? get fxAmount => (extra['fx_amount'] as num?)?.toDouble();
  void setFx(String? code, double? value) {
    if (code == null || value == null) {
      extra.remove('fx_currency');
      extra.remove('fx_amount');
    } else {
      extra['fx_currency'] = code;
      extra['fx_amount'] = value;
    }
  }

  /// Diarsipkan: disembunyikan dari daftar catatan terbaru, tetap dihitung di saldo & statistik.
  bool get archived => extra['archived'] == true;
  set archived(bool v) =>
      v ? extra['archived'] = true : extra.remove('archived');

  /// Kendaraan yang terkait (bensin, servis, pajak, dll.).
  String? get vehicleId => extra['vehicle_id'] as String?;
  set vehicleId(String? v) =>
      v == null ? extra.remove('vehicle_id') : extra['vehicle_id'] = v;

  /// Angka odometer (km) saat transaksi kendaraan.
  int? get km => (extra['km'] as num?)?.toInt();
  set km(int? v) => v == null || v <= 0 ? extra.remove('km') : extra['km'] = v;

  /// Pemasukan yang dibuat otomatis saat reimburse diganti (id pengeluaran asal).
  String? get reimburseOf => extra['reimb_of'] as String?;
  set reimburseOf(String? v) =>
      v == null ? extra.remove('reimb_of') : extra['reimb_of'] = v;

  /// Kantong di dompet asal dan (untuk transfer) dompet tujuan yang dipakai
  /// catatan ini. Null = kantong utama.
  String? get pocketId => extra['kantong'] as String?;
  set pocketId(String? v) =>
      v == null ? extra.remove('kantong') : extra['kantong'] = v;
  String? get toPocketId => extra['ke_kantong'] as String?;
  set toPocketId(String? v) =>
      v == null ? extra.remove('ke_kantong') : extra['ke_kantong'] = v;

  /// Gaji dicicil yang sebagiannya dibayar oleh pemasukan ini (lihat [Salary]).
  String? get salaryId => extra['salary_id'] as String?;
  set salaryId(String? v) =>
      v == null ? extra.remove('salary_id') : extra['salary_id'] = v;

  /// Siapa yang akan mengganti pengeluaran reimburse ini (orang atau kantor).
  String? get reimburseFrom => extra['reimb_from'] as String?;
  set reimburseFrom(String? v) {
    final name = v?.trim() ?? '';
    name.isEmpty ? extra.remove('reimb_from') : extra['reimb_from'] = name;
  }

  /// Tidak dihitung sebagai belanja/pemasukan pribadi (uang kantor).
  bool get personal =>
      reimburse == 0 && reimburseOf == null && equity == null && !loan;

  /// Pokok pinjaman: uang yang dipinjam atau dipinjamkan, dan pelunasannya.
  /// Saldo dompet berubah, tetapi kekayaan tidak, jadi bukan pemasukan atau
  /// belanja. Cicilan barang tetap belanja karena barangnya tidak dicatat.
  bool get loan =>
      loanOf != null ||
      extra['debt_id'] != null &&
          (kind == TxKind.income || extra['pokok'] == true);

  /// Utang atau piutang yang uangnya keluar atau masuk lewat catatan ini
  /// (saat dipinjamkan, bukan saat dibayar).
  String? get loanOf => extra['pinjam_id'] as String?;
  set loanOf(String? v) =>
      v == null ? extra.remove('pinjam_id') : extra['pinjam_id'] = v;

  /// Setoran modal ('capital') atau ambil pribadi/prive ('drawing') di buku usaha.
  /// Bukan pendapatan/biaya, jadi tidak masuk laba rugi atau statistik.
  String? get equity => extra['equity'] as String?;
  set equity(String? v) =>
      v == null ? extra.remove('equity') : extra['equity'] = v;

  /// Nota/faktur yang dibayar oleh transaksi ini.
  String? get invoiceId => extra['invoice_id'] as String?;
  set invoiceId(String? v) =>
      v == null ? extra.remove('invoice_id') : extra['invoice_id'] = v;

  /// Aset investasi yang dibeli, dijual, atau memberi hasil lewat transaksi
  /// ini. Beli/jual adalah transfer dengan satu dompet saja.
  String? get investId => extra['invest_id'] as String?;
  set investId(String? v) =>
      v == null ? extra.remove('invest_id') : extra['invest_id'] = v;

  /// Acara dan pos biayanya yang dibayar oleh transaksi ini.
  String? get eventId => extra['event_id'] as String?;
  set eventId(String? v) =>
      v == null ? extra.remove('event_id') : extra['event_id'] = v;
  String? get eventItem => extra['event_item'] as String?;
  set eventItem(String? v) =>
      v == null ? extra.remove('event_item') : extra['event_item'] = v;

  /// Catatan anggota lain di buku bersama: hanya bisa dilihat, dan tidak
  /// menyentuh saldo atau hitungan pribadi.
  bool get foreign => extra.containsKey('by');
  String get byName {
    final v = '${extra['by'] ?? ''}';
    return v.isEmpty ? 'anggota lain' : v;
  }

  /// Isi yang terakhir dibagikan (lihat sharedMark). Null bila belum pernah.
  String? get sharedAs => extra['shared_as'] as String?;
  set sharedAs(String? v) =>
      v == null ? extra.remove('shared_as') : extra['shared_as'] = v;

  /// Dihapus permanen dari Tempat sampah: isinya sudah kosong, tinggal penanda
  /// supaya perangkat lain ikut menghapusnya (lihat purgeTxns).
  bool get purged => deleted && extra['purged'] == true;

  /// Pasangan (kategori, jumlah) yang membentuk transaksi ini.
  List<(String?, int)> get parts {
    final sp = splits;
    if (sp.isEmpty) return [(categoryId, amount)];
    return [for (final x in sp) (x.categoryId, x.amount)];
  }

  static const _k = [
    'book_id',
    'kind',
    'amount',
    'category_id',
    'account_id',
    'to_account_id',
    'occurred_at',
    'memo',
    'bookmarked',
    'reimburse',
    'recurring_id',
  ];
  @override
  Json fields() => {
    'book_id': bookId,
    'kind': kind.name,
    'amount': amount,
    'category_id': categoryId,
    'account_id': accountId,
    'to_account_id': toAccountId,
    'occurred_at': occurredAt.toUtc().toIso8601String(),
    'memo': memo,
    'bookmarked': bookmarked,
    'reimburse': reimburse,
    'recurring_id': recurringId,
  };
  factory Txn.fromJson(Json j) => Txn(
    id: j['id'],
    bookId: j['book_id'],
    kind: TxKind.values.byName(j['kind']),
    amount: (j['amount'] as num).toInt(),
    categoryId: j['category_id'],
    accountId: j['account_id'],
    toAccountId: j['to_account_id'],
    occurredAt: DateTime.parse(j['occurred_at']).toLocal(),
    memo: j['memo'] ?? '',
    bookmarked: j['bookmarked'] ?? false,
    reimburse: (j['reimburse'] as num?)?.toInt() ?? 0,
    recurringId: j['recurring_id'],
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

/// Satu barang di struk. [price] adalah harga seluruhnya, bukan per buah.
class BoughtItem {
  BoughtItem(this.name, this.price, {this.qty = 1, this.categoryId});
  factory BoughtItem.fromJson(Map<Object?, Object?> j) => BoughtItem(
    '${j['name'] ?? ''}',
    (j['price'] as num?)?.toInt() ?? 0,
    qty: (j['qty'] as num?)?.toDouble() ?? 1,
    categoryId: j['cat'] as String?,
  );
  String name;
  int price;
  double qty;
  String? categoryId;

  /// Harga satu buah, untuk dibandingkan dengan belanja berikutnya.
  int get unit => qty > 0 ? (price / qty).round() : price;

  Json toJson() => {
    'name': name,
    'price': price,
    if (qty != 1) 'qty': qty,
    if (categoryId != null) 'cat': categoryId,
  };
}

class TxSplit {
  TxSplit(this.categoryId, this.amount);
  String categoryId;
  int amount;
  Json toJson() => {'category_id': categoryId, 'amount': amount};
  factory TxSplit.fromJson(Json j) =>
      TxSplit(j['category_id'], (j['amount'] as num?)?.toInt() ?? 0);
}

final _tagRe = RegExp(r'#([\p{L}\p{N}_-]+)', unicode: true);
List<String> tagsOf(String memo) =>
    {for (final m in _tagRe.allMatches(memo)) m.group(1)!.toLowerCase()}
        .toList();

class BudgetItem {
  BudgetItem(this.categoryId, this.limit);
  String categoryId;
  int limit;
  Json toJson() => {'category_id': categoryId, 'limit': limit};
  factory BudgetItem.fromJson(Json j) =>
      BudgetItem(j['category_id'], (j['limit'] as num?)?.toInt() ?? 0);
}

class Budget extends Entity {
  Budget({
    required super.id,
    this.bookId,
    required this.name,
    this.cycle = Cycle.month,
    required this.limit,
    this.startDate,
    this.endDate,
    List<BudgetItem>? items,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : items = items ?? [];
  String? bookId;
  String name;
  Cycle cycle;
  int limit;
  DateTime? startDate;
  DateTime? endDate;
  List<BudgetItem> items;

  /// Sisa anggaran periode lalu ditambahkan ke periode ini.
  bool get rollover => extra['rollover'] == true;
  set rollover(bool v) => extra['rollover'] = v;

  /// Jatah yang digeser dari atau ke anggaran lain, per awal periode.
  Map<String, int> get _shifts => {
    if (extra['shift'] case final Map m)
      for (final e in m.entries)
        if (e.value case final num v) '${e.key}': v.round(),
  };
  int shiftAt(DateTime start) => _shifts[ymd(start)] ?? 0;
  void addShift(DateTime start, int amount) {
    final all = _shifts;
    all[ymd(start)] = (all[ymd(start)] ?? 0) + amount;
    all.removeWhere((_, v) => v == 0);
    // Yang lama tidak dipakai lagi.
    final keep = (all.keys.toList()..sort()).reversed.take(3).toSet();
    all.removeWhere((k, _) => !keep.contains(k));
    all.isEmpty ? extra.remove('shift') : extra['shift'] = all;
  }

  static const _k = [
    'book_id',
    'name',
    'cycle',
    'amount_limit',
    'start_date',
    'end_date',
    'items',
  ];
  @override
  Json fields() => {
    'book_id': bookId,
    'name': name,
    'cycle': cycle.name,
    'amount_limit': limit,
    'start_date': startDate == null ? null : ymd(startDate!),
    'end_date': endDate == null ? null : ymd(endDate!),
    'items': items.map((e) => e.toJson()).toList(),
  };
  factory Budget.fromJson(Json j) => Budget(
    id: j['id'],
    bookId: j['book_id'],
    name: j['name'] ?? '',
    cycle: Cycle.values.byName(j['cycle'] ?? 'month'),
    limit: (j['amount_limit'] as num?)?.toInt() ?? 0,
    startDate: j['start_date'] == null ? null : parseYmd(j['start_date']),
    endDate: j['end_date'] == null ? null : parseYmd(j['end_date']),
    items: ((j['items'] as List?) ?? [])
        .map((e) => BudgetItem.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

class RecurringRule extends Entity {
  RecurringRule({
    required super.id,
    required this.bookId,
    this.kind = TxKind.expense,
    required this.amount,
    this.categoryId,
    this.accountId,
    this.frequency = Frequency.month,
    required this.nextDate,
    this.memo = '',
    int? anchorDay,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : anchorDay = anchorDay ?? nextDate.day;
  String bookId;
  TxKind kind;
  int amount;
  String? categoryId;
  String? accountId;
  Frequency frequency;
  DateTime nextDate;
  String memo;

  /// Kelipatan frekuensi, mis. setiap 6 bulan (uang semester). Minimal 1.
  int get every => ((extra['every'] as num?)?.toInt() ?? 1).clamp(1, 120);
  set every(int v) => v <= 1 ? extra.remove('every') : extra['every'] = v;

  /// Tanggal terakhir yang masih dicatat (null = tanpa batas).
  DateTime? get until =>
      extra['until'] is String ? DateTime.tryParse(extra['until']) : null;
  set until(DateTime? v) =>
      v == null ? extra.remove('until') : extra['until'] = ymd(v);

  /// Dijeda: tidak dicatat dan tidak dihitung sampai dilanjutkan.
  bool get paused => extra['paused'] == true;
  set paused(bool v) => v ? extra['paused'] = true : extra.remove('paused');

  /// Jumlahnya berubah-ubah (listrik, air): saat jatuh tempo ditanya dulu,
  /// tidak langsung dicatat. [amount] menjadi perkiraan dari yang terakhir.
  bool get ask => extra['ask'] == true;
  set ask(bool v) => v ? extra['ask'] = true : extra.remove('ask');

  /// Dompet tujuan untuk transfer rutin.
  String? get toAccountId => extra['to_account_id'] as String?;
  set toAccountId(String? v) =>
      v == null ? extra.remove('to_account_id') : extra['to_account_id'] = v;

  /// Jadwal berikutnya sudah melewati [until].
  bool get ended => switch (until) {
    final u? => dayOf(nextDate).isAfter(dayOf(u)),
    null => false,
  };

  /// Masih berjalan: ikut dicatat, diingatkan, dan dihitung.
  bool get active => !paused && !ended;

  /// Tanggal acuan untuk aturan bulanan/tahunan (mis. 31 tetap 31 walau Februari dipotong ke 28).
  int anchorDay;

  static const _k = [
    'book_id',
    'kind',
    'amount',
    'category_id',
    'account_id',
    'frequency',
    'next_date',
    'memo',
    'anchor_day',
  ];
  @override
  Json fields() => {
    'book_id': bookId,
    'kind': kind.name,
    'amount': amount,
    'category_id': categoryId,
    'account_id': accountId,
    'frequency': frequency.name,
    'next_date': ymd(nextDate),
    'memo': memo,
    'anchor_day': anchorDay,
  };
  factory RecurringRule.fromJson(Json j) => RecurringRule(
    id: j['id'],
    bookId: j['book_id'],
    kind: TxKind.values.byName(j['kind'] ?? 'expense'),
    amount: (j['amount'] as num).toInt(),
    categoryId: j['category_id'],
    accountId: j['account_id'],
    frequency: Frequency.values.byName(j['frequency'] ?? 'month'),
    nextDate: parseYmd(j['next_date']),
    memo: j['memo'] ?? '',
    anchorDay: (j['anchor_day'] as num?)?.toInt(),
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

/// Target tabungan: kumpulkan dana sampai [target], opsional dengan tenggat.
class Goal extends Entity {
  Goal({
    required super.id,
    required this.name,
    this.icon = 'target',
    this.color = 0xFF0CA678,
    required this.target,
    this.saved = 0,
    this.deadline,
    this.sort = 0,
    List<GoalDeposit>? deposits,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : deposits = deposits ?? [];
  String name;
  String icon;
  int color;
  int target;
  int saved;
  DateTime? deadline;
  int sort;
  List<GoalDeposit> deposits;

  bool get done => saved >= target && target > 0;

  /// Berapa uang target ini yang masih ada di tiap dompet.
  Map<String, int> get byAccount {
    final out = <String, int>{};
    for (final d in deposits) {
      final id = d.accountId;
      if (id != null) out[id] = (out[id] ?? 0) + d.amount;
    }
    // Penarikan boleh lebih besar dari setoran di dompet itu (uang lama).
    return out..removeWhere((_, v) => v <= 0);
  }

  static const _k = [
    'name',
    'icon',
    'color',
    'target',
    'saved',
    'deadline',
    'sort',
    'deposits',
  ];
  @override
  Json fields() => {
    'name': name,
    'icon': icon,
    'color': colorToHex(color),
    'target': target,
    'saved': saved,
    'deadline': deadline == null ? null : ymd(deadline!),
    'sort': sort,
    'deposits': deposits.map((d) => d.toJson()).toList(),
  };
  factory Goal.fromJson(Json j) => Goal(
    id: j['id'],
    name: j['name'] ?? '',
    icon: j['icon'] ?? 'target',
    color: hexToColor(j['color']),
    target: (j['target'] as num?)?.toInt() ?? 0,
    saved: (j['saved'] as num?)?.toInt() ?? 0,
    deadline: j['deadline'] == null ? null : parseYmd(j['deadline']),
    sort: j['sort'] ?? 0,
    deposits: ((j['deposits'] as List?) ?? [])
        .map((e) => GoalDeposit.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

class GoalDeposit {
  GoalDeposit(this.at, this.amount, {this.accountId});
  DateTime at;

  /// Dompet tempat uangnya disisihkan. Null = setoran lama atau uang yang
  /// sudah terkumpul sebelumnya.
  String? accountId;

  /// Positif = setor, negatif = tarik.
  int amount;
  Json toJson() => {'at': ymd(at), 'amount': amount, 'account_id': ?accountId};
  factory GoalDeposit.fromJson(Json j) => GoalDeposit(
    parseYmd(j['at']),
    (j['amount'] as num).toInt(),
    accountId: j['account_id'] as String?,
  );
}

enum DebtKind {
  owe,
  lend,
} // owe = saya berutang, lend = orang lain berutang ke saya

/// Utang & piutang ke orang lain, dicicil sampai lunas.
class Debt extends Entity {
  Debt({
    required super.id,
    required this.person,
    this.kind = DebtKind.owe,
    required this.amount,
    this.paid = 0,
    this.due,
    this.memo = '',
    DateTime? startDate,
    List<GoalDeposit>? payments,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : startDate = startDate ?? DateTime.now(),
       payments = payments ?? [];
  String person;
  DebtKind kind;
  int amount;
  int paid;
  DateTime? due;
  String memo;
  DateTime startDate;
  List<GoalDeposit> payments;

  int get remaining => (amount - paid).clamp(0, amount);

  /// Cicilan bertenor (kredit motor, HP, KPR): jumlah bulan, nominal per bulan,
  /// tanggal bayar, dan barang yang dikredit. Disimpan di [extra].
  int get tenor => (extra['tenor'] as num?)?.toInt() ?? 0;
  set tenor(int v) => v <= 0 ? extra.remove('tenor') : extra['tenor'] = v;
  int get installment => (extra['installment'] as num?)?.toInt() ?? 0;
  set installment(int v) =>
      v <= 0 ? extra.remove('installment') : extra['installment'] = v;
  int get payDay => (extra['pay_day'] as num?)?.toInt() ?? startDate.day;
  set payDay(int v) => extra['pay_day'] = v.clamp(1, 31);
  bool get isInstallment => tenor > 0 && installment > 0;

  /// Jenis liabilitas (KPR, pinjaman bank, dan lainnya), lihat loanKinds di
  /// domain/asset.dart. Kosong = belum dipilih.
  String get loanKind => extra['loan_kind'] as String? ?? '';
  set loanKind(String v) =>
      v.isEmpty ? extra.remove('loan_kind') : extra['loan_kind'] = v;

  /// Pokok pinjaman cicilan, tanpa bunga. 0 = belum diisi.
  int get principal => (extra['principal'] as num?)?.toInt() ?? 0;
  set principal(int v) =>
      v <= 0 ? extra.remove('principal') : extra['principal'] = v;

  /// Berapa kali cicilan sudah dibayar.
  int get paidCount =>
      isInstallment ? (paid / installment).floor().clamp(0, tenor) : 0;
  bool get settled => paid >= amount && amount > 0;

  static const _k = [
    'person',
    'kind',
    'amount',
    'paid',
    'due',
    'memo',
    'start_date',
    'payments',
  ];
  @override
  Json fields() => {
    'person': person,
    'kind': kind.name,
    'amount': amount,
    'paid': paid,
    'due': due == null ? null : ymd(due!),
    'memo': memo,
    'start_date': ymd(startDate),
    'payments': payments.map((d) => d.toJson()).toList(),
  };
  factory Debt.fromJson(Json j) => Debt(
    id: j['id'],
    person: j['person'] ?? '',
    kind: DebtKind.values.byName(j['kind'] ?? 'owe'),
    amount: (j['amount'] as num?)?.toInt() ?? 0,
    paid: (j['paid'] as num?)?.toInt() ?? 0,
    due: j['due'] == null ? null : parseYmd(j['due']),
    memo: j['memo'] ?? '',
    startDate: j['start_date'] == null ? null : parseYmd(j['start_date']),
    payments: ((j['payments'] as List?) ?? [])
        .map((e) => GoalDeposit.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

/// Pengaturan perangkat.
/// Kartu yang bisa diatur di Beranda (urutan bawaan), dengan namanya.
const homeCards = {
  'quick': 'Pintasan',
  'due': 'Perlu diurus',
  'recent': 'Transaksi terbaru',
  'insight': 'Insight bulan ini',
  'forecast': 'Perkiraan saldo',
  'bills': 'Tagihan mendatang',
  'budgets': 'Anggaran',
  'nospend': 'Hari tanpa belanja',
};

class Settings {
  String theme = 'system'; // system | light | dark
  String currencySymbol = 'Rp';
  bool showSymbol = true;
  bool thousandsSeparator = true;
  int monthStart = 1;
  int weekStart = DateTime.monday; // 1..7
  String pin = '';
  bool hideAmounts = false;
  bool haptics = true;
  String? selectedBookId; // null = semua
  bool biometric = false;
  bool remindDaily = false;
  int remindHour = 20;
  bool remindBills = true;
  bool autoBackup = true;
  String? lastBackup; // yyyy-mm-dd
  int goldPrice = 0; // harga emas per gram untuk nisab zakat
  Json extra = {}; // penanda migrasi dan kolom versi lain

  /// Tema (lihat `palettes`), latar hitam pekat, dan gaya ikon. Tema yang sudah
  /// tidak ada (dari versi atau cadangan lama) menjadi tema bawaan.
  String get palette => switch (extra['palette']) {
    'jepang' => 'jepang',
    'jawa' => 'jawa',
    _ => 'lukisan',
  };
  set palette(String v) => extra['palette'] = v;
  bool get tabColors => extra['tabColors'] as bool? ?? true;
  set tabColors(bool v) => extra['tabColors'] = v;
  bool get amoled => extra['amoled'] as bool? ?? false;
  set amoled(bool v) => extra['amoled'] = v;
  String get iconStyle => extra['iconStyle'] as String? ?? 'illus';
  set iconStyle(String v) => extra['iconStyle'] = v;

  /// Mode sederhana: sembunyikan fitur lanjutan (usaha, kendaraan, zakat,
  /// tantangan, bot Telegram, asisten) supaya aplikasi terasa ringan.
  bool get simple => extra['simple'] as bool? ?? false;
  set simple(bool v) => extra['simple'] = v;

  /// Urutan kartu Beranda dan kartu yang disembunyikan.
  /// Foto struk ikut disimpan ke berkas cadangan dan Google Drive.
  bool get backupPhotos => extra['backup_photos'] as bool? ?? true;
  set backupPhotos(bool v) => extra['backup_photos'] = v;

  List<String> get homeOrder {
    final saved = (extra['home_order'] as List?)?.cast<String>() ?? const [];
    return [
      ...saved.where(homeCards.containsKey),
      ...homeCards.keys.where((k) => !saved.contains(k)),
    ];
  }

  set homeOrder(List<String> v) => extra['home_order'] = v;
  Set<String> get homeHidden => {
    ...?(extra['home_hidden'] as List?)?.cast<String>(),
  };
  set homeHidden(Set<String> v) => extra['home_hidden'] = v.toList();

  /// Tahun kilas balik yang ajakannya sudah ditutup di Beranda.
  int get recapHidden => (extra['recap_hidden'] as num?)?.toInt() ?? 0;
  set recapHidden(int v) => extra['recap_hidden'] = v;

  /// Awal bulan (yyyy-mm-dd) yang laporan levelnya sudah ditutup di Beranda.
  String get levelHidden => extra['level_hidden'] as String? ?? '';
  set levelHidden(String v) => extra['level_hidden'] = v;

  /// Notifikasi laporan level boros atau hemat di hari terakhir bulan.
  bool get remindLevel => extra['remind_level'] as bool? ?? true;
  set remindLevel(bool v) => extra['remind_level'] = v;

  /// Foto struk ikut sinkron antar perangkat.
  bool get syncPhotos => extra['sync_photos'] == true;
  set syncPhotos(bool v) => extra['sync_photos'] = v;

  /// Notifikasi saat anggaran terpakai 80% dan saat habis.
  bool get remindBudget => extra['remind_budget'] as bool? ?? true;
  set remindBudget(bool v) => extra['remind_budget'] = v;

  /// Pengingat yang ditunda: kunci pengingat -> tanggal tampil lagi.
  Map<String, DateTime> get snoozed => {
    for (final e in ((extra['snoozed'] as Map?) ?? const {}).entries)
      '${e.key}': ?DateTime.tryParse('${e.value}'),
  };
  set snoozed(Map<String, DateTime> v) => v.isEmpty
      ? extra.remove('snoozed')
      : extra['snoozed'] = {for (final e in v.entries) e.key: ymd(e.value)};

  /// Susunan investasi yang diinginkan: jenis aset ke persen, jumlahnya 100.
  /// Kosong = belum diatur.
  Map<String, int> get investMix => {
    for (final e in (extra['invest_mix'] as Map? ?? const {}).entries)
      if (e.value case final num v when v > 0) '${e.key}': v.toInt(),
  };
  set investMix(Map<String, int> v) =>
      v.isEmpty ? extra.remove('invest_mix') : extra['invest_mix'] = {...v};

  /// Bunga pembanding (persen per tahun, setelah pajak); 0 = belum diisi.
  double get investBench => (extra['invest_bench'] as num?)?.toDouble() ?? 0;
  set investBench(double v) =>
      v <= 0 ? extra.remove('invest_bench') : extra['invest_bench'] = v;

  /// Kurs di lembar mata uang asing langsung diambil dari internet.
  bool get autoRate => extra['auto_rate'] == true;
  set autoRate(bool v) => extra['auto_rate'] = v;

  /// Notifikasi batas lapor SPT Tahunan.
  bool get remindTax => extra['remind_tax'] as bool? ?? false;
  set remindTax(bool v) => extra['remind_tax'] = v;

  /// Pesanan kasir yang ditahan di perangkat ini.
  List<HeldOrder> get heldOrders => [
    for (final h in (extra['pos_held'] as List?) ?? const [])
      HeldOrder.fromJson(Map<String, dynamic>.from(h as Map)),
  ];
  set heldOrders(List<HeldOrder> v) => v.isEmpty
      ? extra.remove('pos_held')
      : extra['pos_held'] = [for (final h in v) h.toJson()];

  /// Akun pembayaran yang terakhir dipakai di kasir.
  String? get posAccount => extra['pos_account'] as String?;
  set posAccount(String? v) =>
      v == null ? extra.remove('pos_account') : extra['pos_account'] = v;

  /// Modal awal laci kasir per buku usaha.
  int posFloat(String bookId) =>
      ((extra['pos_float'] as Map?)?[bookId] as num?)?.toInt() ?? 0;
  void setPosFloat(String bookId, int v) =>
      extra['pos_float'] = {...?(extra['pos_float'] as Map?), bookId: v};

  /// Efek suara kecil (koin saat menyimpan, sorak saat target tercapai).
  bool get sounds => extra['sounds'] as bool? ?? true;
  set sounds(bool v) => extra['sounds'] = v;
  bool get onboarded => extra['onboarded'] as bool? ?? false;
  set onboarded(bool v) => extra['onboarded'] = v;

  /// Kunci otomatis setelah ditinggal sekian detik (0 = segera,
  /// -1 = hanya saat aplikasi dibuka). Bawaan 1 menit.
  int get lockAfter => (extra['lockAfter'] as num?)?.toInt() ?? 60;
  set lockAfter(int v) => extra['lockAfter'] = v;

  /// Minta PIN/biometrik lagi sebelum ekspor, hapus semua data, dsb.
  bool get confirmSensitive => extra['confirmSensitive'] as bool? ?? true;
  set confirmSensitive(bool v) => extra['confirmSensitive'] = v;

  /// Peringatkan bila catatan tampak berisi PIN atau kata sandi.
  bool get secretWarn => extra['secretWarn'] as bool? ?? true;
  set secretWarn(bool v) => extra['secretWarn'] = v;

  Json toJson() => {
    ...extra,
    'theme': theme,
    'currencySymbol': currencySymbol,
    'showSymbol': showSymbol,
    'thousandsSeparator': thousandsSeparator,
    'monthStart': monthStart,
    'weekStart': weekStart,
    'pin': pin,
    'hideAmounts': hideAmounts,
    'haptics': haptics,
    'selectedBookId': selectedBookId,
    'biometric': biometric,
    'remindDaily': remindDaily,
    'remindHour': remindHour,
    'remindBills': remindBills,
    'autoBackup': autoBackup,
    'lastBackup': lastBackup,
    'goldPrice': goldPrice,
  };
  static Settings fromJson(Json? j) {
    final s = Settings();
    if (j == null) return s;
    s.extra = Map<String, dynamic>.from(j);
    s.theme = j['theme'] ?? s.theme;
    s.currencySymbol = j['currencySymbol'] ?? s.currencySymbol;
    s.showSymbol = j['showSymbol'] ?? s.showSymbol;
    s.thousandsSeparator = j['thousandsSeparator'] ?? s.thousandsSeparator;
    s.monthStart = j['monthStart'] ?? s.monthStart;
    s.weekStart = j['weekStart'] ?? s.weekStart;
    s.pin = j['pin'] ?? '';
    s.hideAmounts = j['hideAmounts'] ?? false;
    s.haptics = j['haptics'] ?? true;
    s.selectedBookId = j['selectedBookId'];
    s.biometric = j['biometric'] ?? false;
    s.remindDaily = j['remindDaily'] ?? false;
    s.remindHour = j['remindHour'] ?? 20;
    s.remindBills = j['remindBills'] ?? true;
    s.autoBackup = j['autoBackup'] ?? true;
    s.lastBackup = j['lastBackup'];
    s.goldPrice = j['goldPrice'] ?? 0;
    return s;
  }
}

String two(int n) => n.toString().padLeft(2, '0');

/// Tengah malam (waktu lokal) pada tanggal [d].
///
/// Membuat DateTime lokal cukup mahal (tiap kali membaca zona waktu dari
/// sistem), padahal ribuan transaksi hanya punya ratusan tanggal berbeda,
/// jadi hasilnya disimpan.
DateTime dayOf(DateTime d) {
  final k = d.year * 512 + d.month * 32 + d.day;
  final hit = _dayCache[k];
  if (hit != null) return hit;
  if (_dayCache.length > 20000) _dayCache.clear();
  return _dayCache[k] = DateTime(d.year, d.month, d.day);
}

final _dayCache = <int, DateTime>{};

String ymd(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
DateTime parseYmd(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

String colorToHex(int c) =>
    '#${(c & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
int hexToColor(Object? v) {
  if (v is int) return v;
  final s = (v as String? ?? '#e5e5e5').replaceAll('#', '');
  return 0xFF000000 | int.parse(s, radix: 16);
}

enum VehicleKind { motor, car }

/// Kendaraan pribadi: jadwal pajak tahunan, STNK 5 tahunan, dan servis berkala.
/// Biaya (bensin, servis, part, pajak) adalah transaksi yang ditandai [Txn.vehicleId].
class Vehicle extends Entity {
  Vehicle({
    required super.id,
    required this.name,
    this.kind = VehicleKind.motor,
    this.plate = '',
    this.color = 0xFF1C7ED6,
    this.taxDue,
    this.plateDue,
    this.odometer = 0,
    int? serviceKm,
    int? serviceMonths,
    this.lastServiceAt,
    this.lastServiceKm,
    this.debtId,
    this.sort = 0,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : serviceKm = serviceKm ?? (kind == VehicleKind.motor ? 2000 : 5000),
       serviceMonths = serviceMonths ?? (kind == VehicleKind.motor ? 2 : 6);
  String name;
  VehicleKind kind;
  String plate;
  int color;

  /// Pajak tahunan (tanggal di STNK).
  DateTime? taxDue;

  /// Ganti plat / STNK 5 tahunan.
  DateTime? plateDue;
  int odometer;
  int serviceKm;
  int serviceMonths;
  DateTime? lastServiceAt;
  int? lastServiceKm;

  /// Utang cicilan yang terkait (kalau kendaraan masih kredit).
  String? debtId;
  int sort;

  static const _k = [
    'name',
    'kind',
    'plate',
    'color',
    'tax_due',
    'plate_due',
    'odometer',
    'service_km',
    'service_months',
    'last_service_at',
    'last_service_km',
    'debt_id',
    'sort',
  ];
  @override
  Json fields() => {
    'name': name,
    'kind': kind.name,
    'plate': plate,
    'color': colorToHex(color),
    'tax_due': taxDue == null ? null : ymd(taxDue!),
    'plate_due': plateDue == null ? null : ymd(plateDue!),
    'odometer': odometer,
    'service_km': serviceKm,
    'service_months': serviceMonths,
    'last_service_at': lastServiceAt == null ? null : ymd(lastServiceAt!),
    'last_service_km': lastServiceKm,
    'debt_id': debtId,
    'sort': sort,
  };
  factory Vehicle.fromJson(Json j) => Vehicle(
    id: j['id'],
    name: j['name'] ?? '',
    kind: VehicleKind.values.asNameMap()[j['kind']] ?? VehicleKind.motor,
    plate: j['plate'] ?? '',
    color: hexToColor(j['color']),
    taxDue: j['tax_due'] == null ? null : parseYmd(j['tax_due']),
    plateDue: j['plate_due'] == null ? null : parseYmd(j['plate_due']),
    odometer: (j['odometer'] as num?)?.toInt() ?? 0,
    serviceKm: (j['service_km'] as num?)?.toInt(),
    serviceMonths: (j['service_months'] as num?)?.toInt(),
    lastServiceAt: j['last_service_at'] == null
        ? null
        : parseYmd(j['last_service_at']),
    lastServiceKm: (j['last_service_km'] as num?)?.toInt(),
    debtId: j['debt_id'],
    sort: j['sort'] ?? 0,
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

// ================================================================ usaha / UMKM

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
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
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
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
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
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

enum ChallengeKind {
  /// Kumpulkan [Challenge.target] hari tanpa belanja dalam [Challenge.days] hari.
  nospend,

  /// Belanja kategori tertentu tidak lebih dari [Challenge.amount].
  catcap,

  /// Belanja setiap hari tidak lebih dari [Challenge.amount].
  dailycap,

  /// Pemasukan dikurangi pengeluaran minimal [Challenge.amount].
  save,
}

/// Tantangan hemat yang dipilih pengguna, berlaku [days] hari sejak [start].
class Challenge extends Entity {
  Challenge({
    required super.id,
    required this.kind,
    required this.title,
    required this.start,
    required this.days,
    this.amount = 0,
    this.target = 0,
    this.categoryId,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  });
  ChallengeKind kind;
  String title;
  DateTime start; // tanggal (lokal) hari pertama
  int days;
  int amount;
  int target;
  String? categoryId;

  DateTime get end => DateTime(start.year, start.month, start.day + days - 1);

  /// Saat tantangan dibuat (UTC). Transaksi hari pertama yang tercatat sebelum
  /// ini tidak dihitung. Null untuk tantangan lama.
  DateTime? get since => DateTime.tryParse(extra['since'] as String? ?? '');
  set since(DateTime? v) => v == null
      ? extra.remove('since')
      : extra['since'] = v.toUtc().toIso8601String();

  static const _k = [
    'kind',
    'title',
    'start',
    'days',
    'amount',
    'target',
    'category_id',
  ];
  @override
  Json fields() => {
    'kind': kind.name,
    'title': title,
    'start': ymd(start),
    'days': days,
    'amount': amount,
    'target': target,
    'category_id': categoryId,
  };
  factory Challenge.fromJson(Json j) => Challenge(
    id: j['id'],
    kind: ChallengeKind.values.asNameMap()[j['kind']] ?? ChallengeKind.save,
    title: j['title'] ?? '',
    start: parseYmd(j['start']),
    days: (j['days'] as num?)?.toInt() ?? 7,
    amount: (j['amount'] as num?)?.toInt() ?? 0,
    target: (j['target'] as num?)?.toInt() ?? 0,
    categoryId: j['category_id'],
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

// ---------------------------------------------------------------- investasi

enum TradeKind {
  buy,
  sell,
  income,

  /// Unit tambahan tanpa membayar: saham bonus, dividen saham, staking.
  bonus,

  /// Pecah atau gabung saham: jumlah unit dikali [InvestTrade.ratio].
  split,
}

/// Satu catatan jual/beli/hasil investasi. Bila uangnya keluar-masuk dompet,
/// transaksinya memakai [id] yang sama (lihat data/invest_ops.dart).
class InvestTrade {
  InvestTrade({
    required this.id,
    required this.kind,
    required this.at,
    this.qty = 0,
    required this.amount,
    this.fee = 0,
    this.note = '',
    this.ratio = 1,
    this.fx,
  });
  final String id;
  TradeKind kind;
  DateTime at;

  /// Jumlah unit (gram, lembar, unit penyertaan); 0 untuk hasil.
  double qty;

  /// Nilai barangnya dalam rupiah, belum termasuk biaya.
  int amount;
  int fee;
  String note;

  /// Pecah saham: 1 lembar menjadi [ratio] lembar (di bawah 1 = digabung).
  double ratio;

  /// Kurs rupiah saat transaksi, untuk aset bermata uang asing.
  double? fx;

  /// Benar bila ada uang yang berpindah.
  bool get hasMoney => kind.index <= TradeKind.income.index;

  /// Harga per unit saat transaksi.
  double get price => qty <= 0 ? 0 : amount / qty;

  /// Uang yang benar-benar keluar (beli) atau masuk (jual, hasil).
  int get cash => kind == TradeKind.buy ? amount + fee : amount - fee;

  Json toJson() => {
    'id': id,
    'kind': kind.name,
    'at': ymd(at),
    'qty': qty,
    'amount': amount,
    'fee': fee,
    'note': note,
    if (ratio != 1) 'ratio': ratio,
    'fx': ?fx,
  };
  factory InvestTrade.fromJson(Json j) => InvestTrade(
    id: j['id'] as String,
    kind: TradeKind.values.asNameMap()[j['kind']] ?? TradeKind.buy,
    at: parseYmd(j['at'] as String),
    qty: (j['qty'] as num?)?.toDouble() ?? 0,
    amount: (j['amount'] as num?)?.toInt() ?? 0,
    fee: (j['fee'] as num?)?.toInt() ?? 0,
    note: j['note'] as String? ?? '',
    ratio: switch (j['ratio']) {
      final num v when v > 0 && v.isFinite => v.toDouble(),
      _ => 1,
    },
    fx: (j['fx'] as num?)?.toDouble(),
  );
}

/// Harga per unit pada satu tanggal, diisi sendiri oleh pengguna.
class PricePoint {
  PricePoint(this.at, this.price, {this.fx});
  final DateTime at;

  /// Selalu dalam rupiah. [fx] = kurs yang dipakai bila asetnya berharga
  /// mata uang asing.
  final double price;
  final double? fx;
}

/// Satu aset investasi: emas, reksa dana, saham, deposito, dan lainnya.
class Investment extends Entity {
  Investment({
    required super.id,
    required this.name,
    this.kind = 'gold',
    List<InvestTrade>? trades,
    List<PricePoint>? prices,
    this.due,
    this.note = '',
    this.sort = 0,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : trades = trades ?? [],
       prices = prices ?? [];
  String name;

  /// Kunci jenis, lihat investKinds di domain/invest.dart.
  String kind;
  List<InvestTrade> trades;
  List<PricePoint> prices;

  /// Jatuh tempo (deposito, obligasi).
  DateTime? due;
  String note;
  int sort;

  /// Emas: harganya diisi sendiri tiap hari dari harga emas dunia.
  bool get followGold => extra['follow_gold'] == true;
  set followGold(bool v) =>
      v ? extra['follow_gold'] = true : extra.remove('follow_gold');

  /// Kripto: harganya diisi sendiri tiap hari dari pasar Indodax ([code]).
  bool get followCoin => extra['follow_coin'] == true;
  set followCoin(bool v) =>
      v ? extra['follow_coin'] = true : extra.remove('follow_coin');

  /// Kode di bursa: "BBCA", "BTC".
  String get code => extra['code'] as String? ?? '';
  set code(String v) =>
      v.isEmpty ? extra.remove('code') : extra['code'] = v.toUpperCase();

  /// Dompet tempat aset ini disimpan (akun sekuritas, aplikasi, bank).
  String? get accountId => extra['account_id'] as String?;
  set accountId(String? v) =>
      v == null ? extra.remove('account_id') : extra['account_id'] = v;

  /// Mata uang harganya; null = rupiah.
  String? get currency => extra['currency'] as String?;
  set currency(String? v) => v == null || v == 'IDR'
      ? extra.remove('currency')
      : extra['currency'] = v;

  void _number(String k, num v) => v <= 0 ? extra.remove(k) : extra[k] = v;

  /// Bunga atau kupon, persen per tahun sebelum pajak (0 = tidak diisi).
  double get rate => (extra['rate'] as num?)?.toDouble() ?? 0;
  set rate(double v) => _number('rate', v);

  /// Potongan pajak bunga dalam persen; null = tarif umum jenisnya.
  double? get taxPct => (extra['tax_pct'] as num?)?.toDouble();
  set taxPct(double? v) =>
      v == null ? extra.remove('tax_pct') : extra['tax_pct'] = v;

  /// Bunga dibayar tiap berapa bulan (0 = sekaligus saat jatuh tempo).
  int get payEvery => (extra['pay_every'] as num?)?.toInt() ?? 0;
  set payEvery(int v) => _number('pay_every', v);

  /// Diperpanjang otomatis tiap berapa bulan (ARO); 0 = tidak.
  int get rollMonths => (extra['roll'] as num?)?.toInt() ?? 0;
  set rollMonths(int v) => _number('roll', v);

  /// Harga per unit (rupiah) untuk diingatkan: ambil untung dan batas rugi.
  double get priceHigh => (extra['price_high'] as num?)?.toDouble() ?? 0;
  set priceHigh(double v) => _number('price_high', v);
  double get priceLow => (extra['price_low'] as num?)?.toDouble() ?? 0;
  set priceLow(double v) => _number('price_low', v);

  /// Nabung rutin: nominal tiap bulan pada tanggal [planDay].
  int get planAmount => (extra['plan_amount'] as num?)?.toInt() ?? 0;
  set planAmount(int v) => _number('plan_amount', v);
  int get planDay => ((extra['plan_day'] as num?)?.toInt() ?? 1).clamp(1, 31);
  set planDay(int v) => _number('plan_day', v);

  /// Hari rencananya dibuat; jadwal sebelum itu tidak dianggap terlewat.
  DateTime? get planSince => DateTime.tryParse('${extra['plan_since']}');
  set planSince(DateTime? v) =>
      v == null ? extra.remove('plan_since') : extra['plan_since'] = ymd(v);

  static const _k = ['name', 'kind', 'trades', 'prices', 'due', 'note', 'sort'];
  @override
  Json fields() => {
    'name': name,
    'kind': kind,
    'trades': [for (final t in trades) t.toJson()],
    'prices': [
      for (final p in prices) {'at': ymd(p.at), 'price': p.price, 'fx': ?p.fx},
    ],
    'due': due == null ? null : ymd(due!),
    'note': note,
    'sort': sort,
  };
  factory Investment.fromJson(Json j) => Investment(
    id: j['id'],
    name: j['name'] ?? '',
    kind: j['kind'] ?? 'other',
    trades: [
      for (final x in j['trades'] as List? ?? const [])
        InvestTrade.fromJson(Json.from(x as Map)),
    ],
    prices: [
      for (final x in j['prices'] as List? ?? const [])
        PricePoint(
          parseYmd((x as Map)['at'] as String),
          (x['price'] as num).toDouble(),
          fx: (x['fx'] as num?)?.toDouble(),
        ),
    ],
    due: j['due'] == null ? null : parseYmd(j['due']),
    note: j['note'] ?? '',
    sort: j['sort'] ?? 0,
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

// ---------------------------------------------------------------- aset milik sendiri

/// Cara nilai barang berubah dari waktu ke waktu.
enum AssetTrend {
  /// Turun sama rata tiap bulan sampai nilai sisa (garis lurus).
  straight,

  /// Turun cepat di awal, lalu melambat (saldo menurun).
  declining,

  /// Tetap, sampai nilainya diperbarui sendiri.
  flat,

  /// Naik sekian persen setahun, mis. tanah.
  rising;

  bool get falls => this == straight || this == declining;
}

/// Barang atau properti yang dimiliki: HP, laptop, motor, rumah, dan lainnya.
/// Nilainya dihitung dari harga beli (lihat domain/asset.dart), jadi tidak ada
/// transaksi yang dibuat saat mencatatnya.
class OwnedAsset extends Entity {
  OwnedAsset({
    required super.id,
    required this.name,
    this.kind = 'other',
    required this.cost,
    DateTime? boughtAt,
    this.trend = AssetTrend.straight,
    this.lifeMonths = 60,
    this.residual = 0,
    this.growth = 0,
    List<PricePoint>? appraisals,
    this.debtId,
    this.vehicleId,
    this.note = '',
    this.endedAt,
    this.soldFor,
    this.saleTxnId,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : boughtAt = boughtAt ?? DateTime.now(),
       appraisals = appraisals ?? [];
  String name;

  /// Kunci jenis, lihat assetKinds di domain/asset.dart.
  String kind;
  int cost;
  DateTime boughtAt;
  AssetTrend trend;

  /// Perkiraan umur pakai sejak dibeli.
  int lifeMonths;

  /// Nilai sisa di akhir umur pakai.
  int residual;

  /// Kenaikan per tahun dalam persen, untuk [AssetTrend.rising].
  double growth;

  /// Nilai yang diisi sendiri pada satu tanggal, mis. harga pasaran bekas.
  /// Penyusutan berikutnya dihitung dari nilai terakhir.
  List<PricePoint> appraisals;

  /// Utang yang membiayai barang ini.
  String? debtId;

  /// Kendaraan yang sama di Rencana (pajak dan servisnya dicatat di sana).
  String? vehicleId;
  String note;

  /// Tanggal dijual, rusak, atau hilang. Null = masih dimiliki.
  DateTime? endedAt;

  /// Harga jual; null bila tidak dijual (rusak, hilang, diberikan).
  int? soldFor;
  String? saleTxnId;

  /// Akhir garansi; diingatkan dua minggu sebelumnya.
  DateTime? get warranty => switch (extra['warranty']) {
    final String s => parseYmd(s),
    _ => null,
  };
  set warranty(DateTime? v) =>
      v == null ? extra.remove('warranty') : extra['warranty'] = ymd(v);

  static const _k = [
    'name',
    'kind',
    'cost',
    'bought_at',
    'trend',
    'life_months',
    'residual',
    'growth',
    'appraisals',
    'debt_id',
    'vehicle_id',
    'note',
    'ended_at',
    'sold_for',
    'sale_txn_id',
  ];
  @override
  Json fields() => {
    'name': name,
    'kind': kind,
    'cost': cost,
    'bought_at': ymd(boughtAt),
    'trend': trend.name,
    'life_months': lifeMonths,
    'residual': residual,
    'growth': growth,
    'appraisals': [
      for (final p in appraisals) {'at': ymd(p.at), 'price': p.price},
    ],
    'debt_id': debtId,
    'vehicle_id': vehicleId,
    'note': note,
    'ended_at': endedAt == null ? null : ymd(endedAt!),
    'sold_for': soldFor,
    'sale_txn_id': saleTxnId,
  };
  factory OwnedAsset.fromJson(Json j) => OwnedAsset(
    id: j['id'],
    name: j['name'] ?? '',
    kind: j['kind'] ?? 'other',
    cost: (j['cost'] as num?)?.toInt() ?? 0,
    boughtAt: j['bought_at'] == null ? null : parseYmd(j['bought_at']),
    trend: AssetTrend.values.asNameMap()[j['trend']] ?? AssetTrend.flat,
    lifeMonths: (j['life_months'] as num?)?.toInt() ?? 60,
    residual: (j['residual'] as num?)?.toInt() ?? 0,
    growth: (j['growth'] as num?)?.toDouble() ?? 0,
    appraisals: [
      for (final x in j['appraisals'] as List? ?? const [])
        PricePoint(
          parseYmd((x as Map)['at'] as String),
          (x['price'] as num).toDouble(),
        ),
    ],
    debtId: j['debt_id'],
    vehicleId: j['vehicle_id'],
    note: j['note'] ?? '',
    endedAt: j['ended_at'] == null ? null : parseYmd(j['ended_at']),
    soldFor: (j['sold_for'] as num?)?.toInt(),
    saleTxnId: j['sale_txn_id'],
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

// ---------------------------------------------------------------- keinginan

enum WishStatus { waiting, bought, skipped }

/// Barang yang ingin dibeli. Ditahan [waitDays] hari dulu supaya keputusan
/// belinya tidak buru-buru.
class Wish extends Entity {
  Wish({
    required super.id,
    required this.name,
    required this.price,
    this.waitDays = 7,
    DateTime? createdAt,
    this.status = WishStatus.waiting,
    this.decidedAt,
    this.categoryId,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : createdAt = createdAt ?? DateTime.now();
  String name;
  int price;
  int waitDays;
  DateTime createdAt;
  WishStatus status;
  DateTime? decidedAt;
  String? categoryId;

  /// Hari pertama boleh diputuskan.
  DateTime get readyAt =>
      DateTime(createdAt.year, createdAt.month, createdAt.day + waitDays);

  static const _k = [
    'name',
    'price',
    'wait_days',
    'created_at',
    'status',
    'decided_at',
    'category_id',
  ];
  @override
  Json fields() => {
    'name': name,
    'price': price,
    'wait_days': waitDays,
    'created_at': ymd(createdAt),
    'status': status.name,
    'decided_at': decidedAt == null ? null : ymd(decidedAt!),
    'category_id': categoryId,
  };
  factory Wish.fromJson(Json j) => Wish(
    id: j['id'],
    name: j['name'] ?? '',
    price: (j['price'] as num?)?.toInt() ?? 0,
    waitDays: (j['wait_days'] as num?)?.toInt() ?? 7,
    createdAt: j['created_at'] == null ? null : parseYmd(j['created_at']),
    status: WishStatus.values.asNameMap()[j['status']] ?? WishStatus.waiting,
    decidedAt: j['decided_at'] == null ? null : parseYmd(j['decided_at']),
    categoryId: j['category_id'],
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

/// Aturan buatan sendiri: catatan yang memuat salah satu kata di [match] diberi
/// kategori, dompet, dan tag ini.
class AutoRule extends Entity {
  AutoRule({
    required super.id,
    required this.match,
    this.kind = TxKind.expense,
    this.categoryId,
    this.accountId,
    this.tag = '',
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  });

  /// Kata atau frasa, dipisah koma: "indomaret, alfamart".
  String match;
  TxKind kind;
  String? categoryId;
  String? accountId;

  /// Tanpa tanda pagar.
  String tag;

  static const _k = ['match', 'kind', 'category_id', 'account_id', 'tag'];
  @override
  Json fields() => {
    'match': match,
    'kind': kind.name,
    'category_id': categoryId,
    'account_id': accountId,
    'tag': tag,
  };
  factory AutoRule.fromJson(Json j) => AutoRule(
    id: j['id'],
    match: j['match'] ?? '',
    kind: TxKind.values.asNameMap()[j['kind']] ?? TxKind.expense,
    categoryId: j['category_id'],
    accountId: j['account_id'],
    tag: j['tag'] ?? '',
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

/// Arisan: iuran tetap tiap putaran, satu anggota dapat semuanya. Banyaknya
/// putaran sama dengan banyaknya anggota.
class Arisan extends Entity {
  Arisan({
    required super.id,
    required this.name,
    required this.amount,
    List<String>? members,
    List<int>? winners,
    DateTime? startDate,
    this.frequency = Frequency.month,
    this.every = 1,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : members = members ?? ['Aku'],
       winners = winners ?? [],
       startDate = startDate ?? DateTime.now();
  String name;

  /// Iuran per orang tiap putaran.
  int amount;

  /// Nama anggota; yang pertama selalu diri sendiri.
  List<String> members;

  /// Indeks anggota yang sudah dapat, urut putaran.
  List<int> winners;
  DateTime startDate;
  Frequency frequency;
  int every;

  int get pot => amount * members.length;
  bool get done => winners.length >= members.length;

  static const _k = [
    'name',
    'amount',
    'members',
    'winners',
    'start_date',
    'frequency',
    'every',
  ];
  @override
  Json fields() => {
    'name': name,
    'amount': amount,
    'members': members,
    'winners': winners,
    'start_date': ymd(startDate),
    'frequency': frequency.name,
    'every': every,
  };
  factory Arisan.fromJson(Json j) {
    final members = [for (final m in (j['members'] as List?) ?? const []) '$m'];
    return Arisan(
      id: j['id'],
      name: j['name'] ?? '',
      amount: (j['amount'] as num?)?.toInt() ?? 0,
      members: members.isEmpty ? null : members,
      winners: [
        for (final w in (j['winners'] as List?) ?? const [])
          if ((w as num) >= 0 && w < members.length) w.toInt(),
      ],
      startDate: j['start_date'] == null ? null : parseYmd(j['start_date']),
      frequency:
          Frequency.values.asNameMap()[j['frequency']] ?? Frequency.month,
      every: ((j['every'] as num?)?.toInt() ?? 1).clamp(1, 60),
      updatedAt: _ts(j['updated_at']),
      deleted: j['deleted'] ?? false,
      dirty: j['dirty'] ?? false,
      extra: _extra(j, _k),
    );
  }
}

/// Satu kantong di dalam dompet.
class Pocket {
  const Pocket({
    required this.id,
    required this.name,
    this.icon = 'piggy',
    this.amount = 0,
    this.target = 0,
  });
  final String id, name, icon;

  /// Uang yang dipindahkan ke sini, di luar yang dicatat lewat transaksi.
  final int amount;

  /// Jumlah yang ingin dicapai; 0 = tanpa target.
  final int target;

  Pocket withAmount(int v) =>
      Pocket(id: id, name: name, icon: icon, amount: v, target: target);

  Json toJson() => {
    'id': id,
    'name': name,
    'icon': icon,
    'amount': amount,
    if (target > 0) 'target': target,
  };
  factory Pocket.fromJson(Map j) => Pocket(
    id: '${j['id']}',
    name: '${j['name'] ?? ''}',
    icon: j['icon'] as String? ?? 'piggy',
    amount: (j['amount'] as num?)?.toInt() ?? 0,
    target: (j['target'] as num?)?.toInt() ?? 0,
  );
}

/// Satu cicilan yang direncanakan dari sebuah [Salary].
class SalaryPart {
  SalaryPart(this.amount, {this.date});
  final int amount;

  /// Tanggal yang dijanjikan. Null = belum tahu.
  final DateTime? date;
  Json toJson() => {'amount': amount, if (date case final d?) 'date': ymd(d)};
  factory SalaryPart.fromJson(Map j) => SalaryPart(
    (j['amount'] as num?)?.toInt() ?? 0,
    date: j['date'] == null ? null : parseYmd(j['date'] as String),
  );
}

/// Gaji yang dibayar bertahap, mis. 2 juta menjadi 800, 800, dan 400 ribu.
/// Uang yang sudah masuk tidak disimpan di sini, tetapi dihitung dari
/// pemasukan yang tertaut (lihat domain/salary.dart), jadi menghapus atau
/// mengubah pemasukannya langsung mengubah sisanya.
class Salary extends Entity {
  Salary({
    required super.id,
    required this.name,
    required this.amount,
    this.payer = '',
    List<SalaryPart>? parts,
    DateTime? createdAt,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : parts = parts ?? [],
       createdAt = createdAt ?? DateTime.now();
  String name;

  /// Gaji seluruhnya.
  int amount;

  /// Kantor atau orang yang membayar, boleh kosong.
  String payer;

  /// Rencana cicilannya, berurutan. Jumlahnya boleh kurang dari [amount]:
  /// sisanya belum dijadwalkan.
  List<SalaryPart> parts;
  DateTime createdAt;

  static const _k = ['name', 'amount', 'payer', 'parts', 'created_at'];
  @override
  Json fields() => {
    'name': name,
    'amount': amount,
    'payer': payer,
    'parts': [for (final p in parts) p.toJson()],
    'created_at': createdAt.toUtc().toIso8601String(),
  };
  factory Salary.fromJson(Json j) => Salary(
    id: j['id'],
    name: j['name'] ?? '',
    amount: (j['amount'] as num?)?.toInt() ?? 0,
    payer: j['payer'] ?? '',
    parts: [
      for (final p in (j['parts'] as List?) ?? const [])
        if (p is Map) SalaryPart.fromJson(p),
    ],
    createdAt: _ts(j['created_at']).toLocal(),
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

/// Satu barang di daftar belanja. [price] harga untuk seluruh jumlahnya
/// ("beras 5 kg" = harga lima kilonya), 0 bila belum tahu.
class ShopItem {
  ShopItem(this.name, {this.price = 0, this.done = false});
  String name;
  int price;
  bool done;
  Json toJson() => {'name': name, 'price': price, if (done) 'done': true};
  factory ShopItem.fromJson(Map j) => ShopItem(
    '${j['name'] ?? ''}',
    price: (j['price'] as num?)?.toInt() ?? 0,
    done: j['done'] == true,
  );
}

/// Daftar belanja yang dipakai berulang dan ingat harga terakhir.
class ShopList extends Entity {
  ShopList({
    required super.id,
    required this.name,
    List<ShopItem>? items,
    Map<String, int>? prices,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : items = items ?? [],
       prices = prices ?? {};
  String name;
  List<ShopItem> items;

  /// Harga terakhir per nama barang (huruf kecil).
  Map<String, int> prices;

  int get total => items.fold(0, (a, i) => a + i.price);
  Iterable<ShopItem> get taken => items.where((i) => i.done);
  int get takenTotal => taken.fold(0, (a, i) => a + i.price);

  static const _k = ['name', 'items', 'prices'];
  @override
  Json fields() => {
    'name': name,
    'items': [for (final i in items) i.toJson()],
    'prices': prices,
  };
  factory ShopList.fromJson(Json j) => ShopList(
    id: j['id'],
    name: j['name'] ?? '',
    items: [
      for (final i in (j['items'] as List?) ?? const [])
        ShopItem.fromJson(i as Map),
    ],
    prices: {
      for (final e in ((j['prices'] as Map?) ?? const {}).entries)
        '${e.key}': (e.value as num).toInt(),
    },
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

/// Satu pos biaya acara, mis. "Katering".
class EventItem {
  EventItem(this.id, this.name, this.plan);
  final String id;
  String name;
  int plan;
  Json toJson() => {'id': id, 'name': name, 'plan': plan};
  factory EventItem.fromJson(Map j) => EventItem(
    '${j['id']}',
    '${j['name'] ?? ''}',
    (j['plan'] as num?)?.toInt() ?? 0,
  );
}

/// Acara dengan anggaran per pos (nikah, mudik, syukuran). Yang sudah dibayar
/// dihitung dari transaksi yang menunjuk ke acara ini ([Txn.eventId]).
class EventPlan extends Entity {
  EventPlan({
    required super.id,
    required this.name,
    this.icon = 'party',
    this.date,
    this.categoryId,
    List<EventItem>? items,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : items = items ?? [];
  String name, icon;
  DateTime? date;
  String? categoryId;
  List<EventItem> items;

  int get plan => items.fold(0, (a, i) => a + i.plan);

  static const _k = ['name', 'icon', 'date', 'category_id', 'items'];
  @override
  Json fields() => {
    'name': name,
    'icon': icon,
    'date': date == null ? null : ymd(date!),
    'category_id': categoryId,
    'items': [for (final i in items) i.toJson()],
  };
  factory EventPlan.fromJson(Json j) => EventPlan(
    id: j['id'],
    name: j['name'] ?? '',
    icon: j['icon'] ?? 'party',
    date: j['date'] == null ? null : parseYmd(j['date']),
    categoryId: j['category_id'],
    items: [
      for (final i in (j['items'] as List?) ?? const [])
        EventItem.fromJson(i as Map),
    ],
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

class KasMember {
  KasMember(this.id, this.name);
  final int id;
  String name;
}

/// Uang masuk (positif) atau keluar (negatif) di luar iuran.
class KasEntry {
  KasEntry(this.at, this.amount, this.memo);
  DateTime at;
  int amount;
  String memo;
}

/// Kas bersama (RT, kelas, komunitas). Uangnya milik bersama, jadi tidak
/// pernah masuk ke saldo atau statistik pribadi.
class Kas extends Entity {
  Kas({
    required super.id,
    required this.name,
    this.dues = 0,
    this.weekly = false,
    this.opening = 0,
    List<KasMember>? members,
    Map<String, Set<int>>? paid,
    Map<String, int>? rates,
    List<KasEntry>? entries,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : members = members ?? [],
       paid = paid ?? {},
       rates = rates ?? {},
       entries = entries ?? [];
  String name;

  /// Iuran per anggota yang berlaku sekarang.
  int dues;
  bool weekly;
  int opening;
  List<KasMember> members;

  /// Periode ("2026-12" atau tanggal Senin) -> id anggota yang sudah bayar.
  Map<String, Set<int>> paid;

  /// Besar iuran saat periode itu mulai dibayar, supaya mengubah iuran tidak
  /// mengubah laporan bulan lalu.
  Map<String, int> rates;
  List<KasEntry> entries;

  static const _k = [
    'name',
    'dues',
    'weekly',
    'opening',
    'members',
    'paid',
    'rates',
    'entries',
  ];

  // Ditulis ringkas ([id, nama]) karena satu baris sinkron dibatasi 64 KB.
  @override
  Json fields() => {
    'name': name,
    'dues': dues,
    'weekly': weekly,
    'opening': opening,
    'members': [
      for (final m in members) [m.id, m.name],
    ],
    'paid': {for (final e in paid.entries) e.key: e.value.toList()},
    'rates': rates,
    'entries': [
      for (final e in entries) [ymd(e.at), e.amount, e.memo],
    ],
  };
  factory Kas.fromJson(Json j) => Kas(
    id: j['id'],
    name: j['name'] ?? '',
    dues: (j['dues'] as num?)?.toInt() ?? 0,
    weekly: j['weekly'] == true,
    opening: (j['opening'] as num?)?.toInt() ?? 0,
    members: [
      for (final m in ((j['members'] as List?) ?? const []).cast<List>())
        KasMember((m[0] as num).toInt(), '${m[1]}'),
    ],
    paid: {
      for (final e in ((j['paid'] as Map?) ?? const {}).entries)
        '${e.key}': {for (final i in e.value as List) (i as num).toInt()},
    },
    rates: {
      for (final e in ((j['rates'] as Map?) ?? const {}).entries)
        '${e.key}': (e.value as num).toInt(),
    },
    entries: [
      for (final e in ((j['entries'] as List?) ?? const []).cast<List>())
        KasEntry(parseYmd(e[0]), (e[1] as num).toInt(), '${e[2]}'),
    ],
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

enum Gender {
  male('Laki-laki'),
  female('Perempuan');

  const Gender(this.label);
  final String label;
}

/// Profil pemilik catatan. Hanya ada satu per akun dan semua isiannya opsional.
/// Umur tidak disimpan, dihitung dari [birth] (lihat `ageOn`).
class UserProfile extends Entity {
  UserProfile({
    this.name = '',
    this.birth,
    this.gender,
    this.photo,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : super(id: theId);

  /// Id tetap, supaya profil yang diisi di dua perangkat menjadi satu.
  static const theId = '5d0f3a52-6a0e-4c0b-9c55-0a7c1b8e4f10';

  String name;
  DateTime? birth;
  Gender? gender;

  /// Foto kecil (JPEG). Disimpan di baris ini, bukan sebagai berkas, supaya ikut
  /// sinkron dan cadangan.
  Uint8List? photo;

  /// Batas ukuran [photo]: setelah dienkripsi satu baris harus di bawah 64 KB.
  static const maxPhoto = 30 * 1024;

  bool get isBlank =>
      name.isEmpty && birth == null && gender == null && photo == null;

  static const _k = ['name', 'birth', 'gender', 'photo'];
  @override
  Json fields() => {
    'name': name,
    'birth': birth == null ? null : ymd(birth!),
    'gender': gender?.name,
    'photo': photo == null ? null : base64Encode(photo!),
  };

  /// Foto yang rusak atau terlalu besar dilewati; isian lain tetap terbaca.
  static Uint8List? _photo(Object? v) {
    if (v is! String || v.isEmpty || v.length > maxPhoto * 4 ~/ 3 + 4) {
      return null;
    }
    try {
      return base64Decode(v);
    } on FormatException {
      return null;
    }
  }

  factory UserProfile.fromJson(Json j) => UserProfile(
    name: '${j['name'] ?? ''}',
    birth: j['birth'] == null ? null : parseYmd(j['birth']),
    gender: Gender.values.asNameMap()[j['gender']],
    photo: _photo(j['photo']),
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

// ---------------------------------------------------------------- SPT Tahunan

/// Isian SPT satu tahun pajak: status PTKP, angka dari bukti potong, dan
/// daftar periksa yang sudah selesai.
class TaxYear extends Entity {
  TaxYear({
    required this.year,
    this.ptkp = 'TK/0',
    Map<String, int>? figures,
    Set<String>? done,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : figures = figures ?? {},
       done = done ?? {},
       super(id: idOf(year));

  /// Id tetap per tahun, supaya isian dari dua perangkat menjadi satu.
  static String idOf(int year) =>
      const Uuid().v5(Namespace.url.value, 'catatku:spt:$year');

  final int year;

  /// TK/0 sampai K/I/3, keadaan pada 1 Januari tahun itu.
  String ptkp;

  /// Angka yang diisi sendiri, lihat TaxField di domain/tax_calc.dart. Yang
  /// tidak ada di sini memakai angka dari catatan.
  Map<String, int> figures;
  Set<String> done;

  static const _k = ['year', 'ptkp', 'figures', 'done'];
  @override
  Json fields() => {
    'year': year,
    'ptkp': ptkp,
    'figures': figures,
    'done': done.toList()..sort(),
  };
  factory TaxYear.fromJson(Json j) => TaxYear(
    year: (j['year'] as num?)?.toInt() ?? 0,
    ptkp: j['ptkp'] as String? ?? 'TK/0',
    figures: {
      for (final e in (j['figures'] as Map? ?? const {}).entries)
        if (e.value is num) '${e.key}': (e.value as num).toInt(),
    },
    done: {...(j['done'] as List? ?? const []).whereType<String>()},
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

// ---------------------------------------------------------------- kebiasaan

/// Hari yang ditandai "tidak belanja", supaya rangkaian mencatat tidak putus
/// saat memang tidak ada yang perlu dicatat.
class FreeDay extends Entity {
  FreeDay({
    required DateTime day,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : day = dayOf(day),
       super(id: idOf(day));

  /// Id tetap per tanggal, supaya tanda dari dua perangkat menjadi satu.
  static String idOf(DateTime day) =>
      const Uuid().v5(Namespace.url.value, 'catatku:bebas:${ymd(day)}');

  final DateTime day;

  static const _k = ['day'];
  @override
  Json fields() => {'day': ymd(day)};
  factory FreeDay.fromJson(Json j) => FreeDay(
    day: parseYmd(j['day']),
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}

/// Foto impian sebuah target tabungan. Disimpan terpisah dari [Goal] karena
/// satu baris sinkron dibatasi 64 KB dan riwayat setoran bisa panjang.
class GoalPhoto extends Entity {
  /// [id] sama dengan id targetnya.
  GoalPhoto({
    required super.id,
    this.photo,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  });
  Uint8List? photo;

  static const _k = ['photo'];
  @override
  Json fields() => {'photo': photo == null ? null : base64Encode(photo!)};
  factory GoalPhoto.fromJson(Json j) => GoalPhoto(
    id: j['id'],
    photo: UserProfile._photo(j['photo']),
    updatedAt: _ts(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: _extra(j, _k),
  );
}
