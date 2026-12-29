/// Logika murni untuk fitur tambahan: catat cepat, kekayaan bersih,
/// hari tanpa belanja, zakat, kartu kredit, dan impor CSV.
library;

import 'dart:math' show min;

import '../data/models.dart';
import 'calc.dart';
import 'asset.dart' show belongings;
import 'invest.dart';
import 'vehicle.dart' show installmentsLeft;

// ---------------------------------------------------------------- catat cepat

class QuickParse {
  QuickParse({
    required this.kind,
    required this.amount,
    this.categoryId,
    this.memo = '',
  });
  final TxKind kind;
  final int amount;
  final String? categoryId;
  final String memo;
}

final _amountRe = RegExp(
  r'(\d+(?:[.,]\d+)*)\s*(rb|ribu|k|jt|juta|miliar|milyar|mlr|m)?\b',
  caseSensitive: false,
);

/// Kata kunci → nama kategori bawaan. Dicocokkan juga ke nama kategori pengguna.
const _keywords = <String, List<String>>{
  'Orang tua & keluarga': ['orang tua', 'ortu', 'nafkah'],
  'Hari raya': ['lebaran', 'natal', 'imlek', 'nyepi', 'waisak'],
  'Hajatan': ['hajatan'],
  'Ibadah': ['ibadah'],
  'Pekerjaan': ['coworking'],
  'Iklan & promosi': ['iklan', 'promosi'],
  'Hobi & kerajinan': ['hobi', 'kerajinan'],
  'Pasangan & kencan': ['pasangan', 'pacar'],
  'Royalti & lisensi': ['royalti'],
  'Dokumen & surat': ['paspor', 'skck', 'notaris', 'legalisir'],
  'Dapat arisan': ['dapat arisan', 'menang arisan'],
  'Bantuan & subsidi': ['bantuan pemerintah'],
  'Makanan': [
    'makan',
    'nasi',
    'bakso',
    'mie',
    'sarapan',
    'siang',
    'malam',
    'ayam',
    'warteg',
    'gofood',
    'grabfood',
    'snack',
    'jajan',
  ],
  'Kopi': ['kopi', 'coffee', 'starbucks', 'latte', 'teh', 'boba'],
  'Rokok': ['rokok', 'sigaret', 'kretek', 'surya', 'sampoerna', 'djarum'],
  'Perawatan diri': ['sabun', 'sampo', 'odol', 'parfum', 'cukur'],
  'Kebersihan & laundry': ['laundry', 'deterjen', 'cuci'],
  'Langganan': ['langganan', 'subscription', 'premium'],
  'Biaya bank & admin': ['biaya admin', 'fee', 'admin'],
  'Sepeda': ['sepeda', 'gowes'],
  'Olahraga': ['gym', 'olahraga', 'futsal'],
  'Belanja': [
    'belanja',
    'indomaret',
    'alfamart',
    'supermarket',
    'shopee',
    'tokopedia',
    'sabun',
    'pasar',
  ],
  'Transportasi': [
    'bensin',
    'pertalite',
    'pertamax',
    'parkir',
    'tol',
    'gojek',
    'grab',
    'ojek',
    'taksi',
    'kereta',
    'krl',
    'bus',
    'angkot',
  ],
  'Listrik': ['listrik', 'pln', 'token'],
  'Internet & Pulsa': [
    'pulsa',
    'kuota',
    'internet',
    'wifi',
    'indihome',
    'paket data',
  ],
  'Tagihan': ['tagihan', 'bpjs', 'pdam', 'air', 'cicilan', 'iuran'],
  'Rumah': ['kos', 'kost', 'sewa', 'kontrakan', 'rumah'],
  'Hiburan': ['nonton', 'bioskop', 'netflix', 'spotify', 'konser', 'game'],
  'Kesehatan': ['obat', 'apotek', 'dokter', 'klinik', 'vitamin', 'rumah sakit'],
  'Pakaian': ['baju', 'celana', 'sepatu', 'kaos', 'jaket'],
  'Pendidikan': ['buku', 'kursus', 'sekolah', 'kuliah', 'spp'],
  'Hadiah': ['kado', 'hadiah', 'sumbangan', 'sedekah', 'infak', 'zakat'],
  'Gaji': ['gaji', 'salary', 'payroll'],
  'Bonus': ['bonus', 'thr', 'insentif'],
  'Bonus penjualan': ['penjualan', 'komisi', 'fee'],
  'Lembur': ['lembur'],
  'Sampingan': ['freelance', 'proyek', 'sampingan', 'jualan'],
  'Investasi': ['dividen', 'bunga', 'investasi'],
};

