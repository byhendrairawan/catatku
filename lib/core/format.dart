import 'package:intl/intl.dart';

import '../data/models.dart';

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
    final sg = v < 0 || sign == '-' ? '−' : (sign == '+' ? '+' : '');
    return '$sg$p${num(v)}';
  }

  /// Selalu tampil (untuk laporan/ekspor), mengabaikan "sembunyikan jumlah".
  String plain(int v) =>
      '${v < 0 ? '-' : ''}${s.currencySymbol} ${_sep.format(v.abs())}';

  String short(int v) {
    if (s.hideAmounts) return '•';
    final a = v.abs();
    String f(double x) =>
        x.toStringAsFixed(1).replaceAll('.0', '').replaceAll('.', ',');
    if (a >= 1000000000) return '${f(a / 1e9)}M';
    if (a >= 1000000) return '${f(a / 1e6)}jt';
    if (a >= 1000) return '${(a / 1000).round()}rb';
    return '$a';
  }
}

String fdate(DateTime d) => '${two(d.day)} ${bulan[d.month - 1]} ${d.year}';
String fday(DateTime d) => '${hariPanjang[d.weekday - 1]}, ${fdate(d)}';
String ftime(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
String fshort(DateTime d) => '${d.day} ${bulan[d.month - 1]}';

/// "Hari ini", "Kemarin", atau nama hari + tanggal.
String relDay(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final diff = DateTime(
    n.year,
    n.month,
    n.day,
  ).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (diff == 0) return 'Hari ini';
  if (diff == 1) return 'Kemarin';
  if (diff == -1) return 'Besok';
  return fday(d);
}

/// "3 hari lagi", "hari ini", "lewat 2 hari".
String dueLabel(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final diff = DateTime(
    d.year,
    d.month,
    d.day,
  ).difference(DateTime(n.year, n.month, n.day)).inDays;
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
