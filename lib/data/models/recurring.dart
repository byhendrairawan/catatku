import 'entity.dart';
import 'txn.dart';

enum Frequency { day, week, month, year }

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
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}
