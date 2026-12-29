/// Dasar semua model: [Entity], penggabungan suntingan, serta tanggal dan warna
/// di JSON.
library;

import 'dart:convert';

typedef Json = Map<String, dynamic>;

/// Isi [latest] ditambah yang benar-benar diubah pengguna: kolom di [mine] yang
/// berbeda dari [opened], yaitu isi saat lembar dibuka. Perubahan dari perangkat
/// lain di kolom yang tidak disentuh jadi tidak tertimpa.
Json mergeEdits(Json opened, Json mine, Json latest) => {
  ...latest,
  for (final k in mine.keys)
    if (jsonEncode(mine[k]) != jsonEncode(opened[k])) k: mine[k],
};

/// Nomor rekening atau kartu tanpa spasi, titik, dan strip.
String cleanNumber(String s) => s.replaceAll(RegExp('[^0-9A-Za-z+]'), '');

/// Nomor kartu 16 angka dibaca per empat angka, yang lain apa adanya.
String groupNumber(String n) => RegExp(r'^\d{16}$').hasMatch(n)
    ? n.replaceAllMapped(RegExp(r'\d{4}(?=\d)'), (m) => '${m[0]} ')
    : n;

abstract class Entity {
  Entity({
    required this.id,
    DateTime? updatedAt,
    this.deleted = false,
    this.dirty = false,
    Json? extra,
  }) : updatedAt = updatedAt ?? DateTime.now().toUtc(),
       extra = extra ?? {};

  final String id;
  DateTime updatedAt;
  bool deleted;
  bool dirty;

  /// Kolom tambahan yang tidak dikenal versi ini (mis. penanda data contoh), disimpan apa adanya.
  final Json extra;

  /// Kode harta atau utang di SPT yang dipilih sendiri; null = tebakan.
  String? get taxCode => extra['tax_code'] as String?;
  set taxCode(String? v) =>
      v == null ? extra.remove('tax_code') : extra['tax_code'] = v;

  /// Keterangan tambahan untuk SPT, mis. alamat atau nomor sertifikat. Kunci
  /// yang dipakai ada di TaxTable (domain/tax_codes.dart).
  Map<String, String> get taxInfo => {
    for (final e in (extra['tax_info'] as Map? ?? const {}).entries)
      '${e.key}': '${e.value}',
  };
  set taxInfo(Map<String, String> v) {
    final keep = {
      for (final e in v.entries)
        if (e.value.trim().isNotEmpty) e.key: e.value.trim(),
    };
    keep.isEmpty ? extra.remove('tax_info') : extra['tax_info'] = keep;
  }

  Json fields();

  Json toJson() => {
    ...extra,
    ...fields(),
    'id': id,
    'updated_at': updatedAt.toIso8601String(),
    'deleted': deleted,
    'dirty': dirty,
  };
}

DateTime jsonTime(Object? v) =>
    v == null ? DateTime.now().toUtc() : DateTime.parse(v as String).toUtc();

Json jsonExtra(Json j, List<String> known) => {
  for (final e in j.entries)
    if (!known.contains(e.key) &&
        !const ['id', 'updated_at', 'deleted', 'dirty'].contains(e.key))
      e.key: e.value,
};

String two(int n) => n.toString().padLeft(2, '0');

/// Tengah malam (waktu lokal) pada tanggal [d].
///
/// Membuat DateTime lokal cukup mahal (tiap kali membaca zona waktu dari
/// sistem), padahal ribuan transaksi hanya punya ratusan tanggal berbeda,
/// jadi hasilnya disimpan.
DateTime dayOf(DateTime d) {
  final k = d.year * 512 + d.month * 32 + d.day;
  final hit = _dayCache[k];
  if (hit != null) return hit;
  if (_dayCache.length > 20000) _dayCache.clear();
  return _dayCache[k] = DateTime(d.year, d.month, d.day);
}

final _dayCache = <int, DateTime>{};

String ymd(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';

DateTime parseYmd(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

String colorToHex(int c) =>
    '#${(c & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

int hexToColor(Object? v) {
  if (v is int) return v;
  final s = (v as String? ?? '#e5e5e5').replaceAll('#', '');
  return 0xFF000000 | int.parse(s, radix: 16);
}