/// Kata kunci untuk subkategori bawaan (dicek sebelum kata kunci kategori utama).
/// Urutan penting: yang lebih spesifik ditaruh lebih dulu.
const _subKeywords = <String, List<String>>{
  // v6: iklan. Ditaruh paling atas supaya "top up tiktok ads" tidak jatuh ke
  // kategori top up (sama-sama dua kata, yang lebih dulu menang).
  'Facebook Ads': [
    'meta ads',
    'ads meta',
    'iklan meta',
    'facebook ads',
    'ads facebook',
    'iklan facebook',
    'iklan di facebook',
    'fb ads',
    'ads fb',
    'iklan fb',
    'iklan di fb',
  ],
  'Instagram Ads': [
    'instagram ads',
    'ads instagram',
    'iklan instagram',
    'iklan di instagram',
    'ig ads',
    'ads ig',
    'iklan ig',
    'iklan di ig',
  ],
  'TikTok Ads': [
    'tiktok ads',
    'ads tiktok',
    'iklan tiktok',
    'iklan di tiktok',
    'tiktok shop ads',
    'iklan tiktok shop',
    'gmv max',
  ],
  'Google Ads': [
    'google ads',
    'ads google',
    'iklan google',
    'iklan di google',
    'adwords',
  ],
  'YouTube Ads': [
    'youtube ads',
    'ads youtube',
    'iklan youtube',
    'iklan di youtube',
  ],
  'Shopee Ads': ['shopee ads', 'ads shopee', 'iklan shopee', 'iklan di shopee'],
  'Tokopedia Ads': [
    'tokopedia ads',
    'ads tokopedia',
    'iklan tokopedia',
    'iklan di tokopedia',
    'topads',
  ],
  'Endorse & influencer': [
    'bayar endorse',
    'jasa endorse',
    'biaya endorse',
    'influencer',
    'selebgram',
  ],
  'Spanduk & brosur': [
    'spanduk',
    'brosur',
    'baliho',
    'banner',
    'flyer',
    'cetak brosur',
    'cetak spanduk',
  ],
  'Iklan lainnya': [
    'ads',
    'top up ads',
    'top up iklan',
    'topup iklan',
    'saldo iklan',
    'iklan koran',
  ],
  // v8: biaya bank.
  'Transfer beda bank': [
    'transfer beda bank',
    'transfer antar bank',
    'bi-fast',
    'bifast',
    'bi fast',
    'rtgs',
    'skn',
  ],
  'Transfer luar negeri': ['transfer luar negeri', 'biaya remitansi'],
  'Fee & potongan bank': [
    'fee bank',
    'biaya bank',
    'potongan bank',
    'potongan bulanan',
    'dipotong bank',
    'diambil bank',
  ],
  'Biaya kartu ATM': ['kartu atm', 'ganti kartu atm', 'biaya kartu debit'],
  'SMS & mobile banking': [
    'sms banking',
    'biaya mobile banking',
    'notifikasi bank',
  ],
  'Biaya VA & minimarket': [
    'biaya va',
    'biaya virtual account',
    'admin alfamart',
    'admin indomaret',
  ],
  // v9: ditaruh sebelum yang lebih umum, sama seperti v8.
  'Bakso & mi ayam': [
    'bakso',
    'mie ayam',
    'mi ayam',
    'bakwan malang',
    'cuanki',
  ],
  'Sate & bakaran': ['sate', 'satay', 'ayam bakar', 'ikan bakar', 'barbeque'],
  'Gorengan': [
    'gorengan',
    'bakwan',
    'tahu isi',
    'pisang goreng',
    'tempe mendoan',
  ],
  'Sarapan': [
    'sarapan',
    'bubur ayam',
    'nasi uduk',
    'lontong sayur',
    'nasi kuning',
  ],
  'Seafood': ['seafood', 'udang', 'kepiting', 'cumi', 'kerang', 'lobster'],
  'Makanan Jepang & Korea': [
    'sushi',
    'ramen',
    'takoyaki',
    'bento',
    'ramyeon',
    'tteokbokki',
    'korean bbq',
    'shabu',
  ],
  'Salad & makanan sehat': ['salad', 'granola', 'oatmeal', 'makanan sehat'],
  'Buah potong & rujak': ['buah potong', 'rujak', 'semangka', 'salad buah'],
  'Sambal & kerupuk': ['sambal', 'kerupuk', 'cabai', 'cabe'],
  'Cokelat & permen': ['cokelat', 'coklat', 'permen', 'silverqueen'],
  'Boba & minuman kekinian': [
    'boba',
    'bubble tea',
    'chatime',
    'xing fu tang',
    'es kekinian',
  ],
  'Matcha & teh': ['matcha', 'green tea', 'teh hijau'],
  'Belanja bulanan': ['belanja bulanan', 'stok bulanan'],
  'Perkakas': ['perkakas', 'obeng', 'bor listrik', 'tang'],
  'Baterai & senter': ['baterai', 'batu baterai', 'senter'],
  'Bunga & tanaman hias': ['bunga hias', 'tanaman hias', 'monstera', 'anggrek'],
  'MRT & LRT': ['mrt', 'lrt'],
  'Bajaj': ['bajaj', 'bajay'],
  'Sewa sepeda & skuter': ['sewa sepeda', 'sewa skuter', 'skuter listrik'],
  'Alat rambut & catok': ['beli catok', 'beli hairdryer', 'sisir', 'pomade'],
  'Lotion & tabir surya': ['lotion', 'body lotion', 'tabir surya', 'sunblock'],
  'Cuci sepatu & tas': ['cuci sepatu', 'cuci tas'],
  'Cuci karpet & sofa': ['cuci karpet', 'cuci sofa', 'cuci kasur'],
  'Kantong & tempat sampah': [
    'kantong sampah',
    'plastik sampah',
    'tempat sampah',
  ],
  'Sedot WC & saluran': ['sedot wc', 'wc mampet', 'saluran mampet'],
  'Modem & router': ['modem', 'router', 'mifi'],
  'Dukung kreator': ['saweria', 'trakteer', 'patreon', 'karyakarsa'],
  'Langganan desain & foto': [
    'canva pro',
    'adobe',
    'lightroom',
    'capcut pro',
    'photoshop',
  ],
  'Air tangki & jeriken': ['air tangki', 'jeriken air', 'jerigen air'],
  'Genset & aki cadangan': ['genset', 'solar genset', 'ups listrik'],
  'Panel surya': ['panel surya', 'plts atap'],
  'Material bangunan': [
    'material bangunan',
    'toko bangunan',
    'batu bata',
    'pasir bangunan',
    'beli semen',
  ],
  'Pintu & jendela': ['pintu', 'jendela', 'kusen', 'engsel'],
  'Gorden & karpet': ['gorden', 'karpet', 'tirai'],
  'Pajangan & lilin': [
    'pajangan',
    'hiasan dinding',
    'lilin aromaterapi',
    'pigura',
  ],
  'Cek gula & kolesterol': [
    'cek gula',
    'cek kolesterol',
    'cek gula darah',
    'strip gula',
    'asam urat',
  ],
  'Lensa kontak': ['lensa kontak', 'softlens', 'softlen'],
  'Masker & hand sanitizer': ['masker', 'hand sanitizer'],
  'Alat bantu jalan': ['kursi roda', 'tongkat jalan', 'kruk', 'walker lansia'],
  'Diet & gizi': ['ahli gizi', 'katering diet', 'konsultasi gizi'],
  'Taman bermain': [
    'taman bermain',
    'dufan',
    'timezone',
    'trans studio',
    'pasar malam',
  ],
  'Pantai & kolam renang': ['tiket pantai', 'masuk pantai', 'main ke pantai'],
  'Museum & pameran': ['museum', 'pameran', 'galeri seni'],
  'Teater & stand-up': [
    'teater',
    'stand up comedy',
    'standup comedy',
    'wayang orang',
  ],
  'Merajut & menjahit': [
    'benang rajut',
    'merajut',
    'mesin jahit',
    'benang jahit',
  ],
  'Melukis & kerajinan': ['cat air', 'kanvas', 'melukis', 'clay'],
  'Catur & board game': ['catur', 'board game', 'kartu uno', 'puzzle'],
  'Rakit model & diecast': ['gundam', 'gunpla', 'hot wheels', 'tamiya', 'lego'],
  'Drone & RC': ['drone', 'mobil rc'],
  'Bahan & alat hobi': ['alat hobi', 'bahan hobi'],
  'Jaket & sweter': ['jaket', 'sweter', 'sweater', 'hoodie'],
  'Kaus kaki & stoking': ['kaus kaki', 'kaos kaki', 'stoking'],
  'Kemeja & baju kerja': ['kemeja', 'dasi', 'jas kantor', 'blazer'],
  'Sepatu formal & hak': [
    'sepatu hak',
    'high heels',
    'sepatu pantofel',
    'pantofel',
  ],
  'Aki kendaraan': ['aki motor', 'aki mobil', 'ganti aki'],
  'Uji KIR & emisi': ['uji kir', 'uji emisi'],
  'Cat & ketok magic': ['ketok magic', 'cat mobil', 'cat motor', 'baret mobil'],
  'Sepeda listrik': ['sepeda listrik'],
  'Badminton': ['raket', 'kok badminton', 'shuttlecock', 'bulu tangkis'],
  'Tenis & padel': ['raket tenis', 'main tenis', 'main padel', 'raket padel'],
  'Basket & voli': ['bola basket', 'main basket', 'bola voli', 'main voli'],
  'Golf': ['golf', 'driving range'],
  'Selam & selancar': ['diving', 'menyelam', 'selancar', 'surfing'],
  'Berkuda': ['berkuda', 'panahan'],
  'Bimbel & try out': ['bimbel', 'try out', 'tryout'],
  'Praktikum & lab': ['praktikum', 'jas lab'],
  'Les musik & seni': [
    'les piano',
    'les gitar',
    'les musik',
    'les tari',
    'les gambar',
  ],
  'Iuran komite sekolah': ['uang komite', 'iuran komite'],
  'Ulang tahun anak': ['ultah anak', 'ulang tahun anak'],
  'Playground': ['playground', 'mandi bola', 'kidzania'],
  'Tabungan anak': ['tabungan anak', 'celengan anak'],
  'Kelinci & hamster': ['kelinci', 'hamster', 'marmut'],
  'Reptil & kura-kura': ['kura kura', 'kura-kura', 'reptil', 'iguana', 'gecko'],
  'Kandang & mainan hewan': [
    'kandang kucing',
    'kandang anjing',
    'mainan kucing',
  ],
  'Makan berdua': ['makan berdua', 'dinner romantis', 'candle light dinner'],
  'Kado pasangan': ['kado pacar', 'kado istri', 'kado suami', 'hadiah pacar'],
  'Bunga untuk pasangan': ['bunga pacar', 'bunga istri', 'buket pacar'],
  'Jalan berdua': ['kencan', 'ngedate', 'pacaran', 'malam mingguan'],
  'Hari jadi': ['anniversary', 'hari jadi', 'valentine'],
  'Wisata pantai & snorkeling': ['snorkeling', 'sewa perahu', 'wisata pantai'],
  'Tukar uang asing': ['tukar uang asing', 'money changer', 'tukar dolar'],
  'Internet luar negeri': [
    'esim luar negeri',
    'wifi luar negeri',
    'internet luar negeri',
  ],
  'Foto liburan': ['foto liburan', 'sewa kamera'],
  'Kado pernikahan': ['kado nikah', 'kado nikahan', 'kado pernikahan'],
  'Kado bayi': ['kado bayi', 'kado lahiran'],
  'Kado guru & rekan': ['kado guru', 'kado bos', 'kado rekan'],
  'Gotong royong & ronda': ['gotong royong', 'kerja bakti'],
  'Donasi bencana': ['donasi bencana', 'donasi gempa', 'donasi banjir'],
  'Natal': ['pohon natal', 'kado natal', 'tukar kado natal'],
  'Imlek & Cap Go Meh': [
    'imlek',
    'cap go meh',
    'kue keranjang',
    'lampion imlek',
  ],
  'Kembang api': ['kembang api', 'petasan', 'mercon'],
  'Waisak': ['waisak'],
  'Sewa gedung & dekorasi': [
    'sewa gedung',
    'dekorasi pelaminan',
    'sewa pelaminan',
  ],
  'Rias & busana pengantin': ['rias pengantin', 'baju pengantin', 'mua nikah'],
  'Mas kawin': ['mas kawin'],
  'Hiburan hajatan': ['organ tunggal', 'sewa sound system', 'sewa dangdut'],
  'Zakat emas & tabungan': [
    'zakat emas',
    'zakat tabungan',
    'zakat mal',
    'zakat maal',
  ],
  'Zakat pertanian': ['zakat pertanian', 'zakat panen'],
  'Donasi kemanusiaan': ['donasi palestina', 'donasi kemanusiaan', 'kitabisa'],
  'Gereja & kolekte': ['gereja', 'uang kolekte'],
  'Pura & wihara': ['pura', 'wihara', 'vihara', 'klenteng'],
  'Tasbih & kitab': ['tasbih', 'rosario', 'beli alkitab'],
  'Dupa & lilin': ['dupa', 'hio', 'lilin doa'],
  'Cicilan renovasi': ['cicilan renovasi'],
  'Cicilan umrah & haji': ['cicilan umrah', 'cicilan umroh', 'talangan haji'],
  'Asuransi hewan': ['asuransi hewan', 'asuransi kucing'],
  'Konsultan & lapor pajak': [
    'konsultan pajak',
    'jasa lapor pajak',
    'lapor spt',
  ],
  'Terjemah tersumpah': ['penerjemah tersumpah', 'terjemah ijazah'],
  'Merek & hak cipta': ['daftar merek', 'hak cipta'],
  'Hadiah orang tua': ['kado ibu', 'kado bapak', 'hadiah ibu', 'hadiah bapak'],
  'Kebutuhan kakek & nenek': ['uang nenek', 'uang kakek'],
  'Makan siang kantor': ['makan siang kantor', 'kantin kantor'],
  'Seragam & baju kerja': ['seragam kantor', 'baju kerja'],
  'Alat kerja lapangan': ['sepatu safety', 'alat kerja', 'helm proyek'],
  'Lazada Ads': ['lazada ads', 'ads lazada', 'iklan lazada'],
  'WhatsApp & siaran pesan': ['whatsapp blast', 'wa blast', 'whatsapp api'],
  'Jasa desain & konten': ['jasa edit video', 'bikin logo', 'jasa konten'],
  'Ternak ayam': ['bibit ayam', 'vaksin ayam', 'kandang ayam'],
  'Kambing & domba': ['beli kambing', 'pakan kambing', 'domba'],
  'Sewa traktor & panen': ['sewa traktor', 'bajak sawah', 'combine harvester'],
  'Kolam & tambak': ['tambak', 'bibit lele', 'pakan lele', 'bibit ikan'],
  'Biaya panen': ['biaya panen', 'ongkos panen', 'karung gabah'],
  'Barang rusak': ['barang rusak', 'layar pecah', 'hp rusak'],
  'Kunci hilang': ['kunci hilang'],
  'Uang cuti': ['uang cuti'],
  'Uang perjalanan dinas': ['uang dinas', 'sppd'],
  'Bonus kehadiran': ['bonus kehadiran', 'premi hadir'],
  'Jual kerajinan': ['jual kerajinan', 'jual rajutan'],
  'Jual sayur & buah': ['jual sayur', 'jual buah'],
  'Jual hewan & telur': [
    'jual telur',
    'jual ayam',
    'jual kambing',
    'jual sapi',
  ],
  'Untung emas': ['untung emas'],
  'Bagi hasil usaha': ['bagi hasil usaha', 'bagi hasil'],
  'Jahit & laundry': ['upah jahit', 'hasil jahit', 'hasil laundry'],
  'Jasa rias & kecantikan': ['honor mua', 'jasa rias'],
  'Mengasuh & bersih-bersih': ['upah momong', 'upah bersih'],
  'Main musik & tampil': ['honor manggung', 'honor nyanyi'],
  'Royalti buku & tulisan': ['royalti buku', 'royalti novel'],
  'Royalti musik & video': ['royalti musik', 'royalti lagu'],
  'Lisensi & waralaba': ['royalti waralaba', 'terima lisensi'],
  'Uang ulang tahun': ['uang ulang tahun', 'uang ultah'],
  'Bagi hasil bank syariah': ['bagi hasil bank', 'bagi hasil tabungan'],
  // v8: ditaruh sebelum yang lebih umum (jumlah kata sama, yang dulu menang).
  'Makanan cepat saji': ['mcd', 'mcdonald', 'kfc', 'burger', 'pizza', 'hokben'],
  'Es krim & dessert': ['es krim', 'gelato', 'mixue', 'dessert'],
  'Barang bekas & thrift': ['thrift', 'thrifting', 'beli barang bekas'],
  'Cetak foto & bingkai': ['cetak foto', 'bingkai', 'pas foto'],
  'Becak & ojek pangkalan': ['becak', 'bentor', 'ojek pangkalan', 'opang'],
  'Kuku & alis': ['nail art', 'manicure', 'sulam alis', 'eyelash'],
  'Voucher WiFi': ['voucher wifi', 'wifi harian'],
  'Domain & hosting': ['hosting', 'domain'],
  'Langganan game': ['game pass', 'ps plus', 'nintendo online'],
  'VPN & antivirus': ['vpn', 'antivirus'],
  'Telepon rumah': ['telepon rumah'],
  'Servis AC': ['servis ac', 'service ac', 'cuci ac', 'isi freon'],
  'Tukang & kuli harian': ['upah tukang', 'bayar tukang', 'kuli'],
  'Perlengkapan tidur': ['kasur', 'bantal', 'sprei', 'seprai', 'selimut'],
  'Kunci & gembok': ['gembok', 'duplikat kunci', 'tukang kunci'],
  'CCTV & keamanan rumah': ['cctv'],
  'Basmi rayap & hama': ['rayap', 'racun tikus', 'pest control'],
  'KB & kontrasepsi': ['suntik kb', 'pil kb', 'kontrasepsi', 'kondom'],
  'Operasi': ['operasi'],
  'Ambulans': ['ambulans', 'ambulance'],
  'Biliar & bowling': ['biliar', 'billiard', 'bowling'],
  'Alat musik': ['alat musik', 'senar gitar', 'beli gitar'],
  'Fotografi': ['lensa kamera', 'tripod', 'beli kamera'],
  'Koleksi': ['action figure', 'diecast', 'photocard'],
  'Jam tangan': ['jam tangan', 'smartwatch'],
  'Topi & ikat pinggang': ['topi', 'ikat pinggang'],
  'Beli kendaraan': ['beli motor', 'beli mobil', 'dp motor', 'dp mobil'],
  'Helm & jas hujan': ['helm', 'jas hujan'],
  'Sewa garasi & penitipan': ['sewa garasi', 'penitipan motor', 'titip motor'],
  'Bela diri': ['karate', 'silat', 'taekwondo', 'muay thai', 'boxing'],
  'Suplemen olahraga': ['whey', 'creatine', 'protein shake'],
  'Iuran klub olahraga': ['iuran klub', 'iuran futsal', 'iuran badminton'],
  'Antar jemput sekolah': ['antar jemput sekolah', 'jemputan sekolah'],
  'Laptop & alat belajar': ['laptop kuliah', 'laptop sekolah', 'kalkulator'],
  'Ekstrakurikuler': ['ekskul', 'ekstrakurikuler', 'pramuka'],
  'Skripsi & penelitian': ['skripsi', 'tesis', 'penelitian'],
  'Perlengkapan bayi': ['stroller', 'botol susu', 'perlengkapan bayi'],
  'Obat & vitamin anak': ['obat anak', 'vitamin anak'],
  'Les anak': ['les anak', 'les calistung'],
  'Penitipan hewan': ['pet hotel', 'penitipan kucing', 'penitipan hewan'],
  'Vaksin & steril hewan': ['steril kucing', 'vaksin kucing', 'vaksin anjing'],
  'Burung & unggas hias': ['pakan burung', 'kandang burung'],
  'Bagasi & biaya bandara': ['bagasi', 'airport tax'],
  'Konsol & aksesoris game': ['joystick', 'gamepad', 'beli ps5', 'konsol'],
  'Iuran organisasi': ['iuran organisasi', 'iuran anggota'],
  'Reuni & kumpul keluarga': ['reuni', 'kumpul keluarga'],
  'Kegiatan 17 Agustus': ['17 agustus', '17an', 'agustusan'],
  'Zakat penghasilan': ['zakat penghasilan', 'zakat profesi', 'zakat gaji'],
  'Santunan yatim & dhuafa': ['anak yatim', 'santunan', 'panti asuhan'],
  'Cicilan emas': ['cicilan emas'],
  'Cicilan perabot': ['cicilan perabot', 'cicilan kulkas', 'cicilan sofa'],
  'Cicilan pendidikan': ['cicilan kuliah', 'cicilan ukt', 'student loan'],
  'Asuransi gadget': ['asuransi hp', 'asuransi gadget'],
  'Pajak usaha': ['pajak umkm', 'pajak usaha', 'pph final'],
  'Bea masuk': ['bea masuk', 'bea cukai'],
  'Obat orang tua': ['obat ibu', 'obat bapak', 'obat orang tua'],
  'Biaya sekolah adik & keponakan': ['sekolah adik', 'kuliah adik'],
  'Ziarah & nyekar': ['ziarah', 'nyekar', 'tabur bunga'],
  'Tahun baru': ['tahun baru', 'kembang api'],
  'Galungan & Nyepi': ['galungan', 'kuningan', 'ogoh-ogoh'],
  'Tenda & katering hajatan': ['sewa tenda', 'katering nikah'],
  'Foto & video acara': ['foto prewedding', 'prewedding', 'fotografer'],
  'Undangan & suvenir': ['cetak undangan', 'undangan nikah', 'suvenir'],
  'Tujuh bulanan': ['tujuh bulanan', 'mitoni', 'baby shower'],
  'Pengajian & kegiatan masjid': ['pengajian', 'majelis taklim'],
  'Pelatihan & seminar': ['seminar', 'webinar', 'workshop', 'pelatihan'],
  'Software kerja': ['lisensi software', 'microsoft 365', 'zoom pro'],
  'Kulakan & stok jualan': ['kulakan', 'stok jualan', 'modal jualan'],
  'Sertifikat tanah': ['sertifikat tanah', 'bpn'],
  'Surat nikah': ['surat nikah', 'buku nikah'],
  'Pupuk & obat tanaman': ['pupuk sawah', 'pestisida', 'pupuk urea'],
  'Bibit & benih': ['benih', 'bibit padi', 'bibit jagung'],
  'Pakan ternak': ['pakan ternak', 'pakan ayam', 'pakan sapi', 'dedak'],
  'Alat tani': ['cangkul', 'sewa traktor', 'alat tani'],
  'Upah buruh tani': ['buruh tani', 'upah panen', 'upah tanam'],
  'Sewa lahan': ['sewa lahan', 'sewa sawah'],
  'Uang hilang': ['uang hilang', 'kehilangan', 'kecopetan', 'dompet hilang'],
  'Kena tipu': ['kena tipu', 'ketipu', 'penipuan'],
  'Ganti rugi': ['ganti rugi'],
  'Darurat & bencana': ['bencana', 'kebanjiran', 'gempa'],
  'Gaji harian & mingguan': ['gaji harian', 'gaji mingguan', 'upah harian'],
  'Uang piket & sif': ['uang piket', 'uang shift', 'uang sif'],
  'Rapel gaji': ['rapel', 'rapelan'],
  'Pesangon': ['pesangon'],
  'Bonus target': ['bonus target'],
  'Jual makanan & katering': ['jual makanan', 'jual kue', 'pesanan katering'],
  'Reseller & dropship': ['reseller', 'dropship'],
  'Jual pulsa & PPOB': ['jual pulsa', 'ppob'],
  'Jual kendaraan': ['jual motor', 'jual mobil'],
  'Untung kripto': ['untung kripto', 'jual bitcoin', 'jual kripto'],
  'Jasa titip': ['jastip', 'jasa titip'],
  'Kerja harian lepas': ['kerja harian', 'upah kuli'],
  'Foto & desain': ['jasa desain', 'jasa foto', 'hasil foto'],
  'MC & ceramah': ['honor mc', 'honor ceramah'],
  'Hadiah lomba': ['menang lomba', 'hadiah lomba'],
  'Warisan & hibah': ['warisan', 'hibah'],
  'Dari saudara': ['dari kakak', 'dari adik', 'dari paman', 'dari tante'],
  'Dari teman': ['dari teman'],
  'KIP Kuliah': ['kip kuliah'],
  'Uang saku beasiswa': ['uang saku beasiswa'],
  'Bonus aplikasi & referral': ['referral', 'bonus aplikasi'],
  'Sewa tanah & sawah': ['terima sewa tanah', 'terima sewa sawah'],
  'Sewa tempat usaha': ['terima sewa ruko'],
  'Bantuan sekolah (PIP)': ['bantuan pip', 'dana pip'],
  'Kartu Prakerja': ['prakerja'],
  'Uang jaminan kembali': ['deposit kembali', 'jaminan kembali'],
  'Tunjangan kehilangan kerja': ['jkp', 'kehilangan pekerjaan'],
  // v5: kategori khas Indonesia yang lebih lengkap
  'Minyak & bumbu': ['minyak goreng', 'bumbu', 'garam', 'kecap'],
  'Mi instan & frozen food': [
    'mi instan',
    'mie instan',
    'indomie',
    'frozen food',
    'nugget',
    'sosis',
  ],
  'Katering & bekal': ['katering', 'catering', 'bekal'],
  'Buka puasa & sahur': ['buka puasa', 'bukber', 'takjil', 'sahur'],
  'Warkop & kopi keliling': ['warkop', 'kopi keliling', 'starling'],
  'Belanja pasar': ['belanja pasar', 'pasar pagi', 'tukang sayur'],
  'Perlengkapan dapur': ['wajan', 'rice cooker', 'blender', 'panci'],
  'Ongkir & kirim paket': [
    'ongkir',
    'kirim paket',
    'jne',
    'jnt',
    'sicepat',
    'anteraja',
    'pos indonesia',
  ],
  'Isi saldo e-toll': [
    'top up etoll',
    'topup etoll',
    'isi e-toll',
    'saldo e-toll',
    'isi emoney',
    'top up emoney',
  ],
  'Travel & shuttle': ['travel bandung', 'shuttle', 'travel jakarta'],
  'Kapal & feri': ['kapal laut', 'feri', 'ferry', 'pelni', 'speedboat'],
  'Sewa kendaraan': [
    'sewa motor',
    'sewa mobil',
    'rental mobil',
    'rental motor',
  ],
  'Cas kendaraan listrik': [
    'spklu',
    'cas mobil listrik',
    'cas motor listrik',
    'tukar baterai',
  ],
  'Salon & spa': ['creambath', 'smoothing', 'spa', 'facial', 'catok'],
  'Pijat & urut': ['pijat', 'urut', 'refleksi', 'kerokan'],
  'Pembalut': ['pembalut', 'softex', 'laurier', 'charm'],
  'Obat nyamuk & serangga': [
    'obat nyamuk',
    'baygon',
    'kapur barus',
    'anti nyamuk',
  ],
  'Kartu SIM & roaming': ['kartu perdana', 'roaming', 'esim'],
  'Langganan belajar': ['ruangguru', 'zenius', 'duolingo', 'skill academy'],
  'Keanggotaan belanja': ['member belanja', 'plus tokopedia', 'shopee vip'],
  'BPJS Ketenagakerjaan': ['bpjs tk', 'bpjs ketenagakerjaan', 'jamsostek'],
  'IPL & apartemen': ['ipl', 'service charge', 'iuran apartemen'],
  'Gas pipa PGN': ['pgn', 'gas pipa', 'gas pertagas'],
  'TV kabel & parabola': ['tv kabel', 'parabola', 'transvision', 'k-vision'],
  'Tambah daya & instalasi': ['tambah daya', 'instalasi listrik'],
  'Gaji ART & sopir': [
    'gaji art',
    'gaji pembantu',
    'gaji sopir',
    'asisten rumah tangga',
  ],
  'Renovasi': ['renovasi', 'semen', 'batu bata', 'keramik'],
  'Elektronik rumah': ['kulkas', 'mesin cuci', 'kipas angin'],
  'Tanaman & kebun': ['pupuk', 'bibit', 'pot bunga', 'tanaman'],
  'Pompa & air sumur': ['pompa air', 'sedot wc', 'tangki air', 'toren'],
  'Pindahan': ['pindahan'],
  'Biaya kartu kredit': [
    'iuran tahunan kartu',
    'annual fee',
    'biaya kartu kredit',
  ],
  'Biaya QRIS & layanan': ['biaya qris', 'biaya layanan', 'biaya aplikasi'],
  'Selisih kurs': ['selisih kurs'],
  'Cek lab & medical check-up': [
    'cek lab',
    'medical check up',
    'mcu',
    'cek darah',
    'rontgen',
    'usg',
  ],
  'Vaksin': ['vaksin'],
  'Jamu & herbal': ['jamu', 'herbal', 'tolak angin', 'madu'],
  'Alat kesehatan': [
    'masker medis',
    'tensimeter',
    'termometer',
    'plester',
    'kursi roda',
  ],
  'Terapi & fisioterapi': ['fisioterapi', 'terapi', 'akupunktur', 'bekam'],
  'Psikolog & konseling': ['psikolog', 'psikiater', 'konseling'],
  'Nongkrong': ['nongkrong', 'nongki'],
  'Buku & komik': ['novel', 'komik', 'manga'],
  'Memancing': ['mancing', 'memancing', 'umpan pancing'],
  'Tiket pertandingan': ['tiket bola', 'tiket pertandingan', 'nonton bola'],
  'Hijab & busana muslim': [
    'hijab',
    'kerudung',
    'jilbab',
    'mukena',
    'gamis',
    'koko',
    'sarung',
  ],
  'Batik & kebaya': ['batik', 'kebaya'],
  'Pakaian dalam': ['pakaian dalam', 'celana dalam', 'kaos kaki'],
  'Perhiasan': ['perhiasan', 'cincin', 'kalung', 'gelang'],
  'Tambal ban': ['tambal ban', 'ban bocor'],
  'Aksesoris & modifikasi': [
    'aksesoris motor',
    'aksesoris mobil',
    'modifikasi',
    'helm motor',
  ],
  'Tilang': ['tilang', 'etle'],
  'Derek & darurat': ['derek', 'towing'],
  'Lari & event': ['fun run', 'marathon', 'race pack', 'jersey lari'],
  'Yoga & pilates': ['yoga', 'pilates', 'zumba'],
  'Uang pangkal': ['uang pangkal', 'uang gedung', 'daftar ulang'],
  'Seragam sekolah': ['seragam sekolah', 'sepatu sekolah'],
  'Study tour & kegiatan': [
    'study tour',
    'kegiatan sekolah',
    'uang kas kelas',
    'karyawisata',
  ],
  'Ujian & sertifikasi': [
    'toefl',
    'ielts',
    'biaya ujian',
    'sertifikasi',
    'utbk',
  ],
  'Pesantren & TPA': ['pesantren', 'pondok', 'tpa', 'ngaji'],
  'Wisuda': ['wisuda', 'toga'],
  'MPASI & makan anak': ['mpasi', 'bubur bayi'],
  'Baju anak': ['baju anak', 'baju bayi'],
  'Imunisasi': ['imunisasi', 'vaksin anak', 'posyandu'],
  'Pengasuh & daycare': ['daycare', 'pengasuh', 'babysitter', 'paud'],
  'Kehamilan & persalinan': [
    'persalinan',
    'lahiran',
    'kontrol hamil',
    'bidan',
    'susu hamil',
  ],
  'Grooming': ['grooming'],
  'Ikan & akuarium': ['akuarium', 'ikan hias', 'pakan ikan'],
  'Tur & sewa mobil': ['open trip', 'paket wisata', 'tour guide'],
  'Kemping & naik gunung': ['kemping', 'camping', 'simaksi', 'naik gunung'],
  'Skin & battle pass': ['battle pass', 'skin ml', 'gacha'],
  'Warnet & rental PS': ['warnet', 'rental ps'],
  'Bunga & karangan bunga': ['karangan bunga', 'buket'],
  'Takziah & layat': ['takziah', 'layat', 'melayat', 'duka cita'],
  'Jenguk orang sakit': ['jenguk', 'besuk'],
  'Kas RT & komunitas': ['kas rt', 'uang kas', 'iuran komunitas'],
  'Patungan acara': ['patungan'],
  'Tip & uang rokok': ['uang rokok', 'tip kurir', 'tips'],
  'Zakat fitrah': ['zakat fitrah'],
  'Fidyah': ['fidyah'],
  'Wakaf': ['wakaf'],
  'Pinjaman online': ['pinjol', 'pinjaman online'],
  'Pinjaman bank & KUR': ['kur', 'kta', 'pinjaman bank'],
  'Pinjaman koperasi': ['koperasi', 'simpan pinjam'],
  'Tagihan kartu kredit': ['bayar kartu kredit', 'cicilan kartu kredit'],
  'Gadai': ['gadai', 'pegadaian'],
  'Asuransi pendidikan': ['asuransi pendidikan'],
  'Asuransi rumah': ['asuransi rumah'],
  'Asuransi perjalanan': ['asuransi perjalanan'],
  'BPHTB & balik nama': ['bphtb', 'balik nama'],
  'Retribusi': ['retribusi'],
  'Denda pajak': ['denda pajak'],
  'Gaji pokok': ['gaji pokok'],
  'Tunjangan': ['tunjangan', 'tukin'],
  'Uang makan & transport': ['uang makan', 'uang transport'],
  'Gaji ke-13': ['gaji 13', 'gaji ke 13'],
  'Honor': ['honor', 'honorarium'],
  'Pensiun': ['pensiun', 'taspen'],
  'Bonus tahunan': ['bonus tahunan'],
  'Insentif': ['insentif'],
  'Jualan online': ['jualan online', 'cair shopee', 'cair tokopedia'],
  'Jual barang bekas': ['jual hp', 'barang bekas', 'preloved'],
  'Hasil warung & toko': ['hasil warung', 'hasil toko', 'omzet'],
  'Hasil panen & ternak': ['panen', 'jual gabah', 'jual ternak'],
  'Dividen': ['dividen'],
  'Kupon SBN & obligasi': ['kupon sbn', 'kupon ori', 'kupon obligasi', 'sukuk'],
  'Bunga deposito': ['bunga deposito'],
  'Untung jual aset': ['untung saham', 'jual emas', 'jual saham'],
  'Freelance': ['freelance', 'proyek'],
  'Ojol & kurir': ['narik', 'hasil ojol', 'hasil ngojek'],
  'Konten & afiliasi': ['adsense', 'afiliasi', 'affiliate', 'endorse'],
  'Mengajar & les': ['ngajar', 'mengajar'],
  'Jasa & servis': ['hasil jasa'],
  'Terima angpao & amplop': ['dapat angpao', 'terima angpao', 'dapat amplop'],
  'Undian & kuis': ['menang undian', 'menang kuis'],
  'Dari orang tua': ['dari ortu', 'dari orang tua', 'dari ibu', 'dari bapak'],
  'Dari pasangan': ['dari suami', 'dari istri'],
  'Dari anak': ['dari anak'],
  'Bunga tabungan': ['bunga tabungan', 'bunga bank'],
  'Cashback & poin': ['cashback', 'tukar poin'],
  'Kirim orang tua': [
    'kirim ortu',
    'kirim orang tua',
    'kirim ibu',
    'kirim bapak',
    'uang ibu',
    'uang ortu',
  ],
  'Nafkah & uang belanja': [
    'nafkah',
    'uang belanja istri',
    'uang belanja bulanan',
  ],
  // Memberi, bukan meminjamkan: "pinjam" sengaja tidak ada di sini (lihat Utang).
  'Kasih teman': [
    'kasih teman',
    'ngasih teman',
    'kasih ke teman',
    'ngasih ke teman',
    'kasih uang teman',
    'kasih uang ke teman',
    'ngasih uang ke teman',
    'bantu teman',
    'kirim ke teman',
    'kirim uang ke teman',
    'transfer ke teman',
    'tf ke teman',
    'kasih kawan',
    'ngasih kawan',
    'kasih ke kawan',
    'ngasih ke kawan',
    'kasih uang kawan',
    'kasih uang ke kawan',
    'ngasih uang ke kawan',
    'bantu kawan',
    'kirim ke kawan',
    'kirim uang ke kawan',
    'transfer ke kawan',
    'tf ke kawan',
    'kasih sahabat',
    'ngasih sahabat',
    'kasih ke sahabat',
    'ngasih ke sahabat',
    'kasih uang sahabat',
    'kasih uang ke sahabat',
    'ngasih uang ke sahabat',
    'bantu sahabat',
    'kirim ke sahabat',
    'kirim uang ke sahabat',
    'transfer ke sahabat',
    'tf ke sahabat',
  ],
  'Bantu saudara': ['bantu saudara', 'bantu adik', 'bantu kakak'],
  'Perawatan lansia': ['perawat lansia', 'popok dewasa'],
  'Mudik': ['mudik', 'pulang kampung'],
  'THR & angpao': [
    'bagi thr',
    'kasih thr',
    'thr keponakan',
    'angpao',
    'salam tempel',
  ],
  'Kue & hidangan hari raya': [
    'kue lebaran',
    'nastar',
    'kue kering',
    'ketupat',
    'opor',
  ],
  'Baju hari raya': ['baju lebaran', 'baju natal'],
  'Hampers & parsel': ['hampers', 'parsel'],
  'Dekorasi hari raya': ['pohon natal', 'lampion', 'dekorasi natal'],
  'Biaya pernikahan': [
    'sewa gedung',
    'wedding organizer',
    'biaya nikah',
    'kua',
  ],
  'Lamaran & seserahan': ['lamaran', 'seserahan', 'mahar'],
  'Syukuran & selamatan': ['syukuran', 'selamatan', 'tumpeng'],
  'Aqiqah & khitanan': ['aqiqah', 'akikah', 'khitan', 'khitanan', 'sunatan'],
  'Pesta ulang tahun': ['pesta ulang tahun', 'kue ultah'],
  'Tahlilan & pemakaman': ['tahlilan', 'pemakaman', 'yasinan'],
  'Haji & umrah': [
    'umrah',
    'umroh',
    'setoran haji',
    'manasik',
    'pelunasan haji',
  ],
  'Persembahan & perpuluhan': ['persembahan', 'perpuluhan', 'kolekte'],
  'Upakara & sesajen': ['upakara', 'sesajen', 'canang', 'punia'],
  'Perlengkapan ibadah': ['sajadah', 'tasbih', 'alkitab', 'al quran', 'dupa'],
  'Perlengkapan kerja': ['perlengkapan kerja', 'seragam kerja'],
  'Perjalanan dinas': ['perjalanan dinas', 'dinas luar'],
  'Coworking & rapat': ['coworking', 'sewa ruang rapat'],
  'Iuran profesi': ['iuran profesi', 'iuran idi', 'iuran serikat'],
  'Cari kerja': ['lamaran kerja', 'tes kerja'],
  'Bikin & perpanjang SIM': ['perpanjang sim', 'bikin sim', 'buat sim'],
  'Paspor & visa': ['paspor', 'visa'],
  'KTP, KK & akta': ['ktp', 'akta kelahiran', 'kartu keluarga'],
  'SKCK & surat keterangan': ['skck', 'surat keterangan', 'surat sehat'],
  'Notaris & legalisir': ['notaris', 'legalisir', 'ppat'],
  'Sewa rumah & kamar': ['terima sewa', 'uang sewa kos', 'sewa masuk'],
  'Sewa barang & kendaraan': ['sewa barang'],
  'Bansos & BLT': ['bansos', 'blt', 'pkh'],
  'Subsidi upah': ['bsu', 'subsidi upah'],
  'Klaim asuransi': ['klaim asuransi', 'cair asuransi'],
  'Pencairan JHT': ['cair jht', 'pencairan jht', 'cair bpjs'],
  'Refund belanja': ['refund', 'uang kembali'],
  'Restitusi pajak': ['restitusi'],
  // v1.18: kategori kebutuhan harian yang lebih rinci
  'Biaya transfer': [
    'fee transfer',
    'biaya transfer',
    'biaya tf',
    'fee tf',
    'ongkos transfer',
    'admin transfer',
  ],
  'Biaya admin bulanan': ['biaya admin', 'admin bank', 'admin bulanan'],
  'Tarik tunai': ['tarik tunai', 'biaya tarik'],
  'Biaya top up': ['biaya top up', 'admin top up', 'fee top up'],
  'Bunga & denda': ['denda', 'bunga pinjaman', 'telat bayar'],
  'Meterai': ['meterai', 'materai'],
  'Servis sepeda': ['servis sepeda', 'service sepeda', 'bengkel sepeda'],
  'Beli sepeda': ['beli sepeda', 'sepeda baru'],
  'Part & aksesoris sepeda': ['ban sepeda', 'rantai sepeda', 'helm sepeda'],
  'Langganan AI': [
    'langganan ai',
    'chatgpt',
    'claude',
    'gemini',
    'copilot',
    'midjourney',
    'perplexity',
  ],
  'Streaming film': [
    'netflix',
    'disney',
    'vidio',
    'prime video',
    'wetv',
    'viu',
    'youtube premium',
  ],
  'Streaming musik': ['spotify', 'joox', 'apple music', 'youtube music'],
  'Penyimpanan cloud': ['google one', 'icloud', 'dropbox', 'cloud storage'],
  'Langganan aplikasi': [
    'langganan app',
    'langganan aplikasi',
    'premium app',
    'canva',
  ],
  'Langganan berita': ['koran', 'majalah', 'langganan berita'],
  'Langganan gym': ['gym', 'fitness', 'fitnes', 'langganan gym', 'member gym'],
  'Sewa lapangan': ['futsal', 'badminton', 'lapangan', 'padel', 'mini soccer'],
  'Renang': ['renang', 'kolam renang'],
  'WiFi rumah': [
    'wifi',
    'langganan wifi',
    'indihome',
    'biznet',
    'first media',
    'myrepublic',
    'iconnet',
  ],
  'Paket data': ['kuota', 'paket data', 'paket internet'],
  'Pulsa': ['pulsa'],
  'Potong rambut': [
    'potong rambut',
    'cukur rambut',
    'barbershop',
    'pangkas',
    'salon',
  ],
  'Sabun mandi': ['sabun mandi', 'body wash', 'sabun batang'],
  'Sampo': ['sampo', 'shampo', 'shampoo', 'kondisioner'],
  'Sikat gigi': ['sikat gigi'],
  'Pasta gigi': ['odol', 'pasta gigi', 'pepsodent'],
  'Sabun muka': ['sabun muka', 'facial wash', 'cuci muka'],
  'Deodoran': ['deodoran', 'deodorant', 'rexona'],
  'Parfum': ['parfum', 'minyak wangi', 'cologne'],
  'Skincare': ['skincare', 'serum', 'sunscreen', 'pelembap', 'toner'],
  'Kosmetik': ['kosmetik', 'lipstik', 'bedak', 'makeup'],
  'Alat cukur': ['silet', 'pisau cukur', 'alat cukur'],
  'Laundry': ['laundry', 'londri', 'binatu', 'cuci baju', 'dry clean'],
  'Sabun cuci piring': ['sabun cuci piring', 'sunlight', 'sabun piring'],
  'Sabun cuci': ['sabun cuci', 'deterjen', 'detergen', 'rinso', 'soklin'],
  'Pewangi & pembersih': [
    'pewangi',
    'pelembut',
    'molto',
    'pembersih lantai',
    'pel',
  ],
  'Tisu': ['tisu', 'tissue'],
  'Alat kebersihan': ['sapu', 'kain pel', 'ember', 'sikat wc'],
  'Vape & liquid': ['vape', 'liquid', 'pod', 'coil'],
  'Korek': ['korek'],
  'Beras': ['beras'],
  'Sayur & buah': ['sayur', 'buah', 'pisang', 'apel', 'jeruk'],
  'Daging, ikan & telur': ['daging', 'ikan', 'telur', 'ayam potong'],
  'Roti & kue': ['roti', 'kue', 'donat', 'cake'],
  'Pesan antar': ['gofood', 'grabfood', 'shopeefood', 'pesan antar'],
  'Kopi sachet & bubuk': [
    'kopi sachet',
    'kopi bubuk',
    'kopi kapal api',
    'nescafe',
  ],
  'Kopi kafe': [
    'kopi',
    'coffee',
    'latte',
    'starbucks',
    'kopi kenangan',
    'janji jiwa',
  ],
  'Teh & susu': ['teh tarik', 'teh celup', 'susu segar', 'boba', 'thai tea'],
  'Tiket masuk & wisata': [
    'tiket masuk',
    'karcis masuk',
    'wisata',
    'kebun binatang',
    'museum',
    'waterpark',
  ],
  'Bioskop': ['bioskop', 'nonton', 'xxi', 'cgv'],
  'Konser & acara': ['konser', 'festival', 'tiket acara'],
  'Karaoke': ['karaoke'],
  'Tiket bus & kereta': ['tiket kereta', 'tiket bus', 'kai'],
  'Taksi': ['taksi', 'taxi', 'bluebird'],
  'Token listrik': ['token', 'token listrik'],
  'Listrik pascabayar': ['tagihan listrik', 'pln pascabayar'],
  'Iuran sampah & keamanan': ['sampah', 'satpam', 'keamanan', 'ronda'],
  'Perbaikan rumah': ['tukang', 'cat tembok', 'bocor'],
  'Lampu & listrik': ['lampu', 'kabel', 'stop kontak'],
  'Ganti oli': ['oli', 'ganti oli'],
  'Peralatan rumah tangga': ['panci', 'piring', 'gelas', 'ember'],
  'Gadget & aksesoris': ['charger', 'casing', 'earphone', 'powerbank'],
  'Dokter gigi': ['dokter gigi', 'tambal gigi', 'scaling'],
  'Kacamata': ['kacamata', 'lensa'],
  'Rumah sakit': ['rumah sakit', 'opname', 'rawat inap'],
  'Baju & celana': ['baju', 'celana', 'kaos', 'kemeja', 'jaket'],
  'Sepatu & sandal': ['sepatu', 'sandal'],
  'Tas & aksesoris': ['tas', 'dompet kulit'],
  'Jahit & permak': ['jahit', 'permak', 'vermak'],
  'Popok': ['popok', 'pampers', 'diaper'],
  'Susu anak': ['susu formula', 'susu anak'],
  'Mainan': ['mainan'],
  'Makanan hewan': ['makanan kucing', 'whiskas', 'pakan', 'makanan anjing'],
  'Dokter hewan': ['dokter hewan'],
  'Hotel & penginapan': ['hotel', 'penginapan', 'villa', 'airbnb'],
  'Tiket perjalanan': ['tiket pesawat', 'traveloka', 'tiket.com'],
  'Oleh-oleh': ['oleh-oleh', 'oleh oleh'],
  'Top up game': ['top up game', 'diamond ml', 'uc pubg', 'voucher game'],
  'Kado': ['kado'],
  'Traktir': ['traktir'],
  'Zakat': ['zakat'],
  'Infak & sedekah': ['infak', 'sedekah', 'kotak amal'],
  'Kurban': ['kurban', 'qurban'],
  'Paylater': ['paylater', 'spaylater', 'kredivo', 'akulaku'],
  'PBB': ['pbb'],
  // subkategori lama
  'Air galon': ['galon', 'isi ulang air', 'aqua galon', 'le minerale galon'],
  'Nasi & lauk': [
    'nasi',
    'lauk',
    'warteg',
    'padang',
    'bakso',
    'soto',
    'sate',
    'mie ayam',
    'pecel',
    'gado',
  ],
  'Minuman & es': ['es', 'jus', 'minum', 'es teh'],
  'Jajan & camilan': [
    'jajan',
    'camilan',
    'snack',
    'gorengan',
    'cilok',
    'martabak',
    'seblak',
  ],
  'Bahan masak': ['pasar', 'gula', 'tepung'],
  'Bensin': ['bensin', 'pertalite', 'pertamax', 'solar', 'spbu'],
  'Parkir': ['parkir', 'karcis parkir', 'karcis'],
  'Tol': ['tol', 'e-toll', 'etoll'],
  'Ojek online': ['gojek', 'grab', 'ojek', 'ojol', 'maxim', 'gocar'],
  'Angkutan umum': [
    'krl',
    'kereta',
    'bus',
    'angkot',
    'transjakarta',
    'mrt',
    'lrt',
  ],
  'Servis': ['servis', 'service', 'bengkel'],
  'Ganti part': ['ban', 'aki', 'kampas', 'sparepart', 'rantai', 'busi'],
  'Pajak kendaraan': [
    'stnk',
    'samsat',
    'pajak motor',
    'pajak mobil',
    'ganti plat',
  ],
  'Cuci': ['cuci motor', 'cuci mobil', 'steam'],
  'Sewa kos/kontrakan': ['kos', 'kost', 'kontrakan', 'sewa'],
  'Gas LPG': ['gas', 'lpg', 'elpiji', 'beli gas', 'tabung gas'],
  'PDAM': ['pdam'],
  'BPJS': ['bpjs'],
  'Iuran RT': ['iuran', 'iuran rt'],
  'SPP/UKT': ['spp', 'ukt'],
  'Uang semester': ['semester'],
  'Buku & ATK': ['buku', 'atk', 'pulpen', 'pensil'],
  'Kursus': ['kursus', 'les', 'bimbel'],
  'Fotokopi & print': ['fotokopi', 'fotocopy', 'print', 'jilid'],
  'Obat': ['obat', 'apotek'],
  'Dokter': ['dokter', 'klinik', 'puskesmas', 'rumah sakit'],
  'Vitamin': ['vitamin', 'suplemen'],
  'Online shop': ['shopee', 'tokopedia', 'lazada', 'tiktok shop'],
  'Kebutuhan harian': ['indomaret', 'alfamart', 'sabun', 'minimarket'],
  'Kondangan': ['kondangan', 'nikahan', 'resepsi'],
  'Arisan': ['arisan'],
  'Sumbangan': ['sumbangan', 'donasi'],
};

