/// Mencari kategori dari sebutan bebas: "makan" untuk Makanan.
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'quick_entry.dart';

/// Kategori yang namanya persis [name], atau diawali olehnya bila hanya satu.
Category? categoryNamed(Repository r, String name, {TxKind? kind}) {
  final n = name.trim().toLowerCase();
  if (n.length < 2) return null;
  final all = [
    for (final k
        in kind == null ? const [TxKind.expense, TxKind.income] : [kind])
      ...r.categoriesOf(k),
  ];
  final same = all.where((c) => c.name.toLowerCase() == n).toList();
  if (same.isNotEmpty) {
    // Nama utama menang atas subkategori yang bernama sama.
    return same.where((c) => c.parentId == null).firstOrNull ?? same.first;
  }
  if (n.length < 4) return null;
  final near = all.where((c) => c.name.toLowerCase().startsWith(n)).toList();
  return near.length == 1 ? near.first : null;
}

/// Seperti [categoryNamed], lalu ditebak dari kata kuncinya: "gojek" untuk
/// Transportasi.
Category? categoryLike(Repository r, String name, {TxKind? kind}) {
  if (categoryNamed(r, name, kind: kind) case final c?) return c;
  final p = parseQuick('$name 1', r.categories);
  final c = r.liveCategory(p?.categoryId);
  return c != null && (kind == null || c.kind == kind) ? c : null;
}
