/// Kode harta dan utang di SPT Tahunan orang pribadi (Coretax), Lampiran 1
/// PER-11/PJ/2025. Kode dan nama kolomnya mengikuti formulir itu.
library;

import '../data/models.dart';
import 'asset.dart';
import 'invest.dart' show investKindOf;

/// Tabel di Lampiran 1. [columns] = kolom formulir yang bisa diisi, dan
/// [info] = yang harus diketik sendiri.
enum TaxTable {
  cash(
    'Kas dan setara kas',
    [
      'Kode', 'Deskripsi', 'Nomor akun', 'Atas nama', 'Nama bank/institusi', //
      'Tahun perolehan', 'Saldo',
    ],
    ['Nomor akun', 'Atas nama', 'Nama bank/institusi'],
  ),
  receivable(
    'Piutang',
    [
      'Kode', 'Deskripsi', 'NIK/NPWP peminjam', 'Nama peminjam', //
      'Nilai piutang', 'Tahun dimulai', 'Saldo piutang saat ini',
    ],
    ['NIK/NPWP peminjam', 'Nama peminjam'],
  ),
  invest(
    'Investasi dan sekuritas',
    [
      'Kode', 'Deskripsi', 'NPWP institusi', 'Nama institusi', 'Nomor akun', //
      'Tahun perolehan', 'Harga perolehan', 'Nilai saat ini',
    ],
    ['Nama institusi', 'NPWP institusi', 'Nomor akun'],
  ),
  movable(
    'Harta bergerak',
    [
      'Kode', 'Deskripsi', 'Merek/model', 'Nomor polisi/registrasi', //
      'Atas nama', 'Tahun perolehan', 'Harga perolehan', 'Nilai saat ini',
    ],
    ['Merek/model', 'Nomor polisi/registrasi', 'Atas nama'],
  ),
  property(
    'Harta tidak bergerak',
    [
      'Kode', 'Deskripsi', 'Alamat', 'Luas tanah (m²)', //
      'Luas bangunan (m²)', 'Sumber kepemilikan', 'Nomor sertifikat',
      'Tahun perolehan', 'Harga perolehan', 'Nilai saat ini',
    ],
    [
      'Alamat', 'Luas tanah (m²)', 'Luas bangunan (m²)', //
      'Sumber kepemilikan', 'Nomor sertifikat',
    ],
  ),
  other(
    'Harta lainnya',
    [
      'Kode', 'Deskripsi', 'Tahun perolehan', 'Harga perolehan', //
      'Nilai saat ini', 'Bukti kepemilikan', 'Informasi tambahan',
    ],
    ['Bukti kepemilikan', 'Informasi tambahan'],
  ),
  debt(
    'Utang akhir tahun',
    [
      'Kode', 'Deskripsi', 'NIK/NPWP pemberi pinjaman', //
      'Nama pemberi pinjaman', 'Tahun peminjaman', 'Sisa utang',
    ],
    ['NIK/NPWP pemberi pinjaman', 'Nama pemberi pinjaman'],
  );

  const TaxTable(this.title, this.columns, this.info);
  final String title;
  final List<String> columns, info;
}

