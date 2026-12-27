/// Daftar belanja: membaca ketikan, mengingat harga, dan mencatat belanjanya.
library;

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';

final _price = RegExp(
  r'^(.*?)\s+(?:rp\.?\s*)?(\d[\d.]*(?:,\d+)?)\s*(rb|ribu|k|jt|juta)?$',
  caseSensitive: false,
);

String _key(String name) => name.trim().toLowerCase();

/// Membaca "beras 5 kg 75rb, telur 28.000, sabun". Angka kecil tanpa satuan
/// uang ("telur 2") dianggap jumlah barang, bukan harga.
List<ShopItem> parseShopping(String text, [Map<String, int> known = const {}]) {
  final out = <ShopItem>[];
  for (final part in text.split(RegExp(r'\n|;|,(?!\d)'))) {
    final raw = part.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (raw.isEmpty) continue;
    var name = raw, price = 0;
    final m = _price.firstMatch(raw);
    if (m != null) {
      final k = switch (m[3]?.toLowerCase()) {
        'rb' || 'ribu' || 'k' => 1000,
        'jt' || 'juta' => 1000000,
        _ => 1,
      };
      // Titik = pemisah ribuan ("28.000"), kecuali "17.5rb" (desimal).
      final decimal =
          k > 1 && RegExp(r'^\d+\.\d{1,2}$|^\d+\.\d{4,}$').hasMatch(m[2]!);
      final v = double.tryParse(
        decimal ? m[2]! : m[2]!.replaceAll('.', '').replaceAll(',', '.'),
      );
      if (v != null && (k > 1 || v >= 500) && v * k <= 1e13) {
        name = m[1]!;
        price = (v * k).round();
      }
    }
    if (price == 0) price = known[_key(name)] ?? 0;
    out.add(ShopItem(name, price: price));
  }
  return out;
}

/// Mencatat barang yang sudah diambil sebagai satu pengeluaran, menyimpan
/// harganya, lalu mengosongkannya dari daftar. Yang belum dapat tetap tinggal.
Future<Txn> checkout(
  Repository r,
  ShopList l, {
  required int amount,
  required String? accountId,
  String? categoryId,
  DateTime? at,
}) async {
  final taken = l.taken.toList();
  final names = [for (final i in taken) i.name].join(', ');
  final t = Txn(
    id: newId(),
    bookId: r.defaultBookId,
    kind: TxKind.expense,
    amount: amount,
    categoryId: categoryId ?? shoppingCategory(r)?.id,
    accountId: accountId,
    occurredAt: at ?? DateTime.now(),
    memo:
        '${l.name}: ${names.length > 160 ? '${clipText(names, 160)}…' : names}',
  );
  for (final i in taken) {
    // Dihapus dulu supaya yang baru dibeli jadi yang paling akhir dibuang.
    l.prices.remove(_key(i.name));
    if (i.price > 0) l.prices[_key(i.name)] = i.price;
  }
  while (l.prices.length > 300) {
    l.prices.remove(l.prices.keys.first);
  }
  l.items = [
    for (final i in l.items)
      if (!i.done) i,
  ];
  await r.upsertAll([t, l]);
  return t;
}

Category? shoppingCategory(Repository r) =>
    r.byPath(TxKind.expense, 'Belanja/Kebutuhan harian') ??
    r.fallbackCategory(TxKind.expense);

/// Barang yang sering dibeli dari daftar ini dan belum ada sekarang.
List<String> usualItems(ShopList l, {int limit = 12}) {
  final now = {for (final i in l.items) _key(i.name)};
  return [
    for (final n in l.prices.keys.toList().reversed)
      if (!now.contains(n)) n,
  ].take(limit).toList();
}

String shoppingText(ShopList l, String Function(int) money) => [
  l.name,
  for (final i in l.items)
    '${i.done ? '[x]' : '[ ]'} ${i.name}${i.price > 0 ? ' (${money(i.price)})' : ''}',
  if (l.total > 0) 'Perkiraan ${money(l.total)}',
].join('\n');
