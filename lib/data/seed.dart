import 'models.dart';
import 'repository.dart';

/// Palet kategori: 24 nada jernih (dibedakan menurut rona) yang tetap kontras
/// di mode terang dan gelap. 12 nada pertama jangan diubah urutannya: dipakai
/// lewat indeks di beberapa tempat.
const palette = [
  0xFFE8590C,
  0xFFD6336C,
  0xFF0CA678,
  0xFF1C7ED6,
  0xFF7048E8,
  0xFFF59F00,
  0xFFAE3EC9,
  0xFF5C940D,
  0xFF0B7285,
  0xFFC2255C,
  0xFF3B5BDB,
  0xFF495057,
  0xFFCE2222,
  0xFFCE4422,
  0xFFCEB122,
  0xFFB7CE22,
  0xFF3ECE22,
  0xFF22CE3E,
  0xFF22CE69,
  0xFF22CEC0,
  0xFF2222CE,
  0xFF7822CE,
  0xFFCE22C0,
  0xFFCE228F,
];

/// Nama warna [palette] untuk pembaca layar, urutannya sama.
const paletteNames = [
  'Oranye tua',
  'Merah muda',
  'Hijau zamrud',
  'Biru',
  'Ungu',
  'Kuning emas',
  'Ungu anggrek',
  'Hijau lumut',
  'Biru laut',
  'Merah marun',
  'Biru nila',
  'Abu-abu',
  'Merah',
  'Merah bata',
  'Kuning',
  'Hijau limau',
  'Hijau terang',
  'Hijau daun',
  'Hijau mint',
  'Toska',
  'Biru tua',
  'Ungu tua',
  'Magenta',
  'Merah jambu',
];

/// Isi tiap baris: nama, ikon, dan (bila ada) versi migrasi yang menambahkannya.
/// Kategori utama pengeluaran, urut dari yang paling sering dipakai.
/// Nama lama jangan diganti: dipakai untuk mencocokkan data pengguna lama.
const _expense = [
  ['Makanan', 'food'],
  ['Kopi', 'coffee'],
  ['Belanja', 'cart'],
  ['Transportasi', 'bus'],
  ['Perawatan diri', 'lotus'],
  ['Kebersihan & laundry', 'laundry'],
  ['Internet & Pulsa', 'wifi'],
  ['Langganan', 'app'],
  ['Tagihan', 'receipt'],
  ['Listrik', 'bolt'],
  ['Rumah', 'home'],
  ['Rokok', 'cigarette'],
  ['Biaya bank & admin', 'bank'],
  ['Kesehatan', 'health'],
  ['Hiburan', 'popcorn'],
  ['Hobi & kerajinan', 'yarn', '9'],
  ['Pakaian', 'shirt'],
  ['Kendaraan', 'car'],
  ['Sepeda', 'bicycle'],
  ['Olahraga', 'gym'],
  ['Pendidikan', 'edu'],
  ['Pekerjaan', 'brief', '5'],
  ['Iklan & promosi', 'megaphone', '6'],
  ['Anak', 'baby'],
  ['Orang tua & keluarga', 'heart', '5'],
  ['Pasangan & kencan', 'loveletter', '9'],
  ['Hewan', 'paw'],
  ['Liburan', 'plane'],
  ['Game', 'game'],
  ['Hadiah', 'gift'],
  ['Sosial', 'people'],
  ['Hari raya', 'ketupat', '5'],
  ['Hajatan', 'party', '5'],
  ['Zakat & sedekah', 'mosque'],
  ['Ibadah', 'pray', '5'],
  ['Cicilan', 'credit'],
  ['Asuransi', 'shield'],
  ['Pajak', 'scales'],
  ['Dokumen & surat', 'idcard', '5'],
  ['Pertanian & ternak', 'plant', '8'],
  ['Tak terduga', 'umbrella', '8'],
  ['Lainnya', 'dots'],
];

/// Warna khas tiap kategori utama bawaan (subkategori ikut warna induknya).
const rootColors = <String, int>{
  'Makanan': 0xFFE8590C,
  'Kopi': 0xFFCE4422,
  'Belanja': 0xFFD6336C,
  'Transportasi': 0xFF1C7ED6,
  'Perawatan diri': 0xFFCE22C0,
  'Kebersihan & laundry': 0xFF22CEC0,
  'Internet & Pulsa': 0xFF0B7285,
  'Langganan': 0xFF7822CE,
  'Tagihan': 0xFF3B5BDB,
  'Listrik': 0xFFF59F00,
  'Rumah': 0xFF0CA678,
  'Rokok': 0xFF495057,
  'Biaya bank & admin': 0xFF2222CE,
  'Kesehatan': 0xFFCE2222,
  'Hiburan': 0xFFAE3EC9,
  'Pakaian': 0xFFCE228F,
  'Kendaraan': 0xFF3B5BDB,
  'Sepeda': 0xFF3ECE22,
  'Olahraga': 0xFF22CE69,
  'Pendidikan': 0xFF7048E8,
  'Anak': 0xFFCEB122,
  'Hewan': 0xFFB7CE22,
  'Liburan': 0xFF22CE3E,
  'Game': 0xFF7048E8,
  'Hadiah': 0xFFC2255C,
  'Sosial': 0xFFE8590C,
  'Zakat & sedekah': 0xFF5C940D,
  'Cicilan': 0xFFC2255C,
  'Asuransi': 0xFF0B7285,
  'Pajak': 0xFF495057,
  'Lainnya': 0xFF495057,
  'Orang tua & keluarga': 0xFFD6336C,
  'Hari raya': 0xFF0CA678,
  'Hajatan': 0xFFAE3EC9,
  'Ibadah': 0xFF5C940D,
  'Pekerjaan': 0xFF0B7285,
  'Iklan & promosi': 0xFF1C7ED6,
  'Dokumen & surat': 0xFF3B5BDB,
  'Pertanian & ternak': 0xFF5C940D,
  'Tak terduga': 0xFFCE2222,
  'Hobi & kerajinan': 0xFFCE22C0,
  'Pasangan & kencan': 0xFFCE228F,
  // pendapatan
  'Royalti & lisensi': 0xFFAE3EC9,
  'Gaji': 0xFF0CA678,
  'Bonus': 0xFFF59F00,
  'Bonus penjualan': 0xFFCE4422,
  'Komisi': 0xFF7048E8,
  'THR': 0xFFD6336C,
  'Lembur': 0xFF1C7ED6,
  'Penjualan': 0xFFE8590C,
  'Investasi': 0xFF22CE69,
  'Sampingan': 0xFF0B7285,
  'Reimburse': 0xFF3B5BDB,
  'Kiriman/uang saku': 0xFFCEB122,
  'Beasiswa': 0xFF7822CE,
  'Bunga & cashback': 0xFF22CEC0,
  'Klaim & pengembalian': 0xFF0B7285,
  'Bantuan & subsidi': 0xFF5C940D,
  'Dapat arisan': 0xFFAE3EC9,
  'Sewa & kos': 0xFF7048E8,
};

int colorFor(String name, int i) =>
    rootColors[name] ?? palette[i % palette.length];

