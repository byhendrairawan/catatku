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

  Json toJson() => {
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
  };
  static Settings fromJson(Json? j) {
    final s = Settings();
    if (j == null) return s;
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