/// Kata yang pasti pengeluaran walau memuat kata pendapatan (mis. "fee transfer").
const _expenseHints = [
  'fee transfer',
  'fee bank',
  'fee tf',
  'fee top up',
  'dipotong bank',
  'potongan bank',
  'biaya',
  'admin bank',
  'beli ',
  'bayar ',
  // Gaji dan THR yang diberikan ke orang lain.
  'gaji art ',
  'gaji pembantu',
  'gaji sopir',
  'bagi thr',
  'kasih thr',
  'thr keponakan',
  'thr ponakan',
  'thr buat',
  'thr untuk',
];

/// Kata kunci pencarian untuk kategori bernama [name] (kategori utama atau
/// subkategori bawaan), huruf kecil. Kosong bila tidak dikenal.
List<String> categoryKeywords(String name) {
  final n = name.trim().toLowerCase();
  for (final m in [_subKeywords, _keywords]) {
    for (final e in m.entries) {
      if (e.key.toLowerCase() == n) return e.value;
    }
  }
  return const [];
}

const _incomeHints = [
  'gaji',
  'bonus',
  'thr',
  'komisi',
  'terima',
  'dapat',
  'masuk',
  'lembur',
  'dividen',
  'jual',
  'royalti',
  'penjualan',
  'freelance',
  'fee',
  'insentif',
  'salary',
];