/// Subkategori bawaan (khas kebutuhan sehari-hari di Indonesia), per kategori utama.
const subcategories = <String, List<List<String>>>{
  'Makanan': [
    ['Nasi & lauk', 'food'],
    ['Minuman & es', 'drink'],
    ['Jajan & camilan', 'snack'],
    ['Air galon', 'galon'],
    ['Bahan masak', 'cook'],
    ['Beras', 'rice'],
    ['Sayur & buah', 'veggie'],
    ['Daging, ikan & telur', 'fish'],
    ['Roti & kue', 'bread'],
    ['Pesan antar', 'scooter'],
    ['Makan di restoran', 'bowl'],
    ['Minyak & bumbu', 'cook', '5'],
    ['Mi instan & frozen food', 'noodle', '5'],
    ['Katering & bekal', 'bento', '5'],
    ['Buka puasa & sahur', 'bowl', '5'],
    ['Makanan cepat saji', 'burger', '8'],
    ['Es krim & dessert', 'icecream', '8'],
    ['Bakso & mi ayam', 'noodle', '9'],
    ['Sate & bakaran', 'satay', '9'],
    ['Gorengan', 'friedshrimp', '9'],
    ['Sarapan', 'pancake', '9'],
    ['Seafood', 'shrimp', '9'],
    ['Makanan Jepang & Korea', 'sushi', '9'],
    ['Salad & makanan sehat', 'salad', '9'],
    ['Buah potong & rujak', 'watermelon', '9'],
    ['Sambal & kerupuk', 'chili', '9'],
    ['Cokelat & permen', 'chocolate', '9'],
    ['Warteg & warung makan', 'bowl', '10'],
    ['Angkringan & wedangan', 'rice', '10'],
    ['Martabak & terang bulan', 'pancake', '10'],
    ['Susu & sereal', 'drink', '10'],
    ['Lauk matang & rantangan', 'bento', '10'],
  ],
  'Kopi': [
    ['Kopi kafe', 'coffee'],
    ['Kopi sachet & bubuk', 'coffeebean'],
    ['Teh & susu', 'tea'],
    ['Warkop & kopi keliling', 'coffee', '5'],
    ['Boba & minuman kekinian', 'boba', '9'],
    ['Matcha & teh', 'tea', '9'],
  ],
  'Belanja': [
    ['Kebutuhan harian', 'cart'],
    ['Online shop', 'package'],
    ['Elektronik', 'phone'],
    ['Peralatan rumah tangga', 'basket'],
    ['Gadget & aksesoris', 'headphones'],
    ['Belanja pasar', 'basket', '5'],
    ['Perlengkapan dapur', 'cook', '5'],
    ['Ongkir & kirim paket', 'truck', '5'],
    ['Barang bekas & thrift', 'bag', '8'],
    ['Cetak foto & bingkai', 'camera2', '8'],
    ['Belanja bulanan', 'cart', '9'],
    ['Perkakas', 'toolbox', '9'],
    ['Baterai & senter', 'battery', '9'],
    ['Bunga & tanaman hias', 'bouquet', '9'],
    ['Supermarket & hypermarket', 'cart', '10'],
    ['Tukang sayur keliling', 'veggie', '10'],
    ['Plastik & kemasan', 'package', '10'],
  ],
  'Transportasi': [
    ['Bensin', 'fuel'],
    ['Parkir', 'parking'],
    ['Tol', 'toll'],
    ['Ojek online', 'ojek'],
    ['Angkutan umum', 'train'],
    ['Taksi', 'taxi'],
    ['Tiket bus & kereta', 'ticket'],
    ['Isi saldo e-toll', 'card', '5'],
    ['Travel & shuttle', 'bus', '5'],
    ['Kapal & feri', 'boat', '5'],
    ['Sewa kendaraan', 'key', '5'],
    ['Cas kendaraan listrik', 'plug', '5'],
    ['Becak & ojek pangkalan', 'motor', '8'],
    ['MRT & LRT', 'metro', '9'],
    ['Bajaj', 'bajaj', '9'],
    ['Sewa sepeda & skuter', 'kickscooter', '9'],
    ['Parkir langganan', 'parking', '10'],
    ['Isi angin ban', 'tire', '10'],
  ],
  'Perawatan diri': [
    ['Potong rambut', 'cut'],
    ['Sabun mandi', 'shower'],
    ['Sampo', 'bath'],
    ['Sikat gigi', 'tooth'],
    ['Pasta gigi', 'tooth'],
    ['Sabun muka', 'dropper'],
    ['Deodoran', 'spray'],
    ['Parfum', 'spray'],
    ['Skincare', 'lotus'],
    ['Kosmetik', 'cosmetic'],
    ['Alat cukur', 'razor'],
    ['Salon & spa', 'hairdryer', '5'],
    ['Pijat & urut', 'lotus', '5'],
    ['Pembalut', 'blood', '5'],
    ['Kuku & alis', 'cosmetic', '8'],
    ['Alat rambut & catok', 'hairdryer', '9'],
    ['Lotion & tabir surya', 'sun', '9'],
  ],
  'Kebersihan & laundry': [
    ['Laundry', 'laundry'],
    ['Sabun cuci', 'basket'],
    ['Sabun cuci piring', 'water'],
    ['Pewangi & pembersih', 'spray'],
    ['Tisu', 'tissue'],
    ['Alat kebersihan', 'broom'],
    ['Obat nyamuk & serangga', 'spray', '5'],
    ['Cuci sepatu & tas', 'sneaker', '9'],
    ['Cuci karpet & sofa', 'sofa', '9'],
    ['Kantong & tempat sampah', 'trash', '9'],
    ['Sedot WC & saluran', 'toilet', '9'],
  ],
  'Internet & Pulsa': [
    ['Pulsa', 'phone'],
    ['Paket data', 'signal'],
    ['WiFi rumah', 'wifi'],
    ['Kartu SIM & roaming', 'sim', '5'],
    ['Voucher WiFi', 'wifi', '8'],
    ['Domain & hosting', 'cloud', '8'],
    ['Modem & router', 'signal', '9'],
    ['Paket telepon & SMS', 'phone', '10'],
    ['Pulsa untuk keluarga', 'people', '10'],
  ],
  'Langganan': [
    ['Langganan aplikasi', 'app'],
    ['Langganan AI', 'robot'],
    ['Streaming film', 'stream'],
    ['Streaming musik', 'headphones'],
    ['Penyimpanan cloud', 'cloud'],
    ['Langganan berita', 'newspaper'],
    ['Langganan belajar', 'bookopen', '5'],
    ['Keanggotaan belanja', 'card', '5'],
    ['Langganan game', 'game', '8'],
    ['VPN & antivirus', 'shield', '8'],
    ['Dukung kreator', 'heart', '9'],
    ['Langganan desain & foto', 'palette', '9'],
  ],
  'Tagihan': [
    ['PDAM', 'water'],
    ['BPJS', 'shield'],
    ['Iuran RT', 'people'],
    ['Iuran sampah & keamanan', 'broom'],
    ['BPJS Ketenagakerjaan', 'brief', '5'],
    ['IPL & apartemen', 'building', '5'],
    ['Gas pipa PGN', 'fire', '5'],
    ['TV kabel & parabola', 'tv', '5'],
    ['Telepon rumah', 'phone', '8'],
    ['Air tangki & jeriken', 'truck', '9'],
    ['Iuran PKK & dasawisma', 'people', '10'],
    ['Iuran kampung & karang taruna', 'people', '10'],
  ],
  'Listrik': [
    ['Token listrik', 'token'],
    ['Listrik pascabayar', 'receipt'],
    ['Tambah daya & instalasi', 'plug', '5'],
    ['Genset & aki cadangan', 'battery', '9'],
    ['Panel surya', 'sun', '9'],
  ],
  'Rumah': [
    ['Sewa kos/kontrakan', 'home'],
    ['Gas LPG', 'gas'],
    ['Perabot', 'sofa'],
    ['Perbaikan rumah', 'hammer'],
    ['Lampu & listrik', 'lamp'],
    ['Gaji ART & sopir', 'broom', '5'],
    ['Renovasi', 'paint', '5'],
    ['Elektronik rumah', 'tv', '5'],
    ['Tanaman & kebun', 'plant', '5'],
    ['Pompa & air sumur', 'water', '5'],
    ['Pindahan', 'truck', '5'],
    ['Servis AC', 'tools', '8'],
    ['Tukang & kuli harian', 'hammer', '8'],
    ['Perlengkapan tidur', 'bed', '8'],
    ['Kunci & gembok', 'key', '8'],
    ['CCTV & keamanan rumah', 'camera2', '8'],
    ['Basmi rayap & hama', 'spray', '8'],
    ['Material bangunan', 'brick', '9'],
    ['Pintu & jendela', 'door', '9'],
    ['Gorden & karpet', 'window', '9'],
    ['Pajangan & lilin', 'candle', '9'],
  ],
  'Rokok': [
    ['Vape & liquid', 'cloud'],
    ['Korek', 'fire'],
  ],
  'Biaya bank & admin': [
    ['Biaya transfer', 'swap'],
    ['Biaya admin bulanan', 'bank'],
    ['Tarik tunai', 'withdraw'],
    ['Biaya top up', 'ewallet'],
    ['Bunga & denda', 'percent'],
    ['Meterai', 'stamp'],
    ['Biaya kartu kredit', 'credit', '5'],
    ['Biaya QRIS & layanan', 'scan', '5'],
    ['Selisih kurs', 'swap', '5'],
    ['Fee & potongan bank', 'bank', '8'],
    ['Transfer beda bank', 'swap', '8'],
    ['Transfer luar negeri', 'plane', '8'],
    ['Biaya kartu ATM', 'card', '8'],
    ['SMS & mobile banking', 'phone', '8'],
    ['Biaya VA & minimarket', 'store', '8'],
  ],
  'Kesehatan': [
    ['Obat', 'pill'],
    ['Dokter', 'doctor'],
    ['Vitamin', 'aid'],
    ['Rumah sakit', 'hospital'],
    ['Dokter gigi', 'tooth'],
    ['Kacamata', 'glasses'],
    ['Cek lab & medical check-up', 'syringe', '5'],
    ['Vaksin', 'syringe', '5'],
    ['Jamu & herbal', 'leaf', '5'],
    ['Alat kesehatan', 'mask', '5'],
    ['Terapi & fisioterapi', 'heart', '5'],
    ['Psikolog & konseling', 'brain', '5'],
    ['KB & kontrasepsi', 'heart', '8'],
    ['Operasi', 'hospital', '8'],
    ['Ambulans', 'ambulance', '8'],
    ['Cek gula & kolesterol', 'blood', '9'],
    ['Lensa kontak', 'eye', '9'],
    ['Masker & hand sanitizer', 'mask', '9'],
    ['Alat bantu jalan', 'wheelchair', '9'],
    ['Diet & gizi', 'salad', '9'],
    ['Klinik & puskesmas', 'hospital', '10'],
    ['Bidan & posyandu', 'baby', '10'],
    ['Obat warung & minyak angin', 'pill', '10'],
  ],
  'Hiburan': [
    ['Tiket masuk & wisata', 'ticket'],
    ['Bioskop', 'film'],
    ['Konser & acara', 'mic'],
    ['Hobi', 'palette'],
    ['Karaoke', 'mic'],
    ['Nongkrong', 'people', '5'],
    ['Buku & komik', 'bookopen', '5'],
    ['Memancing', 'fish', '5'],
    ['Tiket pertandingan', 'soccer', '5'],
    ['Biliar & bowling', 'target', '8'],
    ['Alat musik', 'guitar', '8'],
    ['Fotografi', 'camera2', '8'],
    ['Koleksi', 'toy', '8'],
    ['Taman bermain', 'ferris', '9'],
    ['Pantai & kolam renang', 'beach', '9'],
    ['Museum & pameran', 'museum', '9'],
    ['Teater & stand-up', 'theater', '9'],
  ],
  'Pakaian': [
    ['Baju & celana', 'shirt'],
    ['Sepatu & sandal', 'sneaker'],
    ['Tas & aksesoris', 'handbag'],
    ['Jahit & permak', 'hanger'],
    ['Hijab & busana muslim', 'dress', '5'],
    ['Batik & kebaya', 'hanger', '5'],
    ['Pakaian dalam', 'shirt', '5'],
    ['Perhiasan', 'ring', '5'],
    ['Jam tangan', 'watch', '8'],
    ['Topi & ikat pinggang', 'cap', '8'],
    ['Jaket & sweter', 'jacket', '9'],
    ['Kaus kaki & stoking', 'socks', '9'],
    ['Kemeja & baju kerja', 'tie', '9'],
    ['Sepatu formal & hak', 'heels', '9'],
  ],
  'Kendaraan': [
    ['Servis', 'toolbox'],
    ['Ganti part', 'tire'],
    ['Ganti oli', 'oil'],
    ['Pajak kendaraan', 'scales'],
    ['Cuci', 'water'],
    ['Tambal ban', 'tire', '5'],
    ['Aksesoris & modifikasi', 'engine', '5'],
    ['Tilang', 'scales', '5'],
    ['Derek & darurat', 'truck', '5'],
    ['Beli kendaraan', 'car', '8'],
    ['Helm & jas hujan', 'cap', '8'],
    ['Sewa garasi & penitipan', 'parking', '8'],
    ['Aki kendaraan', 'battery', '9'],
    ['Uji KIR & emisi', 'gauge', '9'],
    ['Cat & ketok magic', 'paint', '9'],
    ['Perpanjang STNK & ganti plat', 'idcard', '10'],
  ],
  'Sepeda': [
    ['Beli sepeda', 'bicycle'],
    ['Servis sepeda', 'tools'],
    ['Part & aksesoris sepeda', 'tire'],
    ['Sepeda listrik', 'kickscooter', '9'],
  ],
  'Olahraga': [
    ['Langganan gym', 'gym'],
    ['Sewa lapangan', 'soccer'],
    ['Perlengkapan olahraga', 'sneaker'],
    ['Renang', 'swim'],
    ['Lari & event', 'run', '5'],
    ['Yoga & pilates', 'lotus', '5'],
    ['Bela diri', 'martial', '8'],
    ['Suplemen olahraga', 'pill', '8'],
    ['Iuran klub olahraga', 'people', '8'],
    ['Badminton', 'badminton', '9'],
    ['Tenis & padel', 'tennis', '9'],
    ['Basket & voli', 'basketball', '9'],
    ['Golf', 'golf', '9'],
    ['Selam & selancar', 'diving', '9'],
    ['Berkuda', 'horse', '9'],
  ],
  'Pendidikan': [
    ['SPP/UKT', 'student'],
    ['Uang semester', 'edu'],
    ['Buku & ATK', 'bookopen'],
    ['Kursus', 'teach'],
    ['Fotokopi & print', 'print'],
    ['Uang pangkal', 'building', '5'],
    ['Seragam sekolah', 'shirt', '5'],
    ['Study tour & kegiatan', 'bus', '5'],
    ['Ujian & sertifikasi', 'pencil', '5'],
    ['Pesantren & TPA', 'mosque', '5'],
    ['Wisuda', 'edu', '5'],
    ['Antar jemput sekolah', 'bus', '8'],
    ['Laptop & alat belajar', 'laptop', '8'],
    ['Ekstrakurikuler', 'soccer', '8'],
    ['Skripsi & penelitian', 'bookopen', '8'],
    ['Bimbel & try out', 'teach', '9'],
    ['Praktikum & lab', 'microscope', '9'],
    ['Les musik & seni', 'piano', '9'],
    ['Iuran komite sekolah', 'people', '9'],
    ['LKS & buku paket', 'bookopen', '10'],
    ['Kas kelas & infak sekolah', 'coins', '10'],
  ],
  'Anak': [
    ['Popok', 'baby'],
    ['Susu anak', 'drink'],
    ['Mainan', 'toy'],
    ['Uang jajan anak', 'coins'],
    ['MPASI & makan anak', 'bowl', '5'],
    ['Baju anak', 'shirt', '5'],
    ['Imunisasi', 'syringe', '5'],
    ['Pengasuh & daycare', 'stroller', '5'],
    ['Kehamilan & persalinan', 'hospital', '5'],
    ['Perlengkapan bayi', 'stroller', '8'],
    ['Obat & vitamin anak', 'pill', '8'],
    ['Les anak', 'teach', '8'],
    ['Ulang tahun anak', 'balloon', '9'],
    ['Playground', 'ferris', '9'],
    ['Tabungan anak', 'piggy', '9'],
  ],
  'Hewan': [
    ['Makanan hewan', 'bone'],
    ['Dokter hewan', 'doctor'],
    ['Pasir & perlengkapan', 'cat'],
    ['Grooming', 'cut', '5'],
    ['Ikan & akuarium', 'fish', '5'],
    ['Penitipan hewan', 'dog', '8'],
    ['Vaksin & steril hewan', 'syringe', '8'],
    ['Burung & unggas hias', 'bird', '8'],
    ['Kelinci & hamster', 'rabbit', '9'],
    ['Reptil & kura-kura', 'turtle', '9'],
    ['Kandang & mainan hewan', 'bone', '9'],
  ],
  'Liburan': [
    ['Hotel & penginapan', 'bed'],
    ['Tiket perjalanan', 'plane'],
    ['Oleh-oleh', 'gift'],
    ['Tur & sewa mobil', 'suitcase', '5'],
    ['Kemping & naik gunung', 'tent', '5'],
    ['Makan saat liburan', 'bowl', '8'],
    ['Bagasi & biaya bandara', 'suitcase', '8'],
    ['Wisata pantai & snorkeling', 'beach', '9'],
    ['Tukar uang asing', 'fx', '9'],
    ['Internet luar negeri', 'globe', '9'],
    ['Foto liburan', 'camera2', '9'],
  ],
  'Game': [
    ['Top up game', 'coins'],
    ['Beli game', 'game'],
    ['Skin & battle pass', 'diamond', '5'],
    ['Warnet & rental PS', 'game', '5'],
    ['Konsol & aksesoris game', 'game', '8'],
  ],
  'Hadiah': [
    ['Kado', 'gift'],
    ['Traktir', 'food'],
    ['Bunga & karangan bunga', 'bouquet', '5'],
    ['Kado pernikahan', 'ring', '9'],
    ['Kado bayi', 'balloon', '9'],
    ['Kado guru & rekan', 'gift', '9'],
  ],
  'Sosial': [
    ['Kondangan', 'amplop'],
    ['Arisan', 'arisan'],
    ['Sumbangan', 'charity'],
    ['Takziah & layat', 'pray', '5'],
    ['Jenguk orang sakit', 'hospital', '5'],
    ['Kas RT & komunitas', 'coins', '5'],
    ['Patungan acara', 'party', '5'],
    ['Tip & uang rokok', 'handcoins', '5'],
    ['Kasih teman', 'handshake', '7'],
    ['Iuran organisasi', 'people', '8'],
    ['Reuni & kumpul keluarga', 'party', '8'],
    ['Kegiatan 17 Agustus', 'flag', '8'],
    ['Gotong royong & ronda', 'broom', '9'],
    ['Donasi bencana', 'dove', '9'],
    ['Uang duka', 'amplop', '10'],
  ],
  'Zakat & sedekah': [
    ['Zakat', 'mosque'],
    ['Infak & sedekah', 'charity'],
    ['Kurban', 'cow'],
    ['Zakat fitrah', 'rice', '5'],
    ['Fidyah', 'bowl', '5'],
    ['Wakaf', 'mosque', '5'],
    ['Zakat penghasilan', 'mosque', '8'],
    ['Santunan yatim & dhuafa', 'charity', '8'],
    ['Zakat emas & tabungan', 'coin', '9'],
    ['Zakat pertanian', 'wheat', '9'],
    ['Donasi kemanusiaan', 'dove', '9'],
    ['Sedekah Jumat', 'charity', '10'],
    ['Kotak amal masjid', 'mosque', '10'],
    ['Infak pembangunan masjid', 'brick', '10'],
    ['Sedekah di jalan', 'handcoins', '10'],
  ],
  'Cicilan': [
    ['Paylater', 'paylater'],
    ['Cicilan HP & elektronik', 'phone'],
    ['Cicilan kendaraan', 'motor'],
    ['KPR', 'home'],
    ['Pinjaman online', 'phone', '5'],
    ['Pinjaman bank & KUR', 'bank', '5'],
    ['Pinjaman koperasi', 'handshake', '5'],
    ['Tagihan kartu kredit', 'credit', '5'],
    ['Gadai', 'diamond', '5'],
    ['Cicilan emas', 'coin', '8'],
    ['Cicilan perabot', 'sofa', '8'],
    ['Cicilan pendidikan', 'edu', '8'],
    ['Cicilan renovasi', 'brick', '9'],
    ['Cicilan umrah & haji', 'mosque', '9'],
  ],
  'Asuransi': [
    ['Asuransi kesehatan', 'health'],
    ['Asuransi jiwa', 'heart'],
    ['Asuransi kendaraan', 'car'],
    ['Asuransi pendidikan', 'edu', '5'],
    ['Asuransi rumah', 'home', '5'],
    ['Asuransi perjalanan', 'plane', '5'],
    ['Asuransi gadget', 'phone', '8'],
    ['Asuransi hewan', 'paw', '9'],
  ],
  'Pajak': [
    ['PBB', 'home'],
    ['Pajak penghasilan', 'invoice'],
    ['BPHTB & balik nama', 'home', '5'],
    ['Retribusi', 'receipt', '5'],
    ['Denda pajak', 'percent', '5'],
    ['Pajak usaha', 'store', '8'],
    ['Bea masuk', 'package', '8'],
    ['Konsultan & lapor pajak', 'pencil', '9'],
  ],
  'Orang tua & keluarga': [
    ['Kirim orang tua', 'handcoins', '5'],
    ['Nafkah & uang belanja', 'wallet', '5'],
    ['Bantu saudara', 'handshake', '5'],
    ['Perawatan lansia', 'doctor', '5'],
    ['Obat orang tua', 'pill', '8'],
    ['Biaya sekolah adik & keponakan', 'student', '8'],
    ['Hadiah orang tua', 'gift', '9'],
    ['Kebutuhan kakek & nenek', 'wheelchair', '9'],
    ['Kirim mertua', 'handcoins', '10'],
    ['Uang jajan pasangan', 'wallet', '10'],
    ['Belanja untuk orang tua', 'cart', '10'],
  ],
  'Hari raya': [
    ['Mudik', 'bus', '5'],
    ['THR & angpao', 'amplop', '5'],
    ['Kue & hidangan hari raya', 'cake', '5'],
    ['Baju hari raya', 'shirt', '5'],
    ['Hampers & parsel', 'gift', '5'],
    ['Dekorasi hari raya', 'lantern', '5'],
    ['Ziarah & nyekar', 'pray', '8'],
    ['Tahun baru', 'fireworks', '8'],
    ['Galungan & Nyepi', 'lotus', '8'],
    ['Natal', 'christmas', '9'],
    ['Imlek & Cap Go Meh', 'lantern', '9'],
    ['Kembang api', 'fireworks', '9'],
    ['Waisak', 'temple', '9'],
  ],
  'Hajatan': [
    ['Biaya pernikahan', 'ring', '5'],
    ['Lamaran & seserahan', 'gift', '5'],
    ['Syukuran & selamatan', 'rice', '5'],
    ['Aqiqah & khitanan', 'cow', '5'],
    ['Pesta ulang tahun', 'cake', '5'],
    ['Tahlilan & pemakaman', 'pray', '5'],
    ['Tenda & katering hajatan', 'tent', '8'],
    ['Foto & video acara', 'camera2', '8'],
    ['Undangan & suvenir', 'amplop', '8'],
    ['Tujuh bulanan', 'baby', '8'],
    ['Sewa gedung & dekorasi', 'balloon', '9'],
    ['Rias & busana pengantin', 'dress', '9'],
    ['Mas kawin', 'ring', '9'],
    ['Hiburan hajatan', 'mic', '9'],
  ],
  'Ibadah': [
    ['Haji & umrah', 'mosque', '5'],
    ['Persembahan & perpuluhan', 'church', '5'],
    ['Upakara & sesajen', 'temple', '5'],
    ['Perlengkapan ibadah', 'bookopen', '5'],
    ['Pengajian & kegiatan masjid', 'mosque', '8'],
    ['Gereja & kolekte', 'church', '9'],
    ['Pura & wihara', 'temple', '9'],
    ['Tasbih & kitab', 'beads', '9'],
    ['Dupa & lilin', 'candle', '9'],
  ],
  'Pekerjaan': [
    ['Perlengkapan kerja', 'laptop', '5'],
    ['Perjalanan dinas', 'suitcase', '5'],
    ['Coworking & rapat', 'building', '5'],
    ['Iuran profesi', 'people', '5'],
    ['Cari kerja', 'newspaper', '5'],
    ['Pelatihan & seminar', 'teach', '8'],
    ['Software kerja', 'app', '8'],
    ['Kulakan & stok jualan', 'package', '8'],
    ['Makan siang kantor', 'bento', '9'],
    ['Seragam & baju kerja', 'tie', '9'],
    ['Alat kerja lapangan', 'toolbox', '9'],
  ],
  'Iklan & promosi': [
    ['Facebook Ads', 'people', '6'],
    ['Instagram Ads', 'camera2', '6'],
    ['TikTok Ads', 'music', '6'],
    ['Google Ads', 'trend', '6'],
    ['YouTube Ads', 'stream', '6'],
    ['Shopee Ads', 'bag', '6'],
    ['Tokopedia Ads', 'store', '6'],
    ['Endorse & influencer', 'handshake', '6'],
    ['Spanduk & brosur', 'print', '6'],
    ['Iklan lainnya', 'megaphone', '6'],
    ['Lazada Ads', 'bag', '9'],
    ['WhatsApp & siaran pesan', 'phone', '9'],
    ['Jasa desain & konten', 'palette', '9'],
  ],
  'Dokumen & surat': [
    ['Bikin & perpanjang SIM', 'idcard', '5'],
    ['Paspor & visa', 'plane', '5'],
    ['KTP, KK & akta', 'idcard', '5'],
    ['SKCK & surat keterangan', 'stamp', '5'],
    ['Notaris & legalisir', 'scales', '5'],
    ['Sertifikat tanah', 'home', '8'],
    ['Surat nikah', 'heart', '8'],
    ['Terjemah tersumpah', 'globe', '9'],
    ['Merek & hak cipta', 'stamp', '9'],
  ],
  'Pertanian & ternak': [
    ['Pupuk & obat tanaman', 'wheat', '8'],
    ['Bibit & benih', 'plant', '8'],
    ['Pakan ternak', 'cow', '8'],
    ['Alat tani', 'tractor', '8'],
    ['Upah buruh tani', 'people', '8'],
    ['Sewa lahan', 'key', '8'],
    ['Ternak ayam', 'chicken', '9'],
    ['Kambing & domba', 'goat', '9'],
    ['Sewa traktor & panen', 'tractor', '9'],
    ['Kolam & tambak', 'fish', '9'],
    ['Biaya panen', 'wheat', '9'],
  ],
  'Tak terduga': [
    ['Uang hilang', 'wallet', '8'],
    ['Kena tipu', 'shield', '8'],
    ['Ganti rugi', 'handcoins', '8'],
    ['Darurat & bencana', 'aid', '8'],
    ['Barang rusak', 'tools', '9'],
    ['Kunci hilang', 'key', '9'],
  ],
  'Hobi & kerajinan': [
    ['Merajut & menjahit', 'yarn', '9'],
    ['Melukis & kerajinan', 'paint', '9'],
    ['Catur & board game', 'chess', '9'],
    ['Rakit model & diecast', 'toy', '9'],
    ['Drone & RC', 'plane', '9'],
    ['Bahan & alat hobi', 'toolbox', '9'],
  ],
  'Pasangan & kencan': [
    ['Makan berdua', 'food', '9'],
    ['Kado pasangan', 'loveletter', '9'],
    ['Bunga untuk pasangan', 'bouquet', '9'],
    ['Jalan berdua', 'ticket', '9'],
    ['Hari jadi', 'ring', '9'],
  ],
};

