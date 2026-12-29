import 'entity.dart';
import 'recurring.dart';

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
      updatedAt: jsonTime(j['updated_at']),
      deleted: j['deleted'] ?? false,
      dirty: j['dirty'] ?? false,
      extra: jsonExtra(j, _k),
    );
  }
}
