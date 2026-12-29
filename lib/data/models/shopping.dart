import 'entity.dart';

/// Satu barang di daftar belanja. [price] harga untuk seluruh jumlahnya
/// ("beras 5 kg" = harga lima kilonya), 0 bila belum tahu.
class ShopItem {
  ShopItem(this.name, {this.price = 0, this.done = false});
  String name;
  int price;
  bool done;
  Json toJson() => {'name': name, 'price': price, if (done) 'done': true};
  factory ShopItem.fromJson(Map j) => ShopItem(
    '${j['name'] ?? ''}',
    price: (j['price'] as num?)?.toInt() ?? 0,
    done: j['done'] == true,
  );
}

/// Daftar belanja yang dipakai berulang dan ingat harga terakhir.
class ShopList extends Entity {
  ShopList({
    required super.id,
    required this.name,
    List<ShopItem>? items,
    Map<String, int>? prices,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : items = items ?? [],
       prices = prices ?? {};
  String name;
  List<ShopItem> items;

  /// Harga terakhir per nama barang (huruf kecil).
  Map<String, int> prices;

  int get total => items.fold(0, (a, i) => a + i.price);
  Iterable<ShopItem> get taken => items.where((i) => i.done);
  int get takenTotal => taken.fold(0, (a, i) => a + i.price);

  static const _k = ['name', 'items', 'prices'];
  @override
  Json fields() => {
    'name': name,
    'items': [for (final i in items) i.toJson()],
    'prices': prices,
  };
  factory ShopList.fromJson(Json j) => ShopList(
    id: j['id'],
    name: j['name'] ?? '',
    items: [
      for (final i in (j['items'] as List?) ?? const [])
        ShopItem.fromJson(i as Map),
    ],
    prices: {
      for (final e in ((j['prices'] as Map?) ?? const {}).entries)
        '${e.key}': (e.value as num).toInt(),
    },
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}
