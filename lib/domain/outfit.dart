/// Baju Cipi: dipakai di mana pun Cipi muncul, terbuka lewat lencana.
library;

import 'season.dart';

enum Slot {
  head('Kepala'),
  eyes('Mata'),
  neck('Leher');

  const Slot(this.label);
  final String label;
}

enum Wear {
  caping('Caping', Slot.head, 'challenge1'),
  flower('Bunga', Slot.head, 'saver3'),
  blangkon('Blangkon', Slot.head, 'streak30'),
  crown('Mahkota', Slot.head, 'streak100'),
  glasses('Kacamata bulat', Slot.eyes, 'nospend5'),
  shades('Kacamata hitam', Slot.eyes, 'count1000'),
  scarf('Syal', Slot.neck, 'streak7'),
  bow('Dasi kupu-kupu', Slot.neck, 'count100'),
  medal('Kalung medali', Slot.neck, 'goal'),

  /// Dipakai sendiri di hari tertentu, tidak bisa dipilih.
  party('Topi ulang tahun', Slot.head, null),
  headband('Ikat merah putih', Slot.head, null);

  const Wear(this.label, this.slot, this.badge);
  final String label;
  final Slot slot;

  /// Lencana pembukanya; null = musiman.
  final String? badge;
}

/// Pilihan yang tersimpan (`settings.extra['cipi']`: slot ke nama baju).
Set<Wear> chosenWear(Object? saved) => {
  if (saved is Map)
    for (final w in Wear.values)
      if (w.badge != null && saved[w.slot.name] == w.name) w,
};

/// Yang dipakai hari ini: pilihan pengguna, ditambah topi musiman.
Set<Wear> wearToday(Object? saved, Season? season) {
  final hat = switch (season) {
    Season.birthday => Wear.party,
    Season.agustus => Wear.headband,
    _ => null,
  };
  final own = chosenWear(saved);
  return {
    for (final w in own)
      // Topi ulang tahun menang; ikat kepala hanya mengisi kepala yang kosong.
      if (!(hat == Wear.party && w.slot == Slot.head)) w,
    if (hat == Wear.party ||
        (hat != null && !own.any((w) => w.slot == Slot.head)))
      hat!,
  };
}
