/// Perkiraan posisi kekayaan dibanding orang dewasa lain di Indonesia, dan
/// kelas pengeluaran menurut garis kemiskinan BPS.
///
/// Ini BUKAN desil resmi pemerintah (DTSEN). Desil resmi ditetapkan BPS per
/// keluarga dari banyak ciri (rumah, listrik, pekerjaan, dan lainnya), dan
/// tidak punya batas rupiah.
library;

import 'dart:math';

/// Batas kekayaan bersih per orang dewasa: (persentil, rupiah). Data World
/// Inequality Database rilis 15 Oktober 2026 (kekayaan 2024), dinaikkan ke
/// 2026 oleh Tesseract Research memakai pertumbuhan PDB per kapita.
/// Sumbernya hanya menulis persentil ke-10 "di bawah nol", jadi nol dipakai
/// sebagai batasnya.
const wealthMarks = <(double, int)>[
  (10, 0),
  (25, 8321000),
  (50, 122800000),
  (75, 418600000),
  (90, 1042000000),
  (95, 1736000000),
  (99, 3900000000),
  (99.9, 10880000000),
];
const wealthSource =
    'olahan Tesseract Research dari World Inequality Database, 2026';
const wealthSourceUrl = 'https://www.researchtesseract.com/indonesia';

/// Persentil 0 sampai 99,9 untuk kekayaan bersih [v] per orang dewasa. Di
/// antara dua batas nilainya ditaksir.
double wealthPercentile(int v) {
  if (v < 0) return 5;
  for (var i = 1; i < wealthMarks.length; i++) {
    final (p0, a) = wealthMarks[i - 1];
    final (p1, b) = wealthMarks[i];
    if (v >= b) continue;
    // Kekayaan menyebar berlipat, bukan bertambah rata.
    final t = a <= 0 ? v / b : log(v / a) / log(b / a);
    return p0 + (p1 - p0) * t;
  }
  return wealthMarks.last.$1;
}

/// Desil 1 (terbawah) sampai 10 (teratas).
int decileOf(double percentile) => (percentile ~/ 10 + 1).clamp(1, 10);

/// Level kekayaan. Julukannya pilihan Celengin; batasnya dari [wealthMarks].
class WealthLevel {
  const WealthLevel(this.name, this.icon, this.color, this.from, this.about);
  final String name, icon;
  final int color;

  /// Kekayaan bersih per orang dewasa untuk masuk level ini.
  final int from;
  final String about;
}

const wealthLevels = <WealthLevel>[
  WealthLevel(
    'Miskin',
    'leaf',
    0xFF868E96,
    -1000000000000000,
    'Seperempat terbawah orang dewasa di Indonesia',
  ),
  WealthLevel(
    'Perintis',
    'plant',
    0xFF0CA678,
    8321000,
    'Di atas seperempat terbawah',
  ),
  WealthLevel(
    'Juragan',
    'store',
    0xFFE8590C,
    122800000,
    'Di atas separuh orang dewasa',
  ),
  WealthLevel('Boss', 'brief', 0xFF1C7ED6, 418600000, 'Masuk 25% teratas'),
  WealthLevel('Sultan', 'crown', 0xFFF59F00, 1042000000, 'Masuk 10% teratas'),
  WealthLevel(
    'Crazy Rich',
    'diamond',
    0xFFAE3EC9,
    3900000000,
    'Masuk 1% teratas',
  ),
  WealthLevel(
    'Konglomerat',
    'building',
    0xFF0F5C4D,
    10880000000,
    'Masuk 0,1% teratas',
  ),
];

/// Urutan level untuk [v], mulai dari 0.
int wealthLevelIndex(int v) => wealthLevels.lastIndexWhere((l) => v >= l.from);

// ---------------------------------------------------------------- kelas pengeluaran

/// Garis kemiskinan nasional per orang per bulan (BPS, Maret 2026).
const povertyLine2026 = 669235;
const classSource = 'BPS, garis kemiskinan Maret 2026';
const classSourceUrl =
    'https://www.cnbcindonesia.com/news/20261222141944-4-796372/awas-jangan-keliru-begini-hitungan-garis-kemiskinan-di-indonesia';

/// Kelas menurut Bank Dunia seperti dipakai BPS: (nama, mulai dari kelipatan
/// garis kemiskinan).
const spendClasses = <(String, double)>[
  ('Di bawah garis kemiskinan', 0),
  ('Rentan miskin', 1),
  ('Menuju kelas menengah', 1.5),
  ('Kelas menengah', 3.5),
  ('Kelas atas', 17),
];

/// Batas bawah kelas ke-[i] dalam rupiah per orang per bulan.
int spendClassFrom(int i) => (spendClasses[i].$2 * povertyLine2026).round();

/// Urutan kelas untuk pengeluaran [perPerson] sebulan.
int spendClassIndex(int perPerson) {
  for (var i = spendClasses.length - 1; i > 0; i--) {
    if (perPerson >= spendClassFrom(i)) return i;
  }
  return 0;
}

/// Cek desil resmi keluarga.
const officialDecileUrl = 'https://cekbansos.kemensos.go.id';
