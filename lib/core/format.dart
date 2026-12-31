import 'package:intl/intl.dart';

import '../data/models.dart';
import '../domain/invest.dart' show parseUnits;

const bulanPanjang = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];
const bulan = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];
const hariPendek = [
  'Sen',
  'Sel',
  'Rab',
  'Kam',
  'Jum',
  'Sab',
  'Min',
]; // index weekday-1
const hariPanjang = [
  'Senin',
  'Selasa',
  'Rabu',
  'Kamis',
  'Jumat',
  'Sabtu',
  'Minggu',
];

class Money {
  Money(this.s);
  final Settings s;
  static final _sep = NumberFormat.decimalPattern('id_ID');

  String num(int v) =>
      s.thousandsSeparator ? _sep.format(v.abs()) : '${v.abs()}';

  /// [sign]: '-' atau '+' untuk menampilkan tanda.
  String call(int v, {String sign = ''}) {
    if (s.hideAmounts) return '••••';
    final p = s.showSymbol ? '${s.currencySymbol} ' : '';
    final sg = v < 0 || sign == '-'
        ? '−'
        : (sign == '+' || sign == '±' ? sign : '');
    return '$sg$p${num(v)}';
  }

  /// Untuk nominal di tengah kalimat: "Rp" tidak terpisah baris dari angkanya.
  String tight(int v, {String sign = ''}) =>
      call(v, sign: sign).replaceAll(' ', '\u00A0');

  /// Selalu tampil (untuk laporan/ekspor), mengabaikan "sembunyikan jumlah".
  String plain(int v) =>
      '${v < 0 ? '-' : ''}${s.currencySymbol} ${_sep.format(v.abs())}';

  /// Angka berpemisah ribuan tanpa simbol, untuk kolom sempit di struk.
  String number(int v) => '${v < 0 ? '-' : ''}${_sep.format(v.abs())}';

  String short(int v) {
    if (s.hideAmounts) return '•';
    final sg = v < 0 ? '−' : '';
    final a = v.abs();
    // Satu angka desimal, dibulatkan dengan bilangan bulat: 1.250.000 jadi
    // "1,3jt" dan 1.150.000 jadi "1,2jt" (pecahan biner tidak menggesernya).
    String f(int unit) {
      final t = (a * 10 + unit ~/ 2) ~/ unit;
      return t % 10 == 0 ? '${t ~/ 10}' : '${t ~/ 10},${t % 10}';
    }

    // Ambang memperhitungkan pembulatan: 999.600 jadi "1jt", bukan "1000rb".
    if (a >= 999950000000) return '$sg${f(1000000000000)}T';
    if (a >= 999950000) return '$sg${f(1000000000)}M';
    if (a >= 999500) return '$sg${f(1000000)}jt';
    // Di bawah 10rb desimalnya dipertahankan: 1.500 jadi "1,5rb", bukan "2rb".
    if (a >= 1000 && a < 9950) return '$sg${f(1000)}rb';
    if (a >= 1000) return '$sg${(a + 500) ~/ 1000}rb';
    return '$sg$a';
  }
}

String fdate(DateTime d) => '${two(d.day)} ${bulan[d.month - 1]} ${d.year}';
String fday(DateTime d) => '${hariPanjang[d.weekday - 1]}, ${fdate(d)}';
String ftime(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
String fshort(DateTime d) => '${d.day} ${bulan[d.month - 1]}';

/// "Hari ini", "Kemarin", atau nama hari + tanggal.
String relDay(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final diff = DateTime.utc(
    n.year,
    n.month,
    n.day,
  ).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  if (diff == 0) return 'Hari ini';
  if (diff == 1) return 'Kemarin';
  if (diff == -1) return 'Besok';
  return fday(d);
}

/// "3 hari lagi", "hari ini", "lewat 2 hari".
String dueLabel(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final diff = DateTime.utc(
    d.year,
    d.month,
    d.day,
  ).difference(DateTime.utc(n.year, n.month, n.day)).inDays;
  if (diff == 0) return 'hari ini';
  if (diff == 1) return 'besok';
  if (diff > 1) return '$diff hari lagi';
  return 'lewat ${-diff} hari';
}

/// Salam sesuai jam.
String greeting([DateTime? now]) {
  final h = (now ?? DateTime.now()).hour;
  if (h < 11) return 'Selamat pagi';
  if (h < 15) return 'Selamat siang';
  if (h < 19) return 'Selamat sore';
  return 'Selamat malam';
}

/// Persentase dengan koma desimal Indonesia: 0.967 menjadi "96,7%".
String fmtPercent(double ratio) =>
    '${(ratio * 100).toStringAsFixed(1).replaceAll('.', ',')}%';

/// Jumlah barang: bulat tanpa desimal, selain itu paling banyak dua angka
/// di belakang koma ("12,5").
String fmtQty(num q) => q == q.roundToDouble()
    ? '${q.round()}'
    : q
          .toStringAsFixed(2)
          .replaceAll(RegExp(r'\.?0+$'), '')
          .replaceAll('.', ',');

/// Kebalikan [fmtQty]: "1,5", "0.5", dan "1.000" (seribu). Nol bila kosong.
num parseQty(String s) {
  final t = s.trim();
  final v = parseUnits(t) ?? 0;
  final q = v == v.roundToDouble() ? v.round() : v;
  return t.startsWith('-') ? -q : q;
}

/// Paling banyak [max] huruf pertama, tanpa memotong emoji di tengahnya
/// (setengah emoji tampil sebagai tanda tanya).
String clipText(String s, int max) {
  if (s.length <= max) return s;
  final cut = s.codeUnitAt(max - 1) & 0xFC00 == 0xD800 ? max - 1 : max;
  return s.substring(0, cut);
}
