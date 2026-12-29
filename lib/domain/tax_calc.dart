/// Perkiraan PPh Tahunan orang pribadi: penghasilan neto, PTKP, tarif Pasal 17,
/// kredit pajak, dan PPh final UMKM. Alat bantu, bukan pengganti Coretax.
library;

import 'dart:math';

import 'business.dart' show UmkmMonth, umkmTax;
import 'calc.dart' show maxAmount;

/// Aturan satu masa. Tambah baris baru bila PTKP atau tarifnya berubah.
class TaxRules {
  const TaxRules({
    required this.from,
    required this.self,
    required this.each,
    required this.brackets,
  });

  /// Tahun pajak pertama yang memakai aturan ini.
  final int from;

  /// PTKP diri sendiri (juga istri yang penghasilannya digabung), dan
  /// tambahan untuk kawin atau tiap tanggungan.
  final int self, each;

  /// (sampai, persen); lapisan terakhir tidak berbatas.
  final List<(int, int)> brackets;
}

const taxRules = <TaxRules>[
  TaxRules(
    from: 2022,
    self: 54000000,
    each: 4500000,
    brackets: [
      (60000000, 5),
      (250000000, 15),
      (500000000, 25),
      (5000000000, 30),
      (maxAmount, 35),
    ],
  ),
];

/// Tahun pajak pertama dan terakhir yang aturannya sudah dicek.
const taxFirstYear = 2022, taxCheckedYear = 2026;

TaxRules taxRulesOf(int year) =>
    taxRules.lastWhere((r) => r.from <= year, orElse: () => taxRules.first);

const ptkpStatuses = [
  'TK/0', 'TK/1', 'TK/2', 'TK/3', //
  'K/0', 'K/1', 'K/2', 'K/3',
  'K/I/0', 'K/I/1', 'K/I/2', 'K/I/3',
];

String ptkpLabel(String s) {
  final n = s.substring(s.length - 1);
  final kids = n == '0' ? 'tanpa tanggungan' : '$n tanggungan';
  return s.startsWith('TK')
      ? 'Tidak kawin, $kids'
      : s.startsWith('K/I')
      ? 'Kawin, penghasilan istri digabung, $kids'
      : 'Kawin, $kids';
}

int ptkpOf(String status, int year) {
  final r = taxRulesOf(year);
  final kids = (int.tryParse(status.split('/').last) ?? 0).clamp(0, 3);
  final wed = status.startsWith('K/');
  return r.self * (status.startsWith('K/I') ? 2 : 1) +
      r.each * (kids + (wed ? 1 : 0));
}

/// Angka yang bisa diisi di hitungan pajak; [key] disimpan di TaxYear.
enum TaxField {
  gross('Penghasilan bruto setahun', 'Dari bukti potong BPA1 atau BPA2'),
  months('Masa kerja', 'Berapa bulan bekerja tahun itu'),
  pension('Iuran pensiun dan JHT', 'Yang dipotong dari gajimu sendiri'),
  withheld(
    'PPh yang sudah dipotong',
    'Dari semua bukti potong yang tidak final',
  ),
  paid('Angsuran PPh 25', 'Yang sudah disetor sendiri tahun itu'),
  free('Penghasilan bruto pekerjaan bebas', 'Freelance, konten, jasa profesi'),
  norm('Norma penghitungan', 'Persen neto menurut profesi dan kotamu'),
  other(
    'Penghasilan neto lainnya',
    'Sewa barang, hadiah kena pajak, dan lainnya',
  ),
  zakat(
    'Zakat atau sumbangan wajib',
    'Hanya yang lewat lembaga resmi dan ada buktinya',
  );

  const TaxField(this.label, this.hint);
  final String label, hint;
}

class TaxResult {
  const TaxResult({
    required this.jobCost,
    required this.jobNet,
    required this.freeNet,
    required this.otherNet,
    required this.zakat,
    required this.ptkp,
    required this.taxable,
    required this.layers,
    required this.credit,
    required this.umkm,
  });
  final int jobCost, jobNet, freeNet, otherNet;

  /// Yang benar-benar mengurangi: tidak boleh membuat neto menjadi minus.
  final int zakat;
  final int ptkp;

  /// Penghasilan kena pajak, dibulatkan ke bawah ke ribuan rupiah.
  final int taxable;