/// Subkategori pendapatan bawaan.
const incomeSubcategories = <String, List<List<String>>>{
  'Gaji': [
    ['Gaji pokok', 'brief', '5'],
    ['Tunjangan', 'coins', '5'],
    ['Uang makan & transport', 'food', '5'],
    ['Gaji ke-13', 'cal', '5'],
    ['Honor', 'pencil', '5'],
    ['Pensiun', 'umbrella', '5'],
    ['Gaji harian & mingguan', 'cal', '8'],
    ['Uang piket & sif', 'clock', '8'],
    ['Rapel gaji', 'coins', '8'],
    ['Pesangon', 'brief', '8'],
    ['Uang cuti', 'beach', '9'],
    ['Uang perjalanan dinas', 'suitcase', '9'],
    ['Tunjangan keluarga', 'people', '10'],
  ],
  'Bonus': [
    ['Bonus tahunan', 'trophy', '5'],
    ['Insentif', 'rocket', '5'],
    ['Bonus target', 'rocket', '8'],
    ['Bonus kehadiran', 'calcheck', '9'],
  ],
  'Penjualan': [
    ['Jualan online', 'bag', '5'],
    ['Jual barang bekas', 'package', '5'],
    ['Hasil warung & toko', 'store', '5'],
    ['Hasil panen & ternak', 'wheat', '5'],
    ['Jual makanan & katering', 'food', '8'],
    ['Reseller & dropship', 'package', '8'],
    ['Jual pulsa & PPOB', 'phone', '8'],
    ['Jual kendaraan', 'car', '8'],
    ['Jual kerajinan', 'yarn', '9'],
    ['Jual sayur & buah', 'watermelon', '9'],
    ['Jual hewan & telur', 'chicken', '9'],
    ['Jual produk digital', 'laptop', '10'],
    ['Jual gorengan & jajanan', 'snack', '10'],
  ],
  'Investasi': [
    ['Dividen', 'trend', '5'],
    ['Kupon SBN & obligasi', 'bank', '5'],
    ['Bunga deposito', 'percent', '5'],
    ['Untung jual aset', 'coins', '5'],
    ['Untung kripto', 'coin', '8'],
    ['Untung emas', 'coin', '9'],
    ['Bagi hasil usaha', 'handshake', '9'],
    ['Untung reksa dana', 'trend', '10'],
  ],
  'Sampingan': [
    ['Freelance', 'laptop', '5'],
    ['Ojol & kurir', 'ojek', '5'],
    ['Konten & afiliasi', 'camera2', '5'],
    ['Mengajar & les', 'teach', '5'],
    ['Jasa & servis', 'tools', '5'],
    ['Jasa titip', 'bag', '8'],
    ['Kerja harian lepas', 'hammer', '8'],
    ['Foto & desain', 'camera2', '8'],
    ['MC & ceramah', 'mic', '8'],
    ['Jahit & laundry', 'hanger', '9'],
    ['Jasa rias & kecantikan', 'cosmetic', '9'],
    ['Mengasuh & bersih-bersih', 'broom', '9'],
    ['Main musik & tampil', 'piano', '9'],
    ['Ngajar ngaji & TPA', 'mosque', '10'],
    ['Jasa ketik & admin', 'laptop', '10'],
    ['Antar jemput & sopir', 'car', '10'],
  ],
  'Hadiah': [
    ['Terima angpao & amplop', 'amplop', '5'],
    ['Undian & kuis', 'gift', '5'],
    ['Hadiah lomba', 'trophy', '8'],
    ['Warisan & hibah', 'home', '8'],
    ['Uang ulang tahun', 'cake', '9'],
    ['Giveaway & kuis medsos', 'gift', '10'],
  ],
  'Kiriman/uang saku': [
    ['Dari orang tua', 'handcoins', '5'],
    ['Dari pasangan', 'heart', '5'],
    ['Dari anak', 'people', '5'],
    ['Dari saudara', 'people', '8'],
    ['Dari teman', 'handshake', '8'],
    ['Dari mertua', 'heart', '10'],
  ],
  'Bunga & cashback': [
    ['Bunga tabungan', 'percent', '5'],
    ['Cashback & poin', 'coins', '5'],
    ['Bonus aplikasi & referral', 'app', '8'],
    ['Bagi hasil bank syariah', 'mosque', '9'],
  ],
  'Sewa & kos': [
    ['Sewa rumah & kamar', 'home', '5'],
    ['Sewa barang & kendaraan', 'car', '5'],
    ['Sewa tanah & sawah', 'plant', '8'],
    ['Sewa tempat usaha', 'store', '8'],
  ],
  'Bantuan & subsidi': [
    ['Bansos & BLT', 'handcoins', '5'],
    ['Subsidi upah', 'brief', '5'],
    ['Bantuan sekolah (PIP)', 'student', '8'],
    ['Kartu Prakerja', 'teach', '8'],
    ['Bantuan pangan & PKH', 'rice', '10'],
  ],
  'Klaim & pengembalian': [
    ['Klaim asuransi', 'umbrella', '5'],
    ['Pencairan JHT', 'brief', '5'],
    ['Refund belanja', 'package', '5'],
    ['Restitusi pajak', 'scales', '5'],
    ['Uang jaminan kembali', 'key', '8'],
    ['Tunjangan kehilangan kerja', 'umbrella', '8'],
    ['Refund tiket & pembatalan', 'ticket', '10'],
  ],
  'Beasiswa': [
    ['KIP Kuliah', 'student', '8'],
    ['Uang saku beasiswa', 'coins', '8'],
    ['Beasiswa prestasi', 'trophy', '10'],
  ],
  'Royalti & lisensi': [
    ['Royalti buku & tulisan', 'bookopen', '9'],
    ['Royalti musik & video', 'music', '9'],
    ['Lisensi & waralaba', 'stamp', '9'],
  ],
};

