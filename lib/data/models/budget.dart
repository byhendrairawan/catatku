import 'account.dart';
import 'entity.dart';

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
  set rollover(bool v) {
    // Sisa baru dibawa dari periode setelah dinyalakan: anggaran yang baru
    // dibuat tidak langsung membawa sisa bulan sebelum ada.
    if (v && !rollover) extra['rollover_from'] = ymd(DateTime.now());
    if (!v) extra.remove('rollover_from');
    extra['rollover'] = v;
  }

  /// Hari sisa mulai dibawa. Null untuk anggaran lama: sisanya tetap dibawa.
  DateTime? get rolloverFrom =>
      DateTime.tryParse('${extra['rollover_from'] ?? ''}');

  /// Seperti [rollover] di lembar ubah anggaran. Mematikan lalu menyalakan lagi
  /// anggaran yang sudah bergulir di [saved] tidak menggeser hari mulainya,
  /// supaya sisa yang sudah dibawa tidak hilang.
  void switchRollover(bool v, {Budget? saved}) {
    rollover = v;
    if (!v || saved == null || !saved.rollover) return;
    final from = saved.extra['rollover_from'];
    if (from == null) {
      extra.remove('rollover_from');
    } else {
      extra['rollover_from'] = from;
    }
  }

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
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}
