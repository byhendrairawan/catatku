/// Menjual, melepas, dan menghapus barang beserta uang hasil jualnya.
library;

import '../domain/asset.dart';
import 'models.dart';
import 'repository.dart';
import 'txn_links.dart' show TxnSnapshot;

/// Melepas [a] pada [at]. [price] null berarti rusak, hilang, atau diberikan.
/// Dengan [accountId], uangnya dicatat sebagai pemasukan ke dompet itu.
Future<void> releaseAsset(
  Repository r,
  OwnedAsset a, {
  required DateTime at,
  int? price,
  String? accountId,
}) async {
  final now = DateTime.now();
  Txn? t;
  if (price != null && price > 0 && accountId != null) {
    t = Txn(
      id: newId(),
      bookId: r.defaultBookId,
      kind: TxKind.income,
      amount: price,
      categoryId:
          (r.byPath(TxKind.income, 'Penjualan/Jual barang bekas') ??
                  r.fallbackCategory(TxKind.income))
              ?.id,
      accountId: accountId,
      occurredAt: DateTime(at.year, at.month, at.day, now.hour, now.minute),
      memo: 'Jual ${a.name}',
    );
  }
  a
    ..endedAt = dayOf(at)
    ..soldFor = price
    ..saleTxnId = t?.id;
  await r.upsertAll([a, ?t]);
}

/// Membatalkan [releaseAsset]: barang dimiliki lagi dan uang jualnya dihapus.
Future<void> keepAsset(Repository r, OwnedAsset a) async {
  final t = a.saleTxnId == null ? null : r.txn(a.saleTxnId!);
  a
    ..endedAt = null
    ..soldFor = null
    ..saleTxnId = null;
  await r.upsertAll([a, if (t != null && !t.deleted) t..deleted = true]);
}

/// Menghapus catatan barang. Uang jualnya tetap ada, karena memang diterima.
Future<TxnSnapshot> deleteAsset(Repository r, OwnedAsset a) async {
  final before = [(tAssets, a.toJson())];
  a.deleted = true;
  await r.upsert(a);
  return before;
}

/// Untung (positif) atau rugi jual dibanding perkiraan nilainya saat itu.
int? saleGain(OwnedAsset a) =>
    a.soldFor == null ? null : a.soldFor! - valueWhenEnded(a);