/// Kata pendapatan pendek yang juga ada di dalam kata lain ("coffee", "three").
const _wholeHints = {'fee', 'thr'};

final _wordRe = <String, RegExp>{};

/// [w] muncul di [text] sebagai awal kata; [whole] = harus kata utuh.
/// Pola disimpan karena fungsi ini jalan di setiap ketikan dan setiap baris
/// impor, untuk ratusan kata kunci.
bool _hasWord(String text, String w, {bool whole = true}) =>
    text.contains(w) &&
    (_wordRe[whole ? w : '$w*'] ??= RegExp(
      '(?<![a-z0-9])${RegExp.escape(w)}${whole ? '(?![a-z0-9])' : ''}',
    )).hasMatch(text);

/// Nama kategori disebut di [text], boleh berakhiran "nya" ("kopinya").
/// "Tol" tidak cocok dengan "botol", "Air" tidak cocok dengan "airbnb".
bool _hasName(String text, String name) =>
    text.contains(name) &&
    (_wordRe['$name+'] ??= RegExp(
      '(?<![a-z0-9])${RegExp.escape(name)}(?:nya)?(?![a-z0-9])',
    )).hasMatch(text);

final _thousands = RegExp(r'[.,](?=\d{3}\b)');

/// "1,250 juta" berarti 1,25 juta: koma satu-satunya di depan juta atau
/// miliar adalah desimal, sebanyak apa pun angka di belakangnya.
bool commaIsDecimal(String num, String unit) =>
    RegExp(r'^\d{1,3},\d+$').hasMatch(num) &&
    RegExp(r'^(?:jt|juta|m|mlr|miliar|milyar)$').hasMatch(unit.toLowerCase());