const taxCodes = <String, String>{
  '0101': 'Uang tunai',
  '0102': 'Tabungan',
  '0103': 'Giro',
  '0104': 'Deposito',
  '0105': 'Uang elektronik',
  '0106': 'Cek',
  '0107': 'Wesel',
  '0108': 'Surat berharga komersial',
  '0109': 'Setara kas lainnya',
  '0201': 'Piutang usaha',
  '0202': 'Piutang afiliasi',
  '0209': 'Piutang lainnya',
  '0301': 'Saham untuk dijual kembali',
  '0302': 'Saham non-bursa',
  '0303': 'Saham bursa',
  '0304': 'Obligasi perusahaan',
  '0305': 'Obligasi pemerintah Indonesia',
  '0306': 'Surat utang lainnya',
  '0307': 'Kontrak investasi kolektif',
  '0308': 'Instrumen derivatif',
  '0309': 'Penyertaan modal bukan saham',
  '0310': 'Asuransi',
  '0311': 'Unit link',
  '0399': 'Investasi lainnya',
  '0401': 'Sepeda',
  '0402': 'Sepeda motor',
  '0403': 'Mobil penumpang',
  '0404': 'Bus',
  '0405': 'Kendaraan angkutan jalan',
  '0406': 'Kendaraan tujuan khusus',
  '0407': 'Kereta',
  '0408': 'Pesawat terbang',
  '0409': 'Kapal',
  '0410': 'Mesin',
  '0411': 'Gerobak',
  '0412': 'Kapal pesiar',
  '0499': 'Harta bergerak lainnya',
  '0501': 'Tanah kosong',
  '0502': 'Tanah/bangunan tempat tinggal',
  '0503': 'Apartemen',
  '0504': 'Vessel',
  '0505': 'Tanah atau lahan untuk usaha',
  '0506': 'Tanah/bangunan untuk usaha',
  '0507': 'Tanah/bangunan yang disewakan',
  '0509': 'Harta tidak bergerak lainnya',
  '0601': 'Paten',
  '0602': 'Royalti',
  '0603': 'Merek dagang',
  '0699': 'Harta tidak berwujud lainnya',
  '0701': 'Emas batangan',
  '0702': 'Emas perhiasan',
  '0703': 'Batangan non-emas',
  '0704': 'Perhiasan non-emas',
  '0705': 'Permata',
  '0706': 'Barang seni dan antik',
  '0707': 'Peralatan olahraga khusus',
  '0708': 'Peralatan elektronik',
  '0709': 'Perabot rumah tangga',
  '0710': 'Peralatan kantor',
  '0711': 'Jet ski',
  '0712': 'Persediaan usaha',
  '0799': 'Harta lainnya',
  '101': 'Utang bank/lembaga keuangan',
  '102': 'Kartu kredit',
  '103': 'Utang afiliasi',
  '109': 'Utang lainnya',
};

TaxTable taxTableOf(String code) =>
    switch (code.length == 4 ? code.substring(0, 2) : '') {
      '01' => TaxTable.cash,
      '02' => TaxTable.receivable,
      '03' => TaxTable.invest,
      '04' => TaxTable.movable,
      '05' => TaxTable.property,
      '06' || '07' => TaxTable.other,
      _ => TaxTable.debt,
    };

/// Kode yang masuk akal untuk [e]: yang dipilih sendiri bila sah, lalu
/// tebakan dari jenisnya. [owed] = dompet yang saldonya minus.
String taxCodeOf(Entity e, {bool owed = false}) {
  final debt = owed || (e is Debt && e.kind == DebtKind.owe);
  final own = e.taxCode;
  if (own != null &&
      taxCodes.containsKey(own) &&
      (taxTableOf(own) == TaxTable.debt) == debt) {
    return own;
  }
  return switch (e) {
    Account() when owed => e.kind == 'credit' ? '102' : '101',
    Account() => switch (e.kind) {
      'cash' => '0101',
      'bank' => '0102',
      'ewallet' || 'emoney' => '0105',
      'investment' => '0399',
      _ => '0109',
    },
    Investment() => switch (investKindOf(e.kind).key) {
      'gold' => '0701',
      'fund' => '0307',
      'stock' || 'foreign' => '0303',
      'bond' => '0305',
      'deposit' => '0104',
      _ => '0399',
    },
    Debt(kind: DebtKind.lend) => '0209',
    Debt() => switch (e.loanKind) {
      'mortgage' || 'vehicle' || 'goods' || 'bank' || 'online' => '101',
      'coop' => '101',
      '' when e.isInstallment => '101',
      _ => '109',
    },
    OwnedAsset() => assetKindOf(e.kind).tax,
    Vehicle() => e.kind == VehicleKind.motor ? '0402' : '0403',
    _ => '0799',
  };
}

/// Pilihan kode untuk [e]; utang dan harta tidak tercampur.
List<String> taxCodeChoices(Entity e, {bool owed = false}) {
  final debt = owed || (e is Debt && e.kind == DebtKind.owe);
  return [
    for (final c in taxCodes.keys)
      if ((taxTableOf(c) == TaxTable.debt) == debt) c,
  ];
}
