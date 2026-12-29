import 'entity.dart';
import 'txn.dart';

/// Satu pos biaya acara, mis. "Katering".
class EventItem {
  EventItem(this.id, this.name, this.plan);
  final String id;
  String name;
  int plan;
  Json toJson() => {'id': id, 'name': name, 'plan': plan};
  factory EventItem.fromJson(Map j) => EventItem(
    '${j['id']}',
    '${j['name'] ?? ''}',
    (j['plan'] as num?)?.toInt() ?? 0,
  );
}

/// Acara dengan anggaran per pos (nikah, mudik, syukuran). Yang sudah dibayar
/// dihitung dari transaksi yang menunjuk ke acara ini ([Txn.eventId]).
class EventPlan extends Entity {
  EventPlan({
    required super.id,
    required this.name,
    this.icon = 'party',
    this.date,
    this.categoryId,
    List<EventItem>? items,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : items = items ?? [];
  String name, icon;
  DateTime? date;
  String? categoryId;
  List<EventItem> items;

  int get plan => items.fold(0, (a, i) => a + i.plan);

  static const _k = ['name', 'icon', 'date', 'category_id', 'items'];
  @override
  Json fields() => {
    'name': name,
    'icon': icon,
    'date': date == null ? null : ymd(date!),
    'category_id': categoryId,
    'items': [for (final i in items) i.toJson()],
  };
  factory EventPlan.fromJson(Json j) => EventPlan(
    id: j['id'],
    name: j['name'] ?? '',
    icon: j['icon'] ?? 'party',
    date: j['date'] == null ? null : parseYmd(j['date']),
    categoryId: j['category_id'],
    items: [
      for (final i in (j['items'] as List?) ?? const [])
        EventItem.fromJson(i as Map),
    ],
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}