int _toAmount(String num, String? unit) {
  final n =
      (commaIsDecimal(num, unit ?? '') ? num : num.replaceAll(_thousands, ''))
          .replaceAll(',', '.');
  final v = double.tryParse(n) ?? 0;
  final mult = switch (unit?.toLowerCase()) {
    'rb' || 'ribu' || 'k' => 1000,
    'jt' || 'juta' => 1000000,
    // "M" berarti miliar, sama seperti tampilan nominal ringkas di aplikasi.
    'm' || 'mlr' || 'miliar' || 'milyar' => 1000000000,
    _ => 1,
  };
  return (v * mult).round();
}

/// Memecah satu pesan berisi beberapa transaksi ("makan 25rb, parkir 2rb",
/// "kopi 18rb dan roti 10rb", atau per baris) lalu mengurai tiap bagiannya.
/// Koma desimal ("1,5jt") tidak ikut memecah.
List<QuickParse> parseQuickMany(String text, List<Category> categories) {
  final out = <QuickParse>[];
  var carry = ''; // potongan tanpa angka digabung ke potongan berikutnya
  for (final part in text.split(
    RegExp(r'\n|;|,(?!\d)|\s+(?:dan|lalu|terus)\s+', caseSensitive: false),
  )) {
    final whole = carry.isEmpty ? part : '$carry ${part.trim()}';
    if (!RegExp(r'\d').hasMatch(part)) {
      carry = whole.trim();
      continue;
    }
    carry = '';
    if (parseQuick(whole, categories) case final p?) out.add(p);
  }
  // Potongan terakhir tanpa angka ("kopi 18rb, sama teman") melengkapi catatan
  // terakhir, bukan hilang.
  if (carry.isNotEmpty && out.isNotEmpty) {
    final p = out.removeLast();
    out.add(
      QuickParse(
        kind: p.kind,
        amount: p.amount,
        categoryId: p.categoryId,
        memo: p.memo.isEmpty ? carry : '${p.memo}, $carry',
      ),
    );
  }
  return out;
}

