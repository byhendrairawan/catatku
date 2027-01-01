/// Proteksi dan asuransi: daftar polis, premi, jatuh tempo, dan apakah uang
/// pertanggungannya sudah cukup. Disimpan di pengaturan (ikut tersinkron).
library;

import 'dart:math';

import '../data/models.dart';

enum PolicyKind {
  life('Jiwa'),
  health('Kesehatan'),
  vehicle('Kendaraan'),
  home('Rumah'),
  other('Lainnya');

  const PolicyKind(this.label);
  final String label;
}

class Policy {
  Policy({
    required this.id,
    required this.name,
    this.kind = PolicyKind.health,
    this.premium = 0,
    this.every = 12,
    this.next,
    this.cover = 0,
  });

  final String id;
  String name;
  PolicyKind kind;

  /// Premi sekali bayar, tiap [every] bulan, berikutnya [next].
  int premium, every;
  DateTime? next;

  /// Uang pertanggungan (0 = tidak diisi).
  int cover;

  int get perYear => every <= 0 ? 0 : (premium * 12 / every).round();

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'kind': kind.name,
    'premium': premium,
    'every': every,
    'next': next == null ? null : ymd(next!),
    'cover': cover,
  };

  static Policy? fromJson(Object? j) {
    if (j is! Map || j['id'] == null) return null;
    return Policy(
      id: '${j['id']}',
      name: '${j['name'] ?? 'Polis'}',
      kind: PolicyKind.values.firstWhere(
        (k) => k.name == j['kind'],
        orElse: () => PolicyKind.other,
      ),
      premium: (j['premium'] as num?)?.toInt() ?? 0,
      every: ((j['every'] as num?)?.toInt() ?? 12).clamp(1, 60),
      next: DateTime.tryParse('${j['next'] ?? ''}'),
      cover: (j['cover'] as num?)?.toInt() ?? 0,
    );
  }

  /// Tanggal jatuh tempo berikutnya yang belum lewat dari [now].
  DateTime? dueFrom(DateTime now) {
    var d = next;
    if (d == null) return null;
    final today = dayOf(now);
    var guard = 0;
    while (d!.isBefore(today) && guard++ < 600) {
      d = DateTime(d.year, d.month + every, d.day);
    }
    return d;
  }
}

List<Policy> policiesOf(Settings s) => [
  for (final j in (s.extra['policies'] as List? ?? const []))
    ?Policy.fromJson(j),
];

void savePolicies(Settings s, List<Policy> l) => l.isEmpty
    ? s.extra.remove('policies')
    : s.extra['policies'] = [for (final p in l) p.toJson()];

class Protection {
  const Protection({
    required this.premiumYear,
    required this.income,
    required this.lifeCover,
    required this.lifeNeed,
    required this.hasHealth,
  });

  final int premiumYear, income, lifeCover, lifeNeed;
  final bool hasHealth;

  /// Premi setahun dibanding pemasukan setahun; pedoman umum paling banyak
  /// 10%.
  double get premiumShare => income <= 0 ? 0 : premiumYear / (income * 12);
  int get lifeGap => max(0, lifeNeed - lifeCover);
}

/// Pedoman umum: asuransi jiwa 10 kali pemasukan setahun bila ada yang
/// bergantung pada pemasukanmu. [monthlyIncome] rata-rata per bulan.
Protection protectionOf(List<Policy> l, int monthlyIncome) => Protection(
  premiumYear: l.fold(0, (a, p) => a + p.perYear),
  income: monthlyIncome,
  lifeCover: l
      .where((p) => p.kind == PolicyKind.life)
      .fold(0, (a, p) => a + p.cover),
  lifeNeed: monthlyIncome * 12 * 10,
  hasHealth: l.any((p) => p.kind == PolicyKind.health),
);
