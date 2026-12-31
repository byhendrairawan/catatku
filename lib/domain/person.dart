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

/// Hari sampai ulang tahun berikutnya: 0 bila hari ini. Yang lahir 29
/// Februari berulang tahun 1 Maret di tahun biasa, sama dengan [ageOn].
int daysToBirthday(DateTime birth, DateTime now) {
  final leap = birth.month == 2 && birth.day == 29;
  // UTC supaya selisih harinya tidak meleset di zona jam musim panas.
  DateTime on(int y) => leap && DateTime.utc(y, 2, 29).month != 2
      ? DateTime.utc(y, 3)
      : DateTime.utc(y, birth.month, birth.day);
  final today = DateTime.utc(now.year, now.month, now.day);
  var next = on(now.year);
  if (next.isBefore(today)) next = on(now.year + 1);
  return next.difference(today).inDays;
}

/// "Ulang tahun hari ini", "Ulang tahun besok", atau "Ulang tahun 12 hari
/// lagi".
String birthdayLabel(int days) => switch (days) {
  0 => 'Ulang tahun hari ini',
  1 => 'Ulang tahun besok',
  _ => 'Ulang tahun $days hari lagi',
};