const _income = [
  ['Gaji', 'brief'],
  ['Bonus', 'coins'],
  ['Bonus penjualan', 'shop'],
  ['Komisi', 'percent'],
  ['THR', 'ketupat'],
  ['Lembur', 'clock'],
  ['Penjualan', 'store'],
  ['Investasi', 'trend'],
  ['Sewa & kos', 'key', '5'],
  ['Sampingan', 'wallet'],
  ['Royalti & lisensi', 'bookopen', '9'],
  ['Hadiah', 'gift'],
  ['Dapat arisan', 'arisan', '5'],
  ['Reimburse', 'receipt'],
  ['Klaim & pengembalian', 'shield', '5'],
  ['Kiriman/uang saku', 'handcoins'],
  ['Beasiswa', 'edu'],
  ['Bantuan & subsidi', 'charity', '5'],
  ['Bunga & cashback', 'percent'],
  ['Lainnya', 'dots'],
];

/// Subkategori lama yang kini punya ikon lebih pas: nama → (ikon lama, baru).
const _iconUpgrades = <String, (String, String)>{
  'Bela diri': ('gym', 'martial'),
  'Alat cukur': ('cut', 'razor'),
  'Ambulans': ('truck', 'ambulance'),
  'Burung & unggas hias': ('paw', 'bird'),
  'Bunga & karangan bunga': ('lotus', 'bouquet'),
  'Pembalut': ('heart', 'blood'),
  'Teh & susu': ('drink', 'tea'),
  'Perhiasan': ('diamond', 'ring'),
  'Biaya pernikahan': ('diamond', 'ring'),
  'Upakara & sesajen': ('lotus', 'temple'),
  'Persembahan & perpuluhan': ('charity', 'church'),
  'Pupuk & obat tanaman': ('leaf', 'wheat'),
  'Alat tani': ('tools', 'tractor'),
  'Hasil panen & ternak': ('plant', 'wheat'),
  'Kegiatan 17 Agustus': ('party', 'flag'),
  'Tahun baru': ('party', 'fireworks'),
  'Biliar & bowling': ('game', 'target'),
  'Alat kesehatan': ('bandaid', 'mask'),
  'Katering & bekal': ('bowl', 'bento'),
  'Dekorasi hari raya': ('sparkle', 'lantern'),
  'Servis': ('tools', 'toolbox'),
};

