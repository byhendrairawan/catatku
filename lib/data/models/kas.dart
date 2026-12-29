import 'entity.dart';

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
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}
