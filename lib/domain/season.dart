/// Waktu dalam sehari dan suasana hari raya untuk lukisan dan Cipi.
library;

/// Bagian hari. [file] adalah akhiran berkas lukisannya.
enum DayPart {
  dawn('pagi'),
  day('siang'),
  dusk('sore'),
  night('malam');

  const DayPart(this.file);
  final String file;

  static DayPart of(DateTime t) => switch (t.hour) {
    >= 5 && < 9 => dawn,
    >= 9 && < 16 => day,
    >= 16 && < 19 => dusk,
    _ => night,
  };
}

enum Season { ramadan, lebaran, agustus, birthday }

/// Awal Ramadan dan 1 Syawal menurut kalender Umm al-Qura. Penetapan di
/// Indonesia bisa sehari berbeda, jadi ucapan Lebaran dimulai sehari
/// setelahnya supaya tidak pernah mendahului.
final _fasting = [
  for (final (a, b) in const [
    ('2026-02-18', '2026-03-20'),
    ('2027-02-08', '2027-03-09'),
    ('2028-01-28', '2028-02-26'),
    ('2029-01-16', '2029-02-14'),
    ('2030-01-05', '2030-02-04'),
    ('2030-12-26', '2031-01-24'),
    ('2031-12-15', '2032-01-14'),
    ('2032-12-04', '2033-01-02'),
    ('2033-11-23', '2033-12-23'),
    ('2034-11-12', '2034-12-12'),
    ('2035-11-01', '2035-12-01'),
    ('2036-10-20', '2036-11-19'),
    ('2037-10-10', '2037-11-08'),
    ('2038-09-30', '2038-10-29'),
    ('2039-09-19', '2039-10-19'),
    ('2040-09-07', '2040-10-07'),
  ])
    (DateTime.parse(a), DateTime.parse(b)),
];

/// Ulang tahun pengguna didahulukan. Yang lahir 29 Februari dirayakan 1 Maret
/// di tahun biasa, sama dengan hitungan umurnya.
bool isBirthday(DateTime? birth, DateTime now) {
  if (birth == null || !birth.isBefore(DateTime(now.year))) return false;
  final d = DateTime(now.year, birth.month, birth.day);
  return d.month == now.month && d.day == now.day;
}

/// Suasana hari ini, atau null di hari biasa.
Season? seasonOf(DateTime now, {DateTime? birth}) {
  if (isBirthday(birth, now)) return Season.birthday;
  final d = DateTime(now.year, now.month, now.day);
  for (final (fast, eid) in _fasting) {
    if (d.isBefore(fast)) break;
    if (!d.isAfter(eid)) return Season.ramadan;
    if (!d.isAfter(DateTime(eid.year, eid.month, eid.day + 7))) {
      return Season.lebaran;
    }
  }
  return now.month == 8 ? Season.agustus : null;
}