/// Mengganti ikon bawaan yang lama dengan yang lebih pas. Kategori yang nama
/// atau ikonnya sudah diubah pengguna tidak disentuh. Waktu ubahnya sengaja
/// tidak digeser, supaya suntingan dari perangkat lain tetap menang.
Future<void> upgradeIcons(Repository repo) => repo.upsertAll([
  for (final c in repo.categories)
    if (c.parentId != null && _iconUpgrades[c.name]?.$1 == c.icon)
      c..icon = _iconUpgrades[c.name]!.$2,
], touch: false);

/// Menambahkan kategori & subkategori bawaan yang baru bagi pengguna lama, tanpa duplikat.
/// Nama yang sudah dipakai di tempat lain (mis. pengguna sudah membuat "Rokok"
/// sebagai subkategori) tidak dibuat lagi, dan kategori yang dihapus tidak dihidupkan.
/// [since] = versi daftar kategori yang sudah pernah dipasang: hanya kategori
/// yang lebih baru yang ditambahkan, jadi kategori lama yang diganti namanya
/// oleh pengguna tidak muncul lagi.
Future<void> migrateCategories(Repository repo, {int since = 0}) async {
  bool isNew(List<String> c) =>
      since == 0 || (c.length > 2 && int.parse(c[2]) > since);
  final all = repo.allCategories;
  String norm(String s) =>
      s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  String key(TxKind k, String? parent, String name) =>
      '${k.name}:${parent ?? ''}:${norm(name)}';
  final have = <String, Category>{
    for (final c in all) key(c.kind, c.parentId, c.name): c,
  };
  // Semua nama per jenis -> kategorinya (untuk mencegah nama kembar di induk lain).
  final names = <String, List<Category>>{};
  for (final c in all) {
    names.putIfAbsent('${c.kind.name}:${norm(c.name)}', () => []).add(c);
  }
  final add = <Category>[];
  var i = all.fold<int>(0, (m, c) => c.sort >= m ? c.sort + 1 : m);
  Category? ensure(TxKind kind, List<String> c, {Category? parent}) {
    final k = key(kind, parent?.id, c[0]);
    final found = have[k];
    if (found != null) return found;
    if (!isNew(c)) return null;
    final same = names['${kind.name}:${norm(c[0])}'] ?? const <Category>[];
    if (same.any((x) => x.id != parent?.id)) return null;
    final cat = Category(
      id: newId(),
      name: c[0],
      icon: c[1],
      color: parent?.color ?? colorFor(c[0], i),
      kind: kind,
      sort: i++,
    )..parentId = parent?.id;
    have[k] = cat;
    names.putIfAbsent('${kind.name}:${norm(c[0])}', () => []).add(cat);
    add.add(cat);
    return cat;
  }

  for (final (list, kind) in [
    (_expense, TxKind.expense),
    (_income, TxKind.income),
  ]) {
    for (final c in list) {
      final root = ensure(kind, c);
      if (root == null || root.deleted) continue;
      for (final sub in _subsOf(kind, c[0])) {
        ensure(kind, sub, parent: root);
      }
    }
  }
  // "Lainnya" tetap di ujung daftar setelah kategori utama bertambah.
  final moved = <Category>[];
  for (final kind in [TxKind.expense, TxKind.income]) {
    if (!add.any((c) => c.kind == kind && c.parentId == null)) continue;
    final last = repo.rootsOf(kind).lastOrNull;
    if (last != null && norm(last.name) == 'lainnya') {
      moved.add(last..sort = i++);
    }
  }
  if (add.isNotEmpty) await repo.upsertAll([...add, ...moved]);
}

