/// Pencarian kategori: cocokkan nama, nama induk, dan kata kunci umum
/// (mis. "odol" menemukan Perawatan diri › Pasta gigi).
library;

import '../core/icons.dart' show categoryIconGroups, iconLabels;
import '../data/models.dart';
import 'quick_entry.dart' show categoryKeywords;

String _norm(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9 ]+'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Mencari di [cats] (satu jenis, belum dihapus). [parentOf] memberi induk
/// sebuah kategori (null bila kategori utama). Hasil diurutkan dari yang paling
/// cocok; kategori utama sebelum subkategorinya bila skornya sama.
List<Category> searchCategories(
  List<Category> cats,
  String query, {
  required Category? Function(Category c) parentOf,
}) {
  final q = _norm(query);
  if (q.isEmpty) return const [];
  final words = q.split(' ');
  final scored = <(Category, int)>[];
  for (final c in cats) {
    if (c.deleted) continue;
    final name = _norm(c.name);
    final parent = parentOf(c);
    final pname = parent == null ? '' : _norm(parent.name);
    final keys = categoryKeywords(c.name).map(_norm).toList();
    var score = 0;
    if (name == q) {
      score = 100;
    } else if (name.startsWith(q)) {
      score = 80;
    } else if (name.split(' ').any((w) => w.startsWith(q))) {
      score = 70;
    } else if (name.contains(q)) {
      score = 60;
    } else if (keys.any((k) => k == q)) {
      score = 55;
    } else if (keys.any((k) => k.startsWith(q) || k.contains(' $q'))) {
      score = 45;
    } else {
      // Semua kata harus cocok dengan nama, induk, atau kata kunci.
      final hay = [name, pname, ...keys].join(' ');
      if (words.every((w) => hay.contains(w))) {
        score = words.any((w) => name.contains(w)) ? 35 : 20;
      }
    }
    if (score == 0) continue;
    // Utama sedikit di atas sub bila namanya sendiri yang cocok.
    if (parent == null && score >= 60) score += 1;
    // Lewat kata kunci: subkategori lebih spesifik daripada induknya.
    if (parent != null && score < 60) score += 2;
    scored.add((c, score));
  }
  scored.sort((a, b) {
    final s = b.$2.compareTo(a.$2);
    return s != 0 ? s : a.$1.sort.compareTo(b.$1.sort);
  });
  return [for (final x in scored) x.$1];
}

/// Ikon kategori yang cocok dengan [query]: menurut nama ikonnya, lalu menurut
/// kategori di [cats] yang memakainya ("tilang" menemukan timbangan).
List<String> searchIcons(String query, Iterable<Category> cats) {
  final q = _norm(query);
  if (q.isEmpty) return const [];
  bool starts(String s) => _norm(s).split(' ').any((w) => w.startsWith(q));
  bool hit(String s) => starts(s) || _norm(s).contains(q);
  final used = {
    for (final c in cats)
      if (!c.deleted &&
          (hit(c.name) || categoryKeywords(c.name).any((k) => starts(k))))
        c.icon,
  };
  final all = [for (final g in categoryIconGroups.values) ...g];
  final named = [
    for (final k in all)
      if (hit(iconLabels[k] ?? k)) k,
  ];
  return {...named, ...all.where(used.contains)}.toList();
}
