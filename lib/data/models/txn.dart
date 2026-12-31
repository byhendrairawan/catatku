import 'entity.dart';
import 'salary.dart';

enum TxKind { expense, income, transfer }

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

  /// Pasangan (kategori, jumlah) yang membentuk transaksi ini. Disimpan
  /// sampai kategori, jumlah, atau rinciannya berganti, karena dibaca untuk
  /// setiap catatan di setiap hitungan statistik dan anggaran.
  List<(String?, int)> get parts {
    final raw = extra['splits'];
    if (raw is! List || raw.isEmpty) {
      final k = (categoryId, amount);
      if (_parts == null || _partsOf != null || _partsKey != k) {
        _partsOf = null;
        _partsKey = k;
        _parts = List.unmodifiable([k]);
      }
      return _parts!;
    }
    if (_parts == null || !identical(raw, _partsOf)) {
      _partsOf = raw;
      _partsKey = null;
      _parts = List.unmodifiable([
        for (final x in splits) (x.categoryId, x.amount),
      ]);
    }
    return _parts!;
  }

  Object? _partsOf;
  (String?, int)? _partsKey;
  List<(String?, int)>? _parts;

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
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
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
