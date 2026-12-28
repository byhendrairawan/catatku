/// Buku bersama: bentuk catatan yang dibagikan dan cara membacanya di
/// perangkat anggota lain. Tidak menyentuh jaringan.
library;

import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';

/// Catatan [t] ikut dibagikan lewat [book]. Transfer, uang kantor, dan modal
/// usaha hanya urusan pemiliknya.
bool sharable(Txn t, Book book) =>
    !t.deleted &&
    !t.foreign &&
    t.bookId == book.id &&
    t.kind != TxKind.transfer &&
    t.personal &&
    t.amount > 0 &&
    t.extra['sample'] != true;

/// Yang dilihat anggota lain: tanpa dompet, foto, dan kaitan lain. Kategori
/// dikirim dengan namanya karena id-nya berbeda di tiap akun.
Json sharedJson(Repository r, Txn t, String by) {
  Json cat(String? id) {
    final c = r.category(id);
    return {'cat': ?c?.name, 'parent': ?r.category(c?.parentId)?.name};
  }

  return {
    'id': t.id,
    'kind': t.kind.name,
    'amount': t.amount,
    'at': t.occurredAt.toUtc().toIso8601String(),
    'memo': t.memo,
    'by': by,
    ...cat(t.categoryId),
    if (t.splits.isNotEmpty)
      'splits': [
        for (final s in t.splits) {...cat(s.categoryId), 'amount': s.amount},
      ],
  };
}

/// Penanda isi yang sudah dikirim, supaya ubahan yang tidak terlihat anggota
/// lain (dompet, tanda bintang) tidak dikirim ulang.
String sharedMark(String shareId, Json j) =>
    '$shareId|${const Uuid().v5(Namespace.url.value, jsonEncode(j))}';

Category? _category(Repository r, TxKind kind, Json j) {
  final name = '${j['cat'] ?? ''}'.toLowerCase();
  final parent = '${j['parent'] ?? ''}'.toLowerCase();
  if (name.isEmpty) return r.fallbackCategory(kind);
  final all = r.categoriesOf(kind);
  bool under(Category c, String p) =>
      (r.category(c.parentId)?.name.toLowerCase() ?? '') == p;
  final same = all.where((c) => c.name.toLowerCase() == name);
  return same.where((c) => under(c, parent)).firstOrNull ??
      same.firstOrNull ??
      all.where((c) => c.name.toLowerCase() == parent).firstOrNull ??
      r.fallbackCategory(kind);
}

/// Catatan milik anggota lain ([author]) di [book]. Melempar galat bila isinya
/// tidak masuk akal.
Txn foreignTxn(Repository r, Book book, String author, Json j) {
  // Id dibuat dari pembuatnya: anggota lain tidak bisa menimpa catatan kita
  // dengan memakai id yang sama.
  final id = const Uuid().v5(
    Namespace.url.value,
    'catatku:bersama:$author:${j['id']}',
  );
  final mark = sharedMark(book.share?.id ?? '', j);
  if (j['deleted'] == true) {
    return Txn(
      id: id,
      bookId: book.id,
      kind: TxKind.expense,
      amount: 0,
      occurredAt: DateTime(2000),
      deleted: true,
      extra: {'purged': true, 'sample': true, 'by': '', 'shared_as': mark},
    );
  }
  final kind = TxKind.values.byName(j['kind'] as String);
  final amount = (j['amount'] as num).toInt();
  if (kind == TxKind.transfer || amount <= 0) {
    throw const FormatException('Catatan bersama tidak sah');
  }
  final splits = [
    for (final s in (j['splits'] as List?) ?? const [])
      (
        _category(r, kind, Json.from(s as Map))?.id,
        ((s['amount'] as num?) ?? 0).toInt(),
      ),
  ];
  final whole =
      splits.every((s) => s.$1 != null && s.$2 > 0) &&
      splits.fold(0, (a, s) => a + s.$2) == amount;
  return Txn(
    id: id,
    bookId: book.id,
    kind: kind,
    amount: amount,
    categoryId: _category(r, kind, j)?.id,
    occurredAt: DateTime.parse(j['at'] as String).toLocal(),
    memo: clipText('${j['memo'] ?? ''}', 500),
    updatedAt: DateTime.now().toUtc(),
    extra: {
      'by': clipText('${j['by'] ?? ''}', 40),
      'shared_as': mark,
      if (whole && splits.isNotEmpty)
        'splits': [for (final (c, a) in splits) TxSplit(c!, a).toJson()],
    },
  );
}

/// Pengeluaran per orang pada [list], terbesar di atas. Nama kosong berarti
/// catatan sendiri.
List<(String, int)> spentByPerson(Iterable<Txn> list) {
  final out = <String, int>{};
  for (final t in list) {
    if (t.deleted || t.kind != TxKind.expense || !t.personal) continue;
    final who = t.foreign ? t.byName : '';
    out[who] = (out[who] ?? 0) + t.amount;
  }
  return [for (final e in out.entries) (e.key, e.value)]
    ..sort((a, b) => b.$2.compareTo(a.$2));
}

/// Isi kode undangan: buku, kuncinya, dan tanda masuk sekali pakai.
class SharedInvite {
  const SharedInvite(this.bookId, this.key, this.token, this.title);
  final String bookId, key, token, title;

  static const _prefix = 'CTK1.';

  String get code =>
      _prefix +
      base64Url
          .encode(
            utf8.encode(
              jsonEncode([bookId, key, token, clipText(title.trim(), 40)]),
            ),
          )
          .replaceAll('=', '');

  /// Menemukan kode di dalam [text], walau tersalin bersama pesannya.
  static SharedInvite? parse(String text) {
    final m = RegExp(r'CTK1\.([A-Za-z0-9_-]{40,600})')
        .firstMatch(text.replaceAll(RegExp(r'[\u200B-\u200D\uFEFF]'), ''));
    if (m == null) return null;
    try {
      final j = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(m[1]!))),
      );
      if (j
          case [
            final String id,
            final String key,
            final String token,
            final String title,
          ]
          when Uuid.isValidUUID(fromString: id) &&
              base64Decode(key).length == 32) {
        return SharedInvite(id, key, token, clipText(title, 40));
      }
    } catch (_) {
      // Terpotong saat disalin.
    }
    return null;
  }
}