  /// (persen, bagian penghasilan, pajaknya) tiap lapisan yang terpakai.
  final List<(int, int, int)> layers;
  final int credit;
  final List<UmkmMonth> umkm;

  int get net => jobNet + freeNet + otherNet;
  int get tax => layers.fold(0, (a, l) => a + l.$3);

  /// Positif = kurang bayar, negatif = lebih bayar.
  int get due => tax - credit;
  int get turnover => umkm.fold(0, (a, m) => a + m.omzet);
  int get umkmDue => umkm.fold(0, (a, m) => a + m.tax);
}

/// PPh Pasal 17 atas [taxable] menurut lapisannya.
List<(int, int, int)> taxLayers(int taxable, TaxRules r) {
  final out = <(int, int, int)>[];
  var from = 0;
  for (final (to, pct) in r.brackets) {
    if (taxable <= from) break;
    final part = min(taxable, to) - from;
    out.add((pct, part, part * pct ~/ 100));
    from = to;
  }
  return out;
}

/// [norm] dalam perseratus persen (5000 = 50%). [turnover] = omzet usaha UMKM
/// per bulan dari semua usaha, karena batas Rp500 juta dihitung per orang.
TaxResult taxCalc({
  required int year,
  required String ptkp,
  int gross = 0,
  int months = 12,
  int pension = 0,
  int free = 0,
  int norm = 5000,
  int other = 0,
  int zakat = 0,
  int withheld = 0,
  int paid = 0,
  List<int> turnover = const [],
}) {
  // Biaya jabatan 5%, paling banyak Rp500 ribu per bulan bekerja.
  final jobCost = min(gross * 5 ~/ 100, 500000 * months.clamp(1, 12));
  final jobNet = max(0, gross - jobCost - pension);
  final freeNet = (free * norm.clamp(0, 10000) / 10000).round();
  final net = jobNet + freeNet + other;
  final less = min(max(0, zakat), max(0, net));
  final free0 = ptkpOf(ptkp, year);
  final taxable = max(0, net - less - free0) ~/ 1000 * 1000;
  return TaxResult(
    jobCost: jobCost,
    jobNet: jobNet,
    freeNet: freeNet,
    otherNet: other,
    zakat: less,
    ptkp: free0,
    taxable: taxable,
    layers: taxLayers(taxable, taxRulesOf(year)),
    credit: withheld + paid,
    umkm: umkmTax(turnover),
  );
}

/// Batas lapor SPT tahun pajak [year].
DateTime taxDeadline(int year) => DateTime(year + 1, 3, 31);

/// Sumber aturan yang dipakai: (nama, isi, tautan).
const taxSources = <(String, String, String)>[
  (
    'PER-11/PJ/2025',
    'Formulir SPT dan kode harta di Coretax',
    'https://pajak.go.id/sites/default/files/2026-02/SPT%20Tahunan%20OP%20Kertas%20v20260205.pdf',
  ),
  (
    'UU 7/2021 (HPP)',
    'Tarif 5% sampai 35% dan PTKP',
    'https://pajak.go.id/sites/default/files/2023-01/SP-1%202023%20Gaji%205%20Juta%20Kena%20Pajak.pdf',
  ),
  (
    'PMK 168/2023',
    'Biaya jabatan 5%, paling banyak Rp6 juta setahun',
    'https://jdih.kemenkeu.go.id/api/download/e60a82e0-b218-40f5-9d18-b924aa1e11ce/2023pmkeuangan168.pdf',
  ),
  (
    'PP 55/2022 jo. PP 20/2026',
    'PPh final UMKM 0,5%, omzet sampai Rp500 juta bebas',
    'https://jdih.kemenkeu.go.id/api/download/d057ff82-50e7-4127-b66b-f704a36f071d/2026pp020.pdf',
  ),
  (
    'PMK 114/2025',
    'Syarat zakat dan sumbangan yang mengurangi pajak',
    'https://jdih.kemenkeu.go.id/api/download/956c4a77-a4bb-4c97-a4a9-989bc6a98c79/2025pmkeuangan114.pdf',
  ),
  (
    'PER-3/PJ/2026',
    'Siapa yang bebas lapor SPT',
    'https://ortax.org/aturan-baru-djp-tidak-semua-wp-di-bawah-ptkp-bebas-lapor-spt-tahunan',
  ),
];