int _unitOf(RegExpMatch m) => _toAmount('1', m.group(2));

/// Nominal yang disebut bertingkat: "1jt 500rb" atau "1 juta 500 ribu".
/// [i] = letak angka utama di [ms]; hasilnya jumlah dan akhir teksnya.
(int, int) _stacked(String raw, List<RegExpMatch> ms, int i) {
  var sum = _toAmount(ms[i].group(1)!, ms[i].group(2));
  var end = ms[i].end;
  for (var k = i; k + 1 < ms.length; k++) {
    final a = ms[k], b = ms[k + 1];
    if (a.group(2) == null || b.group(2) == null) break;
    if (raw.substring(a.end, b.start).trim().isNotEmpty) break;
    final v = _toAmount(b.group(1)!, b.group(2));
    // "500rb 200rb" adalah dua angka, bukan satu nominal bertingkat.
    if (_unitOf(b) >= _unitOf(a) || v >= _unitOf(a)) break;
    sum += v;
    end = b.end;
  }
  return (sum, end);
}

/// Mengurai teks seperti "makan siang 25rb", "gaji 8jt", "+150000 jual buku".
QuickParse? parseQuick(String text, List<Category> categories) {
  final raw = text.trim();
  if (raw.isEmpty) return null;
  // Pilih angka yang paling mungkin nominal: yang bersatuan (rb/jt) dulu,
  // lalu yang terbesar. "makan 25rb 2 orang" = 25.000, bukan 2.
  final ms = _amountRe.allMatches(raw).toList();
  if (ms.isEmpty) return null;
  int score(RegExpMatch x) => _toAmount(x.group(1)!, x.group(2));
  final m = ms.reduce((a, b) {
    final au = a.group(2) != null, bu = b.group(2) != null;
    if (au != bu) return bu ? b : a;
    return score(b) >= score(a) ? b : a;
  });
  final (amount, end) = _stacked(raw, ms, ms.indexOf(m));
  if (amount <= 0) return null;
  final words = (raw.substring(0, m.start) + raw.substring(end))
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final lower = raw.toLowerCase();
  var kind =
      raw.startsWith('+') ||
          (_incomeHints.any(
                (w) => _wholeHints.contains(w)
                    ? _hasWord(lower, w)
                    : lower.contains(w),
              ) &&
              !_expenseHints.any('$lower '.contains))
      ? TxKind.income
      : TxKind.expense;
  if (raw.startsWith('-')) kind = TxKind.expense;
  // Tanda +/- yang tertinggal ("jual buku +150000") bukan bagian catatan.
  final memo = words
      .replaceFirst(RegExp(r'^[+-]\s*'), '')
      .replaceAll(RegExp(r'(^|\s)[+-](?=\s|$)'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  String? pick(TxKind k) {
    final cs = categories.where((c) => c.kind == k && !c.deleted).toList()
      ..sort((a, b) => b.name.length.compareTo(a.name.length));
    // 1) nama kategori muncul di teks
    final nameHit = cs
        .where(
          (c) => c.name.length > 2 && _hasName(lower, c.name.toLowerCase()),
        )
        .firstOrNull;
    // 2) kata kunci subkategori
    Category? subHit;
    var words = 0;
    for (final e in _subKeywords.entries) {
      // Kata kunci terpanjang yang cocok (paling spesifik), mis. "langganan wifi".
      final w = e.value
          .where((w) => _hasWord(lower, w))
          .fold<String?>(
            null,
            (a, b) => a == null || b.length > a.length ? b : a,
          );
      if (w == null) continue;
      final c = cs
          .where(
            (c) =>
                c.parentId != null &&
                c.name.toLowerCase() == e.key.toLowerCase(),
          )
          .firstOrNull;
      // Kata kunci berkata lebih banyak menang ("vaksin kucing" atas "vaksin");
      // bila sama, yang lebih dulu di tabel.
      final n = w.split(' ').length;
      if (c != null && n > words) {
        subHit = c;
        words = n;
      }
    }
    if (subHit != null &&
        (nameHit == null || subHit.parentId == nameHit.id || words > 1)) {
      return subHit.id;
    }
    if (nameHit != null) return nameHit.id;
    // 3) kata kunci kategori utama
    for (final e in _keywords.entries) {
      if (e.value.any((w) => _hasWord(lower, w, whole: false))) {
        final c = cs
            .where((c) => c.name.toLowerCase() == e.key.toLowerCase())
            .firstOrNull;
        if (c != null) return c.id;
      }
    }
    return null;
  }

  var cat = pick(kind);
  if (cat == null && kind == TxKind.expense) {
    final alt = pick(TxKind.income);
    if (alt != null) {
      kind = TxKind.income;
      cat = alt;
    }
  } else if (cat == null && !raw.startsWith('+')) {
    // Tebakan "pendapatan" dari kata seperti "masuk" ("tiket masuk"), tapi
    // yang cocok justru kategori pengeluaran.
    final alt = pick(TxKind.expense);
    if (alt != null) {
      kind = TxKind.expense;
      cat = alt;
    }
  }
  return QuickParse(kind: kind, amount: amount, categoryId: cat, memo: memo);
}

// ---------------------------------------------------------------- kekayaan bersih

/// Kekayaan bersih di akhir setiap bulan, [months] bulan terakhir (termasuk bulan ini).
List<(DateTime, int)> netWorthHistory(
  List<Account> accounts,
  List<Txn> txns,
  DateTime now, {
  int months = 12,
  List<Investment> investments = const [],
  List<Debt> debts = const [],
  List<OwnedAsset> assets = const [],
}) {
  // Satu kali lewat semua transaksi: tiap transaksi masuk ke bulan pertama
  // yang akhirnya tidak mendahului transaksi itu, lalu dijumlah kumulatif.
  final starts = <DateTime>[], ends = <DateTime>[];
  // Catatan nanti malam sudah termasuk hari ini, sama seperti saldo di Dompet.
  final tonight = DateTime(now.year, now.month, now.day + 1);
  for (var i = months - 1; i >= 0; i--) {
    starts.add(DateTime(now.year, now.month - i, 1));
    ends.add(
      i == 0
          ? now
          : DateTime(
              now.year,
              now.month - i + 1,
              1,
            ).subtract(const Duration(milliseconds: 1)),
    );
  }
  final ids = {for (final a in accounts) a.id};
  final delta = List.filled(months, 0);
  for (final t in txns) {
    if (t.deleted) continue;
    var d = 0;
    if (ids.contains(t.accountId)) {
      d += t.kind == TxKind.income ? t.amount : -t.amount;
    }
    if (t.kind == TxKind.transfer && ids.contains(t.toAccountId)) {
      d += t.amount;
    }
    if (d == 0) continue;
    // Bulan pertama dengan akhir >= waktu transaksi (pencarian biner).
    var lo = 0, hi = months;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (mid == months - 1
          ? !t.occurredAt.isBefore(tonight)
          : t.occurredAt.isAfter(ends[mid])) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo < months) delta[lo] += d;
  }
  var total = accounts.fold(0, (s, a) => s + a.initialBalance);
  final held = portfolioHistory(investments, now, months: months);
  return [
    for (var i = 0; i < months; i++)
      (
        starts[i],
        (total += delta[i]) +
            held[i].$2 +
            belongings(assets, ends[i]) +
            debts.fold(0, (a, d) {
              final left = debtLeftAt(d, ends[i], now: now);
              return d.kind == DebtKind.lend ? a + left : a - left;
            }),
      ),
  ];
}

// ---------------------------------------------------------------- hari tanpa belanja

class NoSpend {
  NoSpend(this.streak, this.daysThisMonth, this.days, {this.empty = false});

  /// Belum ada catatan sama sekali, jadi belum ada yang bisa disimpulkan.
  final bool empty;
  final int streak; // hari berturut-turut sampai kemarin/hari ini
  final int daysThisMonth;
  final Set<int> days; // tanggal tanpa belanja bulan ini (sampai hari ini)
}

NoSpend noSpend(Iterable<Txn> txns, DateTime now) {
  final spent = <DateTime>{};
  DateTime? first;
  for (final t in txns) {
    if (t.deleted) continue;
    if (first == null || t.occurredAt.isBefore(first)) first = t.occurredAt;
    if (t.kind == TxKind.expense && t.personal) spent.add(dayOf(t.occurredAt));
  }
  final today = DateTime(now.year, now.month, now.day);
  var streak = 0;
  // Hari ini dihitung bila belum ada belanja; kalau ada, streak = 0.
  // DateTime(y, m, d - 1), bukan subtract(24 jam): tetap tengah malam saat DST.
  for (var d = today; ; d = DateTime(d.year, d.month, d.day - 1)) {
    if (first == null ||
        d.isBefore(DateTime(first.year, first.month, first.day))) {
      break;
    }
    if (spent.contains(d)) break;
    streak++;
    if (streak > 3650) break;
  }
  final days = <int>{};
  for (var day = 1; day <= now.day; day++) {
    final d = DateTime(now.year, now.month, day);
    // Hari sebelum catatan pertama tidak diketahui, jadi tidak dihitung.
    if (first == null ||
        d.isBefore(DateTime(first.year, first.month, first.day))) {
      continue;
    }
    if (!spent.contains(d)) days.add(day);
  }
  return NoSpend(streak, days.length, days, empty: first == null);
}

// ---------------------------------------------------------------- zakat maal

class Zakat {
  Zakat(this.wealth, this.nisab, this.due);
  final int wealth;
  final int nisab;
  final int due; // 0 bila di bawah nisab
  bool get obligatory => nisab > 0 && wealth >= nisab;
}

/// Utang yang boleh mengurangi harta zakat pada [now]: yang jatuh tempo dalam
/// setahun, termasuk yang sudah lewat dan yang tidak bertanggal. Cicilan panjang
/// seperti KPR hanya bagian setahun ke depan, bukan seluruh sisanya.
int zakatDebts(Iterable<Debt> debts, DateTime now) {
  final year = addMonths(dayOf(now), 12);
  var sum = 0;
  for (final d in debts) {
    if (d.deleted || d.settled || d.kind != DebtKind.owe) continue;
    if (d.isInstallment) {
      for (final x in installmentsLeft(d)) {
        if (dayOf(x.date).isAfter(year)) break;
        sum += x.pay;
      }
    } else if (d.due == null || !dayOf(d.due!).isAfter(year)) {
      sum += d.remaining;
    }
  }
  return sum;
}

/// Zakat maal 2,5% dari harta bersih bila mencapai nisab 85 gram emas.
Zakat zakatMaal({
  required int assets,
  int debts = 0,
  required int goldPricePerGram,
}) {
  final wealth = assets - debts < 0 ? 0 : assets - debts;
  final nisab = goldPricePerGram * 85;
  final due = nisab > 0 && wealth >= nisab ? (wealth * 0.025).round() : 0;
  return Zakat(wealth, nisab, due);
}

/// Ketetapan BAZNAS untuk 2026: nisab zakat penghasilan per bulan dan zakat
/// fitrah per jiwa. Hanya isian awal, pengguna bisa menggantinya.
const nisabPenghasilan2026 = 7640144;
const zakatFitrah2026 = 50000;

/// Zakat penghasilan 2,5% bila penghasilan sebulan mencapai nisab.
int zakatIncome(int income, int nisab) =>
    nisab > 0 && income >= nisab ? (income * 0.025).round() : 0;

// ---------------------------------------------------------------- kartu kredit & paylater

class CreditInfo {
  CreditInfo({
    required this.used,
    required this.limit,
    this.nextStatement,
    this.nextDue,
  });
  final int used;
  final int limit;
  final DateTime? nextStatement;
  final DateTime? nextDue;
  int get available => (limit - used).clamp(0, limit);
  double get ratio => limit <= 0 ? 0 : used / limit;
}

DateTime _nextDay(DateTime today, int day) {
  DateTime at(int y, int m) {
    final last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, day > last ? last : day);
  }

  final thisMonth = at(today.year, today.month);
  return thisMonth.isBefore(today)
      ? at(today.year, today.month + 1)
      : thisMonth;
}

