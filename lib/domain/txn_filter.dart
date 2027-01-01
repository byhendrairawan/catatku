/// Saringan riwayat transaksi: jenis, kategori, dompet, rentang tanggal,
/// jumlah, dan teks bebas.
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart';

/// Pencarian catatan: catatan/memo, nama kategori (termasuk induk dan bagian
/// split), nama akun, dan jumlah (boleh diketik dengan titik ribuan). Tiap
/// kata harus cocok, urutannya bebas: "kopi budi" menemukan "kopi sama budi".
bool txnMatches(Repository r, Txn t, String query) =>
    TxnQuery(r, query).matches(t);

/// Pencarian teks yang disiapkan sekali untuk banyak transaksi: kategori dan
/// akun yang namanya cocok dicari lebih dulu, jadi mengetik tetap lancar
/// walau catatannya puluhan ribu.
class TxnQuery {
  TxnQuery(Repository r, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return;
    final whole = _Term(r, q);
    final words = q.split(RegExp(r'\s+'));
    // "Rp 25.000" adalah satu jumlah, bukan dua kata.
    if (words.length > 1 && whole._digits == null) {
      _terms.addAll([for (final w in words.toSet()) _Term(r, w)]);
    } else {
      _terms.add(whole);
    }
  }
  final _terms = <_Term>[];

  bool matches(Txn t) => _terms.every((x) => x.matches(t));
}

class _Term {
  _Term(Repository r, this._q) {
    for (final c in r.allCategories) {
      if (r.catLabel(c.id).toLowerCase().contains(_q)) _cats.add(c.id);
    }
    if (r.catLabel(null).toLowerCase().contains(_q)) _cats.add(null);
    for (final a in r.accounts) {
      if (a.name.toLowerCase().contains(_q)) _accounts.add(a.id);
    }
    final digits = _q.replaceAll(RegExp(r'[.,\s]|^rp'), '');
    if (RegExp(r'^\d+$').hasMatch(digits)) _digits = digits;
  }
  final String _q;
  final _cats = <String?>{};
  final _accounts = <String>{};
  String? _digits;

  bool matches(Txn t) {
    if (t.memo.toLowerCase().contains(_q)) return true;
    if (t.kind == TxKind.transfer) {
      if ('transfer'.contains(_q)) return true;
    } else if (t.parts.any((p) => _cats.contains(p.$1))) {
      return true;
    }
    if (_accounts.contains(t.accountId) || _accounts.contains(t.toAccountId)) {
      return true;
    }
    // Barang dari struk: "beras" menemukan belanja yang memuat beras.
    if (t.items.any((i) => i.name.toLowerCase().contains(_q))) return true;
    return _digits != null && '${t.amount}'.contains(_digits!);
  }
}

class TxnFilter {
  const TxnFilter({
    this.query = '',
    this.kind,
    this.categoryId,
    this.accountId,
    this.range,
    this.min,
    this.max,
  });
  final String query;
  final TxKind? kind;

  /// Kategori utama ikut memuat semua subkategorinya.
  final String? categoryId;
  final String? accountId;
  final DateRange? range;
  final int? min, max;

  /// Ada saringan selain teks pencarian.
  bool get active =>
      kind != null ||
      categoryId != null ||
      accountId != null ||
      range != null ||
      min != null ||
      max != null;

  TxnFilter copyWith({
    String? query,
    TxKind? Function()? kind,
    String? Function()? categoryId,
    String? Function()? accountId,
    DateRange? Function()? range,
    int? Function()? min,
    int? Function()? max,
  }) => TxnFilter(
    query: query ?? this.query,
    kind: kind == null ? this.kind : kind(),
    categoryId: categoryId == null ? this.categoryId : categoryId(),
    accountId: accountId == null ? this.accountId : accountId(),
    range: range == null ? this.range : range(),
    min: min == null ? this.min : min(),
    max: max == null ? this.max : max(),
  );

  /// Hasil saringan dari [list], urutannya dipertahankan.
  List<Txn> apply(Repository r, List<Txn> list) {
    final q = TxnQuery(r, query);
    final cats = categoryId == null
        ? null
        : {categoryId, for (final c in r.childrenOf(categoryId)) c.id};
    return [
      for (final t in list)
        if ((kind == null || t.kind == kind) &&
            (range == null || range!.contains(t.occurredAt)) &&
            (min == null || t.amount >= min!) &&
            (max == null || t.amount <= max!) &&
            (accountId == null ||
                t.accountId == accountId ||
                t.toAccountId == accountId) &&
            (cats == null ||
                (t.kind != TxKind.transfer &&
                    t.parts.any((p) => cats.contains(p.$1)))) &&
            q.matches(t))
          t,
    ];
  }
}
