/// Catatan lama yang dipadatkan: satu bulan catatan menjadi satu baris
/// terkompres di penyimpanan. Isinya tetap lengkap; yang berubah hanya cara
/// menyimpannya, supaya membuka aplikasi tidak perlu membaca puluhan ribu baris
/// satu per satu.
library;

import 'dart:convert';

import 'package:archive/archive.dart';

import 'models.dart';

/// Versi bentuk [packTxns]. Naikkan bila urutan kolomnya berubah.
const packVersion = 1;

/// Memadatkan [list] menjadi satu teks. Id buku, kategori, dan dompet yang
/// berulang hanya ditulis sekali.
String packTxns(Iterable<Txn> list) {
  final names = <String>[];
  final index = <String, int>{};
  int? ref(String? s) => s == null
      ? null
      : index.putIfAbsent(s, () {
          names.add(s);
          return names.length - 1;
        });
  final rows = [
    for (final t in list)
      [
        t.id,
        t.updatedAt.microsecondsSinceEpoch,
        (t.dirty ? 1 : 0) | (t.bookmarked ? 2 : 0) | (t.deleted ? 4 : 0),
        t.kind.name,
        t.amount,
        ref(t.bookId),
        ref(t.categoryId),
        ref(t.accountId),
        ref(t.toAccountId),
        t.occurredAt.microsecondsSinceEpoch,
        t.memo,
        t.reimburse,
        ref(t.recurringId),
        if (t.extra.isNotEmpty) t.extra,
      ],
  ];
  final json = utf8.encode(jsonEncode({'s': names, 'r': rows}));
  return base64Encode(const ZLibEncoder().encodeBytes(json));
}

/// Kebalikan dari [packTxns].
List<Txn> unpackTxns(String packed) {
  final json = const ZLibDecoder().decodeBytes(base64Decode(packed));
  final j = jsonDecode(utf8.decode(json)) as Map;
  final names = (j['s'] as List).cast<String>();
  String? name(Object? i) => i == null ? null : names[i as int];
  return [
    for (final r in (j['r'] as List).cast<List>())
      Txn(
        id: r[0] as String,
        updatedAt: DateTime.fromMicrosecondsSinceEpoch(
          r[1] as int,
          isUtc: true,
        ),
        dirty: (r[2] as int) & 1 != 0,
        bookmarked: (r[2] as int) & 2 != 0,
        deleted: (r[2] as int) & 4 != 0,
        kind: TxKind.values.byName(r[3] as String),
        amount: r[4] as int,
        bookId: name(r[5])!,
        categoryId: name(r[6]),
        accountId: name(r[7]),
        toAccountId: name(r[8]),
        occurredAt: DateTime.fromMicrosecondsSinceEpoch(r[9] as int),
        memo: r[10] as String,
        reimburse: r[11] as int,
        recurringId: name(r[12]),
        extra: r.length > 13 ? Json.from(r[13] as Map) : null,
      ),
  ];
}
