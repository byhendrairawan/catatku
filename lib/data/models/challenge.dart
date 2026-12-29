import 'package:uuid/uuid.dart';

import 'entity.dart';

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
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}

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
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}
