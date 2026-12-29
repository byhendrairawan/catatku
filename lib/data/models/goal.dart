import 'dart:convert';
import 'dart:typed_data';

import 'entity.dart';
import 'profile.dart';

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
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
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
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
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
    photo: UserProfile.readPhoto(j['photo']),
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}
