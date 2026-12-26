/// Umur dan inisial dari profil pengguna.
library;

/// Umur dalam tahun penuh pada [now], atau null bila [birth] di masa depan.
/// Yang lahir 29 Februari berulang tahun 1 Maret di tahun biasa.
int? ageOn(DateTime birth, DateTime now) {
  final passed =
      now.month > birth.month ||
      (now.month == birth.month && now.day >= birth.day);
  final age = now.year - birth.year - (passed ? 0 : 1);
  return age < 0 ? null : age;
}

/// "27 tahun", atau "Belum setahun" untuk bayi.
String ageLabel(int age) => age == 0 ? 'Belum setahun' : '$age tahun';

/// Huruf depan kata pertama dan terakhir: "Siti Nur Aini" menjadi "SA".
String initialsOf(String name) {
  final words = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  String first(String w) => String.fromCharCode(w.runes.first).toUpperCase();
  if (words.isEmpty) return '';
  return words.length == 1
      ? first(words.first)
      : first(words.first) + first(words.last);
}
