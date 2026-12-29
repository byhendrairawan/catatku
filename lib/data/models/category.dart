import 'entity.dart';
import 'txn.dart';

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
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}

/// Aturan buatan sendiri: catatan yang memuat salah satu kata di [match] diberi
/// kategori, dompet, dan tag ini.
class AutoRule extends Entity {
  AutoRule({
    required super.id,
    required this.match,
    this.kind = TxKind.expense,
    this.categoryId,
    this.accountId,
    this.tag = '',
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  });

  /// Kata atau frasa, dipisah koma: "indomaret, alfamart".
  String match;
  TxKind kind;
  String? categoryId;
  String? accountId;

  /// Tanpa tanda pagar.
  String tag;

  static const _k = ['match', 'kind', 'category_id', 'account_id', 'tag'];
  @override
  Json fields() => {
    'match': match,
    'kind': kind.name,
    'category_id': categoryId,
    'account_id': accountId,
    'tag': tag,
  };
  factory AutoRule.fromJson(Json j) => AutoRule(
    id: j['id'],
    match: j['match'] ?? '',
    kind: TxKind.values.asNameMap()[j['kind']] ?? TxKind.expense,
    categoryId: j['category_id'],
    accountId: j['account_id'],
    tag: j['tag'] ?? '',
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}