List<List<String>> _subsOf(TxKind kind, String root) =>
    (kind == TxKind.income ? incomeSubcategories : subcategories)[root] ??
    const [];

/// Isi data bawaan untuk pengguna baru. [withSamples] menambahkan catatan contoh yang bisa dihapus.
Future<void> seedDefaults(Repository repo, {bool withSamples = false}) async {
  final list = <Entity>[];
  final personal = Book(
    id: newId(),
    name: 'Pribadi',
    icon: 'book',
    color: palette[0],
  );
  list.add(personal);
  var i = 0;
  final cats = <String, Category>{};
  for (final c in _expense) {
    final cat = Category(
      id: newId(),
      name: c[0],
      icon: c[1],
      color: colorFor(c[0], i),
      kind: TxKind.expense,
      sort: i,
    );
    cats['e:${c[0]}'] = cat;
    list.add(cat);
    i++;
    for (final sub in subcategories[c[0]] ?? const <List<String>>[]) {
      final sc = Category(
        id: newId(),
        name: sub[0],
        icon: sub[1],
        color: cat.color,
        kind: TxKind.expense,
        sort: i++,
      )..parentId = cat.id;
      cats['e:${c[0]}/${sub[0]}'] = sc;
      list.add(sc);
    }
  }
  for (final c in _income) {
    final cat = Category(
      id: newId(),
      name: c[0],
      icon: c[1],
      color: colorFor(c[0], i),
      kind: TxKind.income,
      sort: i,
    );
    cats['i:${c[0]}'] = cat;
    list.add(cat);
    i++;
    for (final sub in _subsOf(TxKind.income, c[0])) {
      list.add(
        Category(
          id: newId(),
          name: sub[0],
          icon: sub[1],
          color: cat.color,
          kind: TxKind.income,
          sort: i++,
        )..parentId = cat.id,
      );
    }
  }
  final cash = Account(
    id: newId(),
    name: 'Uang tunai',
    icon: 'cash',
    color: palette[0],
    sort: 0,
  )..kind = 'cash';
  final bank = Account(
    id: newId(),
    name: 'Rekening bank',
    icon: 'bank',
    color: 0xFF0060AF,
    sort: 1,
  )..kind = 'bank';
  final save = Account(
    id: newId(),
    name: 'E-wallet',
    icon: 'ewallet',
    color: 0xFF00AED6,
    sort: 2,
  )..kind = 'ewallet';
  list.addAll([cash, bank, save]);

  if (withSamples) {
    final s = {'sample': true};
    final trip = Book(
      id: newId(),
      name: 'Liburan',
      icon: 'plane',
      color: palette[3],
      sort: 1,
    );
    final credit =
        Account(
            id: newId(),
            name: 'Kartu kredit',
            icon: 'credit',
            color: 0xFF343A40,
            type: AccountType.liability,
            initialBalance: -850000,
            sort: 3,
          )
          ..kind = 'credit'
          ..creditLimit = 10000000
          ..statementDay = 20
          ..dueDay = 5;
    cash.initialBalance = 3500000;
    bank.initialBalance = 4200000;
    save.initialBalance = 850000;
    for (final a in [cash, bank, save, credit]) {
      a.extra['sample_balance'] = true;
    }
    list.addAll([trip, credit]);
    final now = DateTime.now();
    DateTime at(int daysAgo, int h, int m) =>
        DateTime(now.year, now.month, now.day - daysAgo, h, m);
    const picks = [
      ['Makanan/Nasi & lauk', 25000, 'Nasi padang'],
      ['Kopi', 22000, 'Es kopi susu'],
      ['Transportasi/Ojek online', 15000, 'Ojek ke kantor'],
      ['Makanan', 38000, 'Makan malam'],
      ['Belanja/Kebutuhan harian', 87000, 'Belanja mingguan'],
      ['Internet & Pulsa/Paket data', 55000, 'Paket data'],
      ['Hiburan', 50000, 'Nonton'],
      ['Kesehatan/Vitamin', 42000, 'Vitamin'],
    ];
    for (var d = 0; d < 40; d++) {
      final n = 1 + (d * 7 % 3);
      for (var k = 0; k < n; k++) {
        final p = picks[(d * 3 + k) % picks.length];
        list.add(
          Txn(
            id: newId(),
            bookId: personal.id,
            kind: TxKind.expense,
            amount: (p[1] as int) + ((d + k) % 4) * 3000,
            categoryId: cats['e:${p[0]}']!.id,
            accountId: k.isOdd ? bank.id : cash.id,
            occurredAt: at(d, 8 + k * 5, (d * 13) % 60),
            memo: p[2] as String,
            extra: {...s},
          ),
        );
      }
    }
    list.addAll([
      Txn(
        id: newId(),
        bookId: personal.id,
        kind: TxKind.income,
        amount: 8500000,
        categoryId: cats['i:Gaji']!.id,
        accountId: bank.id,
        occurredAt: DateTime(now.year, now.month, 1, 9),
        memo: 'Gaji bulanan',
        extra: {...s},
      ),
      Txn(
        id: newId(),
        bookId: personal.id,
        kind: TxKind.income,
        amount: 8500000,
        categoryId: cats['i:Gaji']!.id,
        accountId: bank.id,
        occurredAt: DateTime(now.year, now.month - 1, 1, 9),
        memo: 'Gaji bulanan',
        extra: {...s},
      ),
      Txn(
        id: newId(),
        bookId: personal.id,
        kind: TxKind.income,
        amount: 750000,
        categoryId: cats['i:Sampingan']!.id,
        accountId: bank.id,
        occurredAt: at(3, 15, 0),
        memo: 'Proyek desain',
        bookmarked: true,
        extra: {...s},
      ),
      Txn(
        id: newId(),
        bookId: personal.id,
        kind: TxKind.expense,
        amount: 320000,
        categoryId: cats['e:Transportasi']!.id,
        accountId: credit.id,
        occurredAt: at(2, 7, 30),
        memo: 'Tiket kereta dinas',
        reimburse: 1,
        extra: {...s},
      )..reimburseFrom = 'Kantor',
      Txn(
        id: newId(),
        bookId: personal.id,
        kind: TxKind.transfer,
        amount: 1000000,
        accountId: bank.id,
        toAccountId: save.id,
        occurredAt: at(1, 20, 0),
        memo: 'Isi tabungan',
        extra: {...s},
      ),
      for (final (days, path, amt, memo, km) in [
        (2, 'Transportasi/Bensin', 30000, 'Isi pertalite', 18420),
        (9, 'Transportasi/Bensin', 28000, 'Isi pertalite', 18210),
        (16, 'Transportasi/Bensin', 30000, 'Isi pertalite', 17990),
        (50, 'Kendaraan/Servis', 185000, 'Servis rutin + ganti oli', 16600),
        (50, 'Kendaraan/Ganti part', 95000, 'Kampas rem depan', 16600),
      ])
        Txn(
            id: newId(),
            bookId: personal.id,
            kind: TxKind.expense,
            amount: amt,
            categoryId: cats['e:$path']!.id,
            accountId: cash.id,
            occurredAt: at(days, 17, 10),
            memo: memo,
            extra: {...s},
          )
          ..vehicleId = 'sample-vario'
          ..km = km,
      Txn(
        id: newId(),
        bookId: trip.id,
        kind: TxKind.expense,
        amount: 450000,
        categoryId: cats['e:Liburan']!.id,
        accountId: cash.id,
        occurredAt: at(4, 14, 0),
        memo: 'Penginapan',
        extra: {...s},
      ),
    ]);
    list.addAll([
      Budget(
        id: newId(),
        name: 'Makan & minum',
        cycle: Cycle.month,
        limit: 1500000,
        items: [
          BudgetItem(cats['e:Makanan']!.id, 1000000),
          BudgetItem(cats['e:Kopi']!.id, 300000),
        ],
        extra: {...s},
      ),
      Budget(
        id: newId(),
        name: 'Uang saku harian',
        cycle: Cycle.day,
        limit: 100000,
        extra: {...s},
      ),
      Budget(
        id: newId(),
        name: 'Hiburan & belanja',
        cycle: Cycle.week,
        limit: 400000,
        items: [
          BudgetItem(cats['e:Hiburan']!.id, 150000),
          BudgetItem(cats['e:Belanja']!.id, 250000),
        ],
        extra: {...s},
      ),
      RecurringRule(
        id: newId(),
        bookId: personal.id,
        amount: 1250000,
        categoryId: cats['e:Rumah/Sewa kos/kontrakan']!.id,
        accountId: bank.id,
        nextDate: DateTime(now.year, now.month + 1, 5),
        memo: 'Sewa kos',
        extra: {...s},
      ),
      RecurringRule(
        id: newId(),
        bookId: personal.id,
        amount: 330000,
        categoryId: cats['e:Internet & Pulsa']!.id,
        accountId: bank.id,
        nextDate: DateTime(now.year, now.month, now.day + 3),
        memo: 'Internet rumah',
        extra: {...s},
      ),
      RecurringRule(
        id: newId(),
        bookId: personal.id,
        amount: 65000,
        categoryId: cats['e:Hiburan']!.id,
        accountId: credit.id,
        nextDate: DateTime(now.year, now.month, now.day + 8),
        memo: 'Langganan streaming',
        extra: {...s},
      ),
      RecurringRule(
        id: newId(),
        bookId: personal.id,
        amount: 450000,
        categoryId: cats['e:Listrik']!.id,
        accountId: bank.id,
        nextDate: DateTime(now.year, now.month, now.day + 12),
        memo: 'Token listrik',
        extra: {...s},
      ),
      Goal(
        id: newId(),
        name: 'Dana darurat',
        icon: 'shield',
        color: palette[2],
        target: 25000000,
        saved: 9500000,
        deadline: DateTime(now.year + 1, 6, 30),
        deposits: [
          GoalDeposit(now.subtract(const Duration(days: 20)), 9500000),
        ],
        sort: 0,
        extra: {...s},
      ),
      Goal(
        id: newId(),
        name: 'Liburan ke Bali',
        icon: 'plane',
        color: palette[3],
        target: 8000000,
        saved: 3200000,
        deadline: DateTime(now.year + 1, 3, 1),
        deposits: [
          GoalDeposit(now.subtract(const Duration(days: 10)), 3200000),
        ],
        sort: 1,
        extra: {...s},
      ),
      Goal(
        id: newId(),
        name: 'Laptop baru',
        icon: 'phone',
        color: palette[4],
        target: 15000000,
        saved: 15000000,
        sort: 2,
        extra: {...s},
      ),
      Vehicle(
        id: 'sample-vario',
        name: 'Vario 125',
        plate: 'DD 4821 KQ',
        color: 0xFF1C7ED6,
        odometer: 18450,
        taxDue: DateTime(now.year, now.month, now.day + 19),
        plateDue: DateTime(now.year + 3, 4, 12),
        lastServiceAt: DateTime(now.year, now.month - 1, now.day - 20),
        lastServiceKm: 16600,
        debtId: 'sample-kredit',
        extra: {...s},
      ),
      Debt(
          id: 'sample-kredit',
          person: 'Leasing motor',
          amount: 36 * 980000,
          paid: 12 * 980000,
          startDate: DateTime(now.year - 1, now.month - 1, 5),
          memo: 'Vario 125',
          extra: {...s},
        )
        ..tenor = 36
        ..installment = 980000
        ..payDay = 5,
      Debt(
        id: newId(),
        person: 'Raka',
        kind: DebtKind.lend,
        amount: 500000,
        paid: 200000,
        due: DateTime(now.year, now.month, now.day + 9),
        memo: 'Patungan konser',
        extra: {...s},
      ),
    ]);
  }
  await repo.upsertAll(list);
}

