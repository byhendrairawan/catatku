import 'package:intl/intl.dart';

import '../data/models.dart';

const bulan = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
const hariPendek = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min']; // index weekday-1
const hariPanjang = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

class Money {
  Money(this.s);
  final Settings s;
  static final _sep = NumberFormat.decimalPattern('id_ID');

  String num(int v) => s.thousandsSeparator ? _sep.format(v.abs()) : '${v.abs()}';

  /// [sign]: '-' atau '+' untuk menampilkan tanda.
  String call(int v, {String sign = ''}) {
    if (s.hideAmounts) return '••••';
    final p = s.showSymbol ? '${s.currencySymbol} ' : '';
    final sg = v < 0 || sign == '-' ? '−' : (sign == '+' ? '+' : '');
    return '$sg$p${num(v)}';
  }

  String short(int v) {
    if (s.hideAmounts) return '•';
    final a = v.abs();
    String f(double x) => x.toStringAsFixed(1).replaceAll('.0', '').replaceAll('.', ',');
    if (a >= 1000000000) return '${f(a / 1e9)}M';
    if (a >= 1000000) return '${f(a / 1e6)}jt';
    if (a >= 1000) return '${(a / 1000).round()}rb';
    return '$a';
  }
}

String fdate(DateTime d) => '${two(d.day)} ${bulan[d.month - 1]} ${d.year}';
String fday(DateTime d) => '${hariPanjang[d.weekday - 1]}, ${fdate(d)}';
String ftime(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