/// [balance] = saldo yang sudah dihitung; tanpa itu dijumlah dari [txns].
CreditInfo creditInfo(
  Account a,
  Iterable<Txn> txns,
  DateTime now, {
  int? balance,
}) {
  final bal = balance ?? accountBalance(a, txns);
  final today = DateTime(now.year, now.month, now.day);
  return CreditInfo(
    used: bal < 0 ? -bal : 0,
    limit: a.creditLimit,
    nextStatement: a.statementDay > 0 ? _nextDay(today, a.statementDay) : null,
    nextDue: a.dueDay > 0 ? _nextDay(today, a.dueDay) : null,
  );
}

/// Tagihan kartu kredit atau paylater yang belum dibayar.
class CardBill {
  const CardBill(this.account, this.due, this.amount);
  final Account account;
  final DateTime due;
  final int amount;
}

/// Tagihan cetakan lalu yang sudah lewat tempo sebelum [next] dan belum
/// dibayar sama sekali. Yang sudah dibayar sebagian sisanya masuk tagihan
/// berikutnya, seperti di kartu aslinya. Saldo awal tidak dihitung karena
/// tanggalnya tidak diketahui.
CardBill? _lateBill(
  Account a,
  Iterable<Txn> txns,
  DateTime next,
  DateTime today,
) {
  if (a.statementDay <= 0) return null;
  DateTime at(DateTime m, int day) {
    final last = DateTime(m.year, m.month + 1, 0).day;
    return DateTime(m.year, m.month, day > last ? last : day);
  }

  final due = at(DateTime(next.year, next.month - 1), a.dueDay);
  if (!due.isBefore(today)) return null;
  var printed = at(due, a.statementDay);
  if (!printed.isBefore(due)) {
    printed = at(DateTime(due.year, due.month - 1), a.statementDay);
  }
  var charged = 0, owed = -a.initialBalance;
  for (final t in txns) {
    if (t.deleted) continue;
    final day = dayOf(t.occurredAt);
    if (day.isAfter(today)) continue;
    final paid =
        t.accountId == a.id && t.kind == TxKind.income ||
        t.kind == TxKind.transfer && t.toAccountId == a.id;
    if (paid) {
      if (day.isAfter(printed)) return null;
      owed -= t.amount;
    } else if (t.accountId == a.id && !day.isAfter(printed)) {
      owed += t.amount;
      charged += t.amount;
    }
  }
  final amount = min(owed, charged);
  return amount > 0 ? CardBill(a, due, amount) : null;
}

