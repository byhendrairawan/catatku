/// Membaca isi kode QRIS (standar EMVCo yang dipakai Bank Indonesia): nama
/// toko, kota, nominal bila tercantum, dan jenis usahanya. Tidak membayar apa
/// pun; hanya untuk mengisi catatan.
library;

class Qris {
  const Qris({
    required this.merchant,
    required this.city,
    required this.mcc,
    this.amount,
    this.dynamic = false,
    this.validCrc = false,
  });

  final String merchant, city, mcc;

  /// Nominal yang tercantum di QRIS dinamis (struk kasir), dalam rupiah.
  final int? amount;

  /// QRIS dinamis dibuat per transaksi; yang statis ditempel di meja.
  final bool dynamic;

  /// Kode pemeriksanya cocok (kode tidak rusak atau terpotong).
  final bool validCrc;
}

/// Pasangan tag dan isinya. Null bila susunannya rusak.
Map<String, String>? _tlv(String s) {
  final out = <String, String>{};
  var i = 0;
  while (i < s.length) {
    if (i + 4 > s.length) return null;
    final tag = s.substring(i, i + 2);
    final len = int.tryParse(s.substring(i + 2, i + 4));
    if (len == null || i + 4 + len > s.length) return null;
    out[tag] = s.substring(i + 4, i + 4 + len);
    i += 4 + len;
  }
  return out;
}

/// CRC-16/CCITT-FALSE, seperti di QRIS.
String qrisCrc(String s) {
  var crc = 0xFFFF;
  for (final b in s.codeUnits) {
    crc ^= b << 8;
    for (var k = 0; k < 8; k++) {
      crc = (crc & 0x8000) != 0 ? ((crc << 1) ^ 0x1021) : crc << 1;
      crc &= 0xFFFF;
    }
  }
  return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
}

/// Isi QRIS, atau null bila [code] bukan QRIS.
Qris? parseQris(String code) {
  final s = code.trim();
  if (!s.startsWith('000201')) return null;
  final t = _tlv(s);
  if (t == null || t['00'] != '01') return null;
  // QRIS Indonesia: negara ID dan rupiah.
  if (t['58'] != null && t['58'] != 'ID') return null;
  final crcAt = s.lastIndexOf('6304');
  final valid =
      crcAt >= 0 &&
      crcAt + 8 == s.length &&
      qrisCrc(s.substring(0, crcAt + 4)) ==
          s.substring(crcAt + 4).toUpperCase();
  final raw = t['54'];
  final amount = raw == null ? null : double.tryParse(raw)?.round();
  return Qris(
    merchant: (t['59'] ?? '').trim(),
    city: (t['60'] ?? '').trim(),
    mcc: t['52'] ?? '',
    amount: amount != null && amount > 0 ? amount : null,
    dynamic: t['01'] == '12',
    validCrc: valid,
  );
}

/// Nama kategori utama bawaan yang cocok dengan kode jenis usaha (MCC).
String? qrisCategory(String mcc) {
  final n = int.tryParse(mcc);
  if (n == null) return null;
  return switch (n) {
    5812 || 5813 || 5814 => 'Makanan',
    5411 || 5412 || 5422 || 5441 || 5451 || 5462 || 5499 => 'Belanja',
    5310 || 5311 || 5331 || 5399 => 'Belanja',
    5541 || 5542 || 5983 => 'Kendaraan',
    4111 || 4121 || 4131 || 4789 || 7523 => 'Transportasi',
    5912 || 8011 || 8021 || 8062 || 8099 => 'Kesehatan',
    5611 || 5621 || 5651 || 5661 || 5691 || 5699 => 'Pakaian',
    7230 || 7298 => 'Perawatan diri',
    7210 || 7211 || 7216 => 'Kebersihan & laundry',
    4814 || 4816 || 4899 => 'Internet & Pulsa',
    7832 || 7841 || 7991 || 7996 || 7999 => 'Hiburan',
    7997 || 7941 => 'Olahraga',
    8211 || 8220 || 8241 || 8244 || 8299 || 5942 || 5943 => 'Pendidikan',
    8398 || 8661 => 'Zakat & sedekah',
    4411 || 4511 || 4722 || 7011 => 'Liburan',
    _ => null,
  };
}

const _forms = {
  'PT',
  'CV',
  'UD',
  'TB',
  'KUD',
  'RM',
  'RS',
  'SPBU',
  'BRI',
  'BCA',
  'BNI',
};

/// Nama toko yang enak dibaca: "WARUNG BU ANI" jadi "Warung Bu Ani".
String qrisName(String raw) => raw
    .trim()
    .split(RegExp(r'\s+'))
    .map((w) {
      if (w.isEmpty) return w;
      // Bentuk usaha tetap huruf besar: "PT", "CV", "UD".
      if (_forms.contains(w.toUpperCase())) return w.toUpperCase();
      return w[0].toUpperCase() + w.substring(1).toLowerCase();
    })
    .join(' ');
