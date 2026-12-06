/// Model data Catatku. Disimpan sebagai JSON snake_case di database lokal
/// (sembast); semua data tetap di perangkat.
library;

typedef Json = Map<String, dynamic>;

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

  /// Jenis akun: cash, bank, ewallet, credit, paylater, investment, other.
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

  /// Tag diambil dari #kata di catatan.
  List<String> get tags => tagsOf(memo);

  /// Lampiran foto struk: path berkas (native) atau data URI (web).
  String? get attachment => extra['attachment'] as String?;
  set attachment(String? v) =>
      v == null ? extra.remove('attachment') : extra['attachment'] = v;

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

  /// Tidak dihitung sebagai belanja/pemasukan pribadi (uang kantor).
  bool get personal => reimburse == 0 && reimburseOf == null;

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
  GoalDeposit(this.at, this.amount);
  DateTime at;

  /// Positif = setor, negatif = tarik.
  int amount;
  Json toJson() => {'at': ymd(at), 'amount': amount};
  factory GoalDeposit.fromJson(Json j) =>
      GoalDeposit(parseYmd(j['at']), (j['amount'] as num).toInt());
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