/// Tagihan kartu yang jatuh tempo berikutnya. Bila tanggal cetaknya diisi,
/// yang ditagih adalah pemakaian sampai cetak terakhir dikurangi pembayaran
/// sesudahnya; belanja setelah cetak masuk tagihan bulan depan. Yang sudah
/// lunas tidak ikut.
List<CardBill> cardBills(
  Iterable<Account> accounts,
  Iterable<Txn> txns,
  DateTime now,
) {
  final today = dayOf(now);
  final out = <CardBill>[];
  for (final a in accounts) {
    if (a.deleted || a.type != AccountType.liability || a.dueDay <= 0) continue;
    final due = _nextDay(today, a.dueDay);
    final late = _lateBill(a, txns, due, today);
    if (late != null) out.add(late);
    // Cetak terakhir sebelum jatuh tempo itu.
    DateTime? printed;
    if (a.statementDay > 0) {
      for (var i = 0; i < 2 && printed == null; i++) {
        final last = DateTime(due.year, due.month - i + 1, 0).day;
        final d = DateTime(
          due.year,
          due.month - i,
          a.statementDay > last ? last : a.statementDay,
        );
        if (d.isBefore(due)) printed = d;
      }
    }
    // Belum dicetak: pemakaian sampai sekarang.
    final until = printed == null || printed.isAfter(today) ? today : printed;
    var owed = -a.initialBalance;
    for (final t in txns) {
      if (t.deleted) continue;
      final day = dayOf(t.occurredAt);
      if (day.isAfter(today)) continue;
      final later = day.isAfter(until);
      if (t.accountId == a.id) {
        if (t.kind == TxKind.income) {
          owed -= t.amount;
        } else if (!later) {
          owed += t.amount;
        }
      }
      if (t.kind == TxKind.transfer && t.toAccountId == a.id) owed -= t.amount;
    }
    // Yang menunggak sudah ditagih sendiri.
    owed -= late?.amount ?? 0;
    if (owed > 0) out.add(CardBill(a, due, owed));
  }
  return out..sort((a, b) => a.due.compareTo(b.due));
}

// ---------------------------------------------------------------- impor CSV

final _quoted = RegExp('"[^"]*"');

/// Baris impor yang belum tercatat: hari, jenis, nominal, dompet, dan
/// catatannya berbeda dari semua yang ada di [have]. Dua belanja kembar di
/// berkas hanya dianggap sudah ada bila yang tercatat juga dua.
List<Txn> notRecorded(List<Txn> incoming, Iterable<Txn> have) {
  Object key(Txn t, [int? part]) => (
    dayOf(t.occurredAt),
    t.kind,
    part ?? t.amount,
    t.accountId,
    t.memo.trim().toLowerCase(),
  );
  final want = {for (final t in incoming) key(t)};
  final left = <Object, int>{};
  for (final t in have) {
    if (t.deleted) continue;
    final k = key(t);
    if (want.contains(k)) left[k] = (left[k] ?? 0) + 1;
    // Hasil ekspor menulis catatan yang dibagi per kategori.
    for (final x in t.splits) {
      final p = key(t, x.amount);
      if (want.contains(p)) left[p] = (left[p] ?? 0) + 1;
    }
  }
  return incoming.where((t) {
    final k = key(t);
    final n = left[k] ?? 0;
    if (n > 0) left[k] = n - 1;
    return n == 0;
  }).toList();
}

/// Memecah CSV (koma, titik koma, atau tab). Sel berkutip boleh memuat pemisah
/// dan baris baru, seperti hasil ekspor aplikasi ini sendiri.
List<List<String>> parseCsv(String text) {
  final lines = text
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n');
  // Mutasi bank sering diawali beberapa baris nama dan nomor rekening, jadi
  // pemisah kolom dipilih dari banyak baris, bukan baris pertama saja.
  final some = lines.where((l) => l.trim().isNotEmpty).take(40).toList();
  int score(String sep) {
    final n = [
      for (final l in some) sep.allMatches(l.replaceAll(_quoted, '')).length,
    ];
    return n.fold(0, (s, x) => s + x);
  }

  final sep = [';', '\t', ','].reduce((a, b) => score(b) > score(a) ? b : a);
  // Kutip yang tidak ditutup jangan sampai menelan sisa berkas: baca per baris.
  return _csvRows(lines.join('\n'), sep) ??
      [for (final l in lines) ...?_csvRows(l, sep, strict: false)];
}

/// Membuang tanda petik pengaman rumus yang ditambahkan `csvEscape`.
String _unguard(String s) =>
    RegExp(r"^'[=+\-@]").hasMatch(s) ? s.substring(1) : s;

/// Null bila [strict] dan ada tanda kutip yang tidak ditutup.
List<List<String>>? _csvRows(String text, String sep, {bool strict = true}) {
  final rows = <List<String>>[];
  var cells = <String>[];
  final buf = StringBuffer();
  var q = false, blank = true;
  void endRow() {
    cells.add(_unguard(buf.toString().trim()));
    buf.clear();
    if (!blank) rows.add(cells);
    cells = [];
    blank = true;
  }

  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (ch == '\n' && !q) {
      endRow();
      continue;
    }
    if (blank && ch.trim().isNotEmpty) blank = false;
    if (ch == '"') {
      if (q && i + 1 < text.length && text[i + 1] == '"') {
        buf.write('"');
        i++;
      } else {
        q = !q;
      }
    } else if (ch == sep && !q) {
      cells.add(_unguard(buf.toString().trim()));
      buf.clear();
    } else {
      buf.write(ch);
    }
  }
  if (q && strict) return null;
  endRow();
  return rows;
}

/// Tanggal yang benar-benar ada, atau null (31/02 jangan bergeser ke Maret).
DateTime? _realDate(int y, int m, int d) {
  final t = DateTime(y, m, d);
  return t.month == m && t.day == d ? t : null;
}

/// Tanggal dari format umum mutasi bank: 2026-12-05, 2026/12/05, 20261205,
/// 05/12/2026, 05-12-26, 05 Des 2026, 05-Des-26. Tanpa tahun ("28/12") dibaca
/// sebagai tanggal terakhir yang sudah lewat menurut [now].
DateTime? parseLooseDate(String s, {DateTime? now}) {
  s = s.trim();
  final iso =
      RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?!\d)').firstMatch(s) ??
      RegExp(r'^(20\d{2})(\d{2})(\d{2})(?!\d)').firstMatch(s);
  if (iso != null) {
    return _realDate(
      int.parse(iso[1]!),
      int.parse(iso[2]!),
      int.parse(iso[3]!),
    );
  }
  // Tidak diikuti angka lagi, supaya nominal "12.100" bukan 12 Oktober.
  final dmy = RegExp(
    r'^(\d{1,2})[/.-](\d{1,2})(?:[/.-](\d{4}|\d{2}))?(?!\d|[.]\d)',
  ).firstMatch(s);
  if (dmy != null) {
    final today = now ?? DateTime.now();
    var y = dmy[3] == null ? today.year : int.parse(dmy[3]!);
    if (y < 100) y += 2000;
    final d = int.parse(dmy[1]!), m = int.parse(dmy[2]!);
    // "12/25/2026" hanya masuk akal sebagai bulan/tanggal (gaya Amerika).
    DateTime? at(int y) =>
        m > 12 && d <= 12 ? _realDate(y, d, m) : _realDate(y, m, d);
    final res = at(y);
    // Mutasi Desember yang diimpor di bulan Januari milik tahun lalu.
    return dmy[3] == null &&
            res != null &&
            res.isAfter(today.add(const Duration(days: 7)))
        ? at(y - 1)
        : res;
  }
  const bulan = [
    'jan',
    'feb',
    'mar',
    'apr',
    'mei',
    'jun',
    'jul',
    'agu',
    'sep',
    'okt',
    'nov',
    'des',
  ];
  const month = [
    'jan',
    'feb',
    'mar',
    'apr',
    'may',
    'jun',
    'jul',
    'aug',
    'sep',
    'oct',
    'nov',
    'dec',
  ];
  final txt = RegExp(
    r"^(\d{1,2})[\s/.-]+([A-Za-z]{3})[A-Za-z]{0,6}[\s/.,'-]+(\d{4}|\d{2})(?!\d)",
  ).firstMatch(s);
  if (txt != null) {
    final k = txt[2]!.toLowerCase();
    var mi = bulan.indexOf(k);
    if (mi < 0) mi = month.indexOf(k);
    if (k == 'agt' || k == 'ags') mi = 7;
    if (mi >= 0) {
      final y = int.parse(txt[3]!);
      return _realDate(y < 100 ? 2000 + y : y, mi + 1, int.parse(txt[1]!));
    }
  }
  return null;
}

/// Nominal dari teks mutasi: "1.250.000", "-25,000.00", "25000 DB", "(15.000)".
int? parseLooseAmount(String s) {
  var t = s.trim().replaceAll(RegExp('[\u2212\u2012\u2013]'), '-');
  if (t.isEmpty) return null;
  final neg =
      // "-25.000", "Rp -25.000", dan "25.000-" (bukan "25.000,-").
      RegExp(r'^([A-Za-z]{1,3}\.?\s*)?-').hasMatch(t) ||
      RegExp(r'\d\s*-$').hasMatch(t) ||
      RegExp(r'\([^)]*\d[^)]*\)$').hasMatch(t) ||
      // "25000 DB" maupun "25000DB".
      RegExp(r'(?<![A-Za-z])(DB|D|DR)\b', caseSensitive: false).hasMatch(t);
  t = t.replaceAll(RegExp(r'[^0-9.,]'), '');
  if (t.isEmpty) return null;
  // Desimal 1-2 digit di akhir (",00", ".00", atau ".5") dibuang.
  t = t.replaceFirst(RegExp(r'[.,]\d{1,2}$'), '');
  t = t.replaceAll(RegExp(r'[.,]'), '');
  final v = int.tryParse(t);
  if (v == null) return null;
  return neg ? -v : v;
}
