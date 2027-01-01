import 'entity.dart';

class Book extends Entity {
  Book({
    required super.id,
    required this.name,
    this.icon = 'book',
    this.color = 0xFFFFD9A8,
    this.archived = false,
    this.sort = 0,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  });
  String name;
  String icon;
  int color;
  bool archived;
  int sort;

  /// Buku usaha (mode bisnis/UMKM): punya produk, nota, dan laporan laba rugi.
  bool get business => extra['business'] == true;

  /// Buku berkunci: butuh PIN untuk dibuka, dan catatannya tidak tampil di
  /// "Semua buku" sebelum dibuka.
  bool get locked => extra['locked'] == true;
  set locked(bool v) => v ? extra['locked'] = true : extra.remove('locked');
  set business(bool v) =>
      v ? extra['business'] = true : extra.remove('business');

  /// Buku bersama: dicatat juga oleh akun lain. Null bila hanya milik sendiri.
  BookShare? get share => BookShare.fromJson(extra['share']);
  set share(BookShare? v) =>
      v == null ? extra.remove('share') : extra['share'] = v.toJson();

  /// Identitas usaha di nota (nama toko, telepon, alamat, catatan kaki mis. no. rekening).
  String get shopName => (extra['shop_name'] as String?) ?? name;
  String get shopPhone => (extra['shop_phone'] as String?) ?? '';
  String get shopAddress => (extra['shop_address'] as String?) ?? '';
  String get invoiceNote => (extra['invoice_note'] as String?) ?? '';

  /// Lebar kertas struk kasir dalam milimeter (58 atau 80).
  int get receiptWidth => extra['receipt_mm'] == 80 ? 80 : 58;
  set receiptWidth(int v) =>
      v == 80 ? extra['receipt_mm'] = 80 : extra.remove('receipt_mm');
  void setShop({
    String? shopName,
    String? phone,
    String? address,
    String? note,
  }) {
    void put(String k, String? v) =>
        v == null || v.trim().isEmpty ? extra.remove(k) : extra[k] = v.trim();
    put('shop_name', shopName);
    put('shop_phone', phone);
    put('shop_address', address);
    put('invoice_note', note);
  }

  static const _k = ['name', 'icon', 'color', 'archived', 'sort'];
  @override
  Json fields() => {
    'name': name,
    'icon': icon,
    'color': colorToHex(color),
    'archived': archived,
    'sort': sort,
  };
  factory Book.fromJson(Json j) => Book(
    id: j['id'],
    name: j['name'] ?? '',
    icon: j['icon'] ?? 'book',
    color: hexToColor(j['color']),
    archived: j['archived'] ?? false,
    sort: j['sort'] ?? 0,
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}

/// Sambungan sebuah buku ke buku bersama di server.
class BookShare {
  const BookShare({
    required this.id,
    required this.key,
    required this.name,
    required this.owner,
  });

  /// Id di server dan kunci isinya (base64).
  final String id, key;

  /// Nama yang dilihat anggota lain.
  final String name;

  /// Buku ini dibagikan dari akun ini.
  final bool owner;

  Json toJson() => {'id': id, 'key': key, 'name': name, 'owner': owner};

  static BookShare? fromJson(Object? j) => switch (j) {
    {'id': final String id, 'key': final String key} => BookShare(
      id: id,
      key: key,
      name: '${j['name'] ?? ''}',
      owner: j['owner'] == true,
    ),
    _ => null,
  };
}