/// Menggabungkan kategori kembar (jenis, induk, dan nama sama), mis. "Sosial"
/// yang muncul dua kali setelah migrasi atau sinkronisasi dari perangkat lain.
/// Catatan (termasuk barang dari struknya), anggaran, dan tagihan berulang
/// dipindahkan ke kategori yang dipertahankan.
Future<int> mergeDuplicateCategories(Repository repo) async {
  // Urutan pasti (sort, lalu id) supaya semua perangkat memilih kategori yang sama.
  final cats = [...repo.categories]
    ..sort((a, b) {
      final c = a.sort.compareTo(b.sort);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
  final remap = <String, String>{};
  final changed = <String, Entity>{};
  String norm(String s) =>
      s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  // Kategori utama dulu, lalu subkategori (induknya mungkin ikut dipindah).
  for (final roots in [true, false]) {
    final keep = <String, Category>{};
    for (final c in cats.where((c) => (c.parentId == null) == roots)) {
      final parent = remap[c.parentId] ?? c.parentId;
      if (parent != c.parentId) {
        c.parentId = parent;
        changed[c.id] = c;
      }
      final k = '${c.kind.name}:${parent ?? ''}:${norm(c.name)}';
      final first = keep[k];
      if (first == null) {
        keep[k] = c;
      } else {
        remap[c.id] = first.id;
        c.deleted = true;
        changed[c.id] = c;
      }
    }
  }
  if (remap.isEmpty) return 0;
  String? to(String? id) => remap[id] ?? id;
  for (final t in repo.allTxns) {
    var hit = false;
    if (remap.containsKey(t.categoryId)) {
      t.categoryId = to(t.categoryId);
      hit = true;
    }
    final sp = t.splits;
    if (sp.any((x) => remap.containsKey(x.categoryId))) {
      for (final x in sp) {
        x.categoryId = to(x.categoryId)!;
      }
      t.splits = sp;
      hit = true;
    }
    // Barang dari struk menyimpan kategorinya sendiri.
    final items = t.items;
    if (items.any((x) => remap.containsKey(x.categoryId))) {
      for (final x in items) {
        x.categoryId = to(x.categoryId);
      }
      t.items = items;
      hit = true;
    }
    if (hit) changed[t.id] = t;
  }
  for (final b in repo.budgets) {
    if (b.items.any((x) => remap.containsKey(x.categoryId))) {
      final seen = <String>{};
      b.items = [
        for (final x in b.items)
          if (seen.add(to(x.categoryId)!))
            BudgetItem(to(x.categoryId)!, x.limit),
      ];
      changed[b.id] = b;
    }
  }
  for (final rr in repo.recurring) {
    if (remap.containsKey(rr.categoryId)) {
      rr.categoryId = to(rr.categoryId);
      changed[rr.id] = rr;
    }
  }
  for (final w in repo.wishes.where((x) => remap.containsKey(x.categoryId))) {
    changed[w.id] = w..categoryId = to(w.categoryId);
  }
  for (final x in repo.autoRules) {
    if (remap.containsKey(x.categoryId)) {
      changed[x.id] = x..categoryId = to(x.categoryId);
    }
  }
  for (final e in repo.events.where((x) => remap.containsKey(x.categoryId))) {
    changed[e.id] = e..categoryId = to(e.categoryId);
  }
  for (final c in repo.challenges) {
    if (remap.containsKey(c.categoryId)) {
      changed[c.id] = c..categoryId = to(c.categoryId);
    }
  }
  await repo.upsertAll(changed.values);
  return remap.length;
}

/// Nama dompet bawaan dan dompet contoh. Dompet lain dibuat pengguna sendiri.
const seedAccountNames = {
  'Uang tunai',
  'Rekening bank',
  'E-wallet',
  'Kartu kredit',
};

/// Saldo awal akun ini berasal dari data contoh (bukan diisi pengguna).
/// Data lama belum punya penanda, jadi dikenali dari nilai bawaannya.
bool isSampleBalance(Account a) {
  if (a.extra['sample_balance'] == true) return true;
  if (a.extra['own_balance'] == true) return false;
  return const {3500000, 4200000, 850000, -850000}.contains(a.initialBalance);
}
