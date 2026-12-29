/// Kurs dan harga emas dunia dari Frankfurter (rata-rata bank sentral), serta
/// harga kripto dari pasar Indodax.
/// Murni: hanya membaca jawabannya dan menghitung, tanpa jaringan.
library;

/// Satu troy ounce dalam gram, satuan harga emas dunia.
const troyOunceGrams = 31.1034768;

/// Kode emas dunia (satu troy ounce).
const goldCode = 'XAU';

/// Pasangan kripto di Indodax ("btcidr") dari kode yang diketik pengguna. Null
/// bila kodenya tidak mungkin sah.
String? coinPair(String code) {
  final c = code.trim().toLowerCase();
  return RegExp(r'^[a-z0-9]{2,12}$').hasMatch(c) ? '${c}idr' : null;
}

/// Membaca harga terakhir dari `{"ticker":{"last":"117136000",...}}`.
double? parseTicker(Object? json) {
  final t = json is Map ? json['ticker'] : null;
  final v = t is Map ? double.tryParse('${t['last']}') : null;
  return v == null || !v.isFinite || v <= 0 ? null : v;
}

/// Rupiah untuk satu unit [code] pada tanggal [date].
class RateQuote {
  const RateQuote(this.code, this.rate, this.date);
  final String code;
  final double rate;
  final DateTime date;

  /// Harga satu gram, bila [code] adalah emas.
  double get perGram => rate / troyOunceGrams;

  /// Dibulatkan secukupnya untuk kolom isian: 16.312,46 atau 107,2318.
  double get neat {
    final p = rate >= 1000 ? 100 : 10000;
    return (rate * p).round() / p;
  }

  Map<String, dynamic> toJson() => {
    'rate': rate,
    'date': date.toIso8601String().substring(0, 10),
  };

  /// Membaca `{"date":"2026-03-25","base":"USD","quote":"IDR","rate":16312}`.
  /// Null bila jawabannya untuk mata uang lain atau angkanya tidak wajar.
  static RateQuote? parse(String code, Object? json) {
    if (json is! Map) return null;
    if (json['base'] != null && json['base'] != code) return null;
    if (json['quote'] != null && json['quote'] != 'IDR') return null;
    final rate = json['rate'];
    final date = DateTime.tryParse('${json['date']}');
    if (rate is! num || date == null) return null;
    final v = rate.toDouble();
    if (!v.isFinite || v <= 0) return null;
    return RateQuote(code, v, DateTime(date.year, date.month, date.day));
  }
}
