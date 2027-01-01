/// Panduan fitur dan glosarium: apa fungsi tiap fitur, cara memakainya, dan
/// arti istilah yang dipakai di aplikasi. Nama fitur sama dengan namanya di
/// Semua fitur, supaya panduan dan tombolnya selalu cocok.
library;

class GuideEntry {
  const GuideEntry(
    this.name,
    this.group,
    this.what, {
    this.steps = const [],
    this.tip,
    this.where,
    this.titles = const [],
  });

  /// Nama fitur, sama dengan di Semua fitur.
  final String name;

  /// Kelompok: Catat, Rencanakan, Lihat hasilnya, Harta dan kewajiban, atau
  /// Dasar aplikasi.
  final String group;

  /// Fungsinya, satu atau dua kalimat.
  final String what;

  /// Cara memakainya, satu langkah per baris.
  final List<String> steps;

  /// Saran singkat, bila ada.
  final String? tip;

  /// Letaknya, untuk yang tidak ada di Semua fitur.
  final String? where;

  /// Judul lembar lain yang juga membuka panduan ini.
  final List<String> titles;
}

class GlossaryTerm {
  const GlossaryTerm(this.term, this.meaning);
  final String term, meaning;
}

const guideGroups = [
  'Dasar aplikasi',
  'Catat',
  'Rencanakan',
  'Lihat hasilnya',
  'Harta dan kewajiban',
];

const featureGuide = <GuideEntry>[
  // ------------------------------------------------------------ dasar
  GuideEntry(
    'Beranda',
    'Dasar aplikasi',
    'Ringkasan hari ini: saldo, uang yang aman dipakai per hari sampai akhir '
        'bulan, belanja 7 hari terakhir, dan catatan terbaru.',
    where: 'Tab pertama di bawah layar',
    steps: [
      'Ketuk tombol + untuk mencatat pengeluaran, pemasukan, atau transfer.',
      'Ketuk ikon mata di atas untuk menyembunyikan jumlah saat ada orang lain.',
      'Atur kartu yang tampil lewat Pengaturan > Tampilan > Atur Beranda.',
    ],
  ),
  GuideEntry(
    'Catat transaksi',
    'Dasar aplikasi',
    'Tempat mencatat satu pengeluaran, pemasukan, atau transfer lengkap dengan '
        'kategori, dompet, tanggal, catatan, dan foto struk.',
    where: 'Tombol + di Beranda',
    titles: ['Ubah transaksi'],
    steps: [
      'Pilih jenisnya: Keluar, Masuk, atau Transfer.',
      'Ketik jumlah. Boleh dihitung langsung, mis. 25000+12000.',
      'Pilih kategori dan dompet, lalu Simpan.',
      'Simpan & catat lagi mengosongkan jumlah tapi mempertahankan kategori dan dompet.',
    ],
    tip: 'Satu belanja untuk beberapa kategori bisa dibagi lewat Bagi transaksi.',
  ),
  GuideEntry(
    'Statistik',
    'Dasar aplikasi',
    'Grafik pengeluaran dan pemasukan per kategori, per minggu, bulan, atau tahun.',
    where: 'Tab kedua di bawah layar',
    steps: [
      'Geser periode di atas untuk melihat bulan lain.',
      'Ketuk satu kategori untuk melihat catatannya.',
    ],
  ),
  GuideEntry(
    'Rencana',
    'Dasar aplikasi',
    'Anggaran, target tabungan, tagihan, dan utang di satu halaman.',
    where: 'Tab ketiga di bawah layar',
  ),
  GuideEntry(
    'Dompet',
    'Dasar aplikasi',
    'Semua tempat uangmu: tunai, rekening bank, e-wallet, kartu kredit, dan '
        'e-money, masing-masing dengan saldonya.',
    where: 'Tab keempat di bawah layar',
    titles: ['Dompet baru', 'Ubah dompet'],
    steps: [
      'Tambah dompet dan isi saldonya sekarang.',
      'Kantong membagi satu dompet untuk beberapa keperluan tanpa mengubah saldonya.',
      'Cocokkan saldo bila angka di aplikasi berbeda dengan di bank.',
    ],
  ),
  GuideEntry(
    'Pengaturan',
    'Dasar aplikasi',
    'Tampilan, kategori, buku, kunci aplikasi, cadangan, sinkronisasi, dan '
        'semua pilihan lain. Ada kotak cari di atasnya.',
    where: 'Tab terakhir di bawah layar',
  ),
  GuideEntry(
    'Kategori',
    'Dasar aplikasi',
    'Pengelompokan catatan, mis. Makanan atau Transportasi, dengan subkategori '
        'di dalamnya.',
    where: 'Pengaturan > Kelola > Kategori',
    titles: ['Kategori baru', 'Ubah kategori'],
    steps: [
      'Tambah, ubah nama, ikon, dan warna kategori.',
      'Seret untuk mengurutkan.',
      'Kategori yang masih dipakai tidak bisa dihapus sebelum catatannya dipindahkan.',
    ],
  ),
  GuideEntry(
    'Buku',
    'Dasar aplikasi',
    'Memisahkan catatan untuk keperluan berbeda, mis. pribadi, usaha, atau '
        'keluarga. Tiap buku punya catatan dan anggarannya sendiri.',
    where: 'Pengaturan > Kelola > Buku',
    tip:
        'Buku bisa dikunci dengan PIN di Ubah buku. Catatannya baru tampil '
        'setelah bukunya dibuka, dan terkunci lagi saat aplikasi terkunci.',
    titles: ['Buku baru', 'Ubah buku'],
  ),
  GuideEntry(
    'Sinkronisasi',
    'Dasar aplikasi',
    'Menyamakan catatan di beberapa perangkat lewat server. Isinya dienkripsi '
        'dengan kata sandi sinkronmu sebelum dikirim.',
    where: 'Pengaturan > Kelola > Sinkronisasi',
    steps: [
      'Masuk dengan email, lalu buat kata sandi sinkron.',
      'Simpan kode pemulihan di tempat aman, untuk berjaga bila lupa kata sandi.',
      'Hemat kuota membuat sinkron otomatis hanya jalan lewat Wi-Fi.',
    ],
  ),
  GuideEntry(
    'Bot Telegram',
    'Dasar aplikasi',
    'Mencatat lewat chat Telegram, cek saldo, dan menerima pengingat tagihan, '
        'anggaran, ringkasan harian, mingguan, dan laporan bulanan.',
    where: 'Pengaturan > Kelola > Bot Telegram',
    steps: [
      'Nyalakan Sinkronisasi dulu.',
      'Ketuk Buat kode, lalu kirim /start KODE ke bot.',
      'Ketik seperti biasa, mis. makan siang 25rb, atau kirim foto struk.',
      'Nyalakan Ringkasan untuk bot supaya /saldo dan /bulanini bisa dipakai.',
    ],
  ),
  GuideEntry(
    'Notifikasi bank',
    'Dasar aplikasi',
    'Di Android, Celengin membaca notifikasi dari aplikasi bank dan e-wallet, '
        'lalu menyiapkan catatannya untuk kamu setujui.',
    where: 'Pengaturan > Kelola > Notifikasi bank',
    titles: ['Catat dari notifikasi bank'],
    steps: [
      'Beri izin membaca notifikasi.',
      'Periksa calon catatan yang muncul, lalu simpan atau abaikan.',
    ],
    tip: 'Kode OTP dan PIN tidak pernah disimpan.',
  ),
  GuideEntry(
    'Cadangan',
    'Dasar aplikasi',
    'Salinan semua data ke berkas atau Google Drive, supaya bisa dipulihkan '
        'bila HP hilang atau rusak.',
    where: 'Pengaturan > Data',
    titles: ['Cadangan Google Drive', 'Pulihkan cadangan'],
    steps: [
      'Cadangan otomatis menyimpan salinan tiap hari di perangkat.',
      'Hubungkan Google Drive supaya salinannya juga ada di luar HP.',
      'Pulihkan cadangan dari berkas atau Drive kapan saja.',
    ],
  ),
  GuideEntry(
    'Kunci aplikasi',
    'Dasar aplikasi',
    'PIN atau sidik jari sebelum Celengin terbuka, dan kunci lagi setelah '
        'aplikasi ditinggal.',
    where: 'Pengaturan > Periode & keamanan > Kunci PIN',
  ),
  GuideEntry(
    'Tempat sampah',
    'Dasar aplikasi',
    'Catatan yang dihapus masih disimpan beberapa waktu dan bisa dipulihkan.',
    where: 'Pengaturan > Kelola > Tempat sampah',
  ),
  GuideEntry(
    'Mode sederhana',
    'Dasar aplikasi',
    'Menyembunyikan fitur lanjutan supaya tampilan lebih ringkas.',
    where: 'Pengaturan > Tampilan > Mode sederhana',
  ),
  GuideEntry(
    'Mode usaha',
    'Dasar aplikasi',
    'Buku khusus usaha dengan nota penjualan, stok, kasir, pelanggan, dan laba, '
        'terpisah dari keuangan pribadi.',
    where: 'Pengaturan > Alat > Mode usaha',
  ),
  // ------------------------------------------------------------ catat
  GuideEntry(
    'Catat cepat',
    'Catat',
    'Mencatat dengan mengetik seperti chat. Beberapa catatan bisa sekaligus.',
    steps: [
      'Ketik mis. kopi 18rb, parkir 2rb, lalu Enter.',
      'Satuan: rb = ribu, jt = juta. Awali dengan + untuk pemasukan.',
      'Periksa hasilnya, lalu simpan.',
    ],
  ),
  GuideEntry(
    'Scan struk',
    'Catat',
    'Memotret struk belanja. Total, toko, tanggal dan jam, barang, pajak, '
        'potongan, dan cara bayarnya dibaca otomatis di perangkat.',
    steps: [
      'Potret struk dengan terang dan tegak.',
      'Cocokkan ringkasan Terbaca dari struk dengan kertasnya.',
      'Periksa total dan barangnya, betulkan bila perlu.',
      'Simpan. Fotonya ikut menempel di catatan.',
    ],
    tip:
        'Struk panjang bisa difoto dua kali lewat tombol Foto bagian '
        'berikutnya. Dompet dipilih sendiri bila cara bayarnya cocok, '
        'mis. Debit BCA ke rekening BCA. Tanpa struk, pilih Scan kode QRIS '
        'toko supaya nama tokonya terisi.',
  ),
  GuideEntry(
    'Catat suara',
    'Catat',
    'Mencatat dengan bicara, beberapa sekaligus.',
    steps: [
      'Ketuk mikrofon, lalu sebut mis. "makan siang dua puluh lima ribu".',
      'Periksa hasilnya, lalu simpan.',
    ],
  ),
  GuideEntry(
    'Transfer',
    'Catat',
    'Memindahkan uang antar dompet, mis. tarik tunai atau isi e-wallet. Tidak '
        'dihitung sebagai pengeluaran.',
    steps: [
      'Pilih dompet asal dan tujuan.',
      'Isi biaya admin bila ada; biayanya dicatat sebagai pengeluaran.',
    ],
  ),
  GuideEntry(
    'Patungan',
    'Catat',
    'Membagi tagihan bersama, mis. makan ramai-ramai, dan mencatat uang yang '
        'kamu talangi.',
    steps: [
      'Isi total dan siapa saja yang ikut.',
      'Bagi rata atau sesuai pesanan masing-masing.',
      'Kirim rinciannya ke teman, lalu tandai yang sudah membayar.',
    ],
  ),
  GuideEntry(
    'Daftar belanja',
    'Catat',
    'Daftar barang yang mau dibeli. Centang di toko, lalu catat sekali jadi.',
    steps: [
      'Ketik barang, mis. beras 5 kg 75rb, telur, sabun.',
      'Centang saat barangnya diambil.',
      'Selesai belanja mencatat semua yang dicentang sebagai satu pengeluaran.',
    ],
    tip: 'Harga terakhir tiap barang diingat untuk belanja berikutnya.',
  ),
  GuideEntry(
    'Kas bersama',
    'Catat',
    'Kas RT, kelas, masjid, atau komunitas, terpisah dari uangmu sendiri.',
    steps: [
      'Buat kas dan isi iurannya.',
      'Catat setoran anggota dan pengeluaran kas.',
      'Bagikan laporannya ke grup.',
    ],
  ),
  GuideEntry(
    'Buku bersama',
    'Catat',
    'Satu buku dipakai bersama keluarga atau pasangan. Catatan anggota muncul '
        'dalam beberapa detik.',
    titles: ['Gabung buku bersama'],
    steps: [
      'Nyalakan Sinkronisasi dulu.',
      'Pilih buku, lalu bagikan dan kirim kode undangannya.',
      'Anggota lain memasukkan kodenya di Gabung buku bersama.',
    ],
    tip: 'Isinya tetap dienkripsi; server tidak bisa membacanya.',
  ),
  GuideEntry(
    'Impor mutasi',
    'Catat',
    'Memasukkan mutasi rekening dari e-statement PDF, Excel, CSV, atau teks '
        'yang disalin dari aplikasi bank.',
    titles: ['Impor mutasi bank', 'Impor CSV'],
    steps: [
      'Pilih berkas mutasi dan dompetnya.',
      'Periksa baris yang terbaca. Yang sudah tercatat ditandai supaya tidak dobel.',
      'Simpan yang dipilih.',
    ],
  ),
  GuideEntry(
    'Cocokkan saldo',
    'Catat',
    'Menyamakan saldo dompet di aplikasi dengan saldo aslinya di bank, '
        'e-wallet, atau uang yang dihitung.',
    steps: [
      'Pilih dompet, lalu isi saldo aslinya.',
      'Lihat catatan yang mungkin jadi penyebab selisih.',
      'Betulkan catatannya, atau catat selisihnya sebagai penyesuaian.',
    ],
  ),
  GuideEntry(
    'Aturan otomatis',
    'Catat',
    'Kata di catatan menentukan kategori, dompet, dan tag secara otomatis, mis. '
        '"indomaret" selalu jadi Belanja.',
    steps: [
      'Buat aturan: kata kunci, lalu kategori atau dompetnya.',
      'Aturan berlaku saat mencatat, impor, dan notifikasi bank.',
    ],
  ),
  // ------------------------------------------------------------ rencana
  GuideEntry(
    'Bagi gaji',
    'Rencanakan',
    'Menentukan jatah tiap pos begitu gaji masuk, mis. 50/30/20 untuk '
        'kebutuhan, keinginan, dan tabungan.',
    steps: [
      'Pilih pembagian yang cocok, atau atur persennya sendiri.',
      'Anggaran untuk tiap pos dibuat dari pembagian itu.',
    ],
  ),
  GuideEntry(
    'Gaji dicicil',
    'Rencanakan',
    'Memantau gaji yang dibayar bertahap: yang sudah masuk dan sisanya.',
    steps: [
      'Isi jumlah gaji dan bulannya.',
      'Tiap cicilan masuk dicatat sebagai pemasukan yang tertaut ke gaji itu.',
    ],
  ),
  GuideEntry(
    'Target',
    'Rencanakan',
    'Mengumpulkan dana untuk tujuan penting, mis. dana darurat, umroh, atau '
        'rumah, lengkap dengan tenggat dan foto impian.',
    titles: ['Target tabungan', 'Target baru', 'Ubah target'],
    steps: [
      'Isi nama, jumlah target, dan tenggat.',
      'Setor dari dompet kapan saja. Uangnya tetap di dompet itu, hanya ditandai.',
      'Pilih Sisihkan otomatis saat gajian supaya sekian persen gaji langsung disetor.',
    ],
  ),
  GuideEntry(
    '52 minggu',
    'Rencanakan',
    'Tantangan nabung 52 minggu: tiap minggu menyisihkan jumlah yang naik '
        'sedikit demi sedikit, dicentang di papan 52 kotak.',
    titles: ['Nabung 52 minggu'],
  ),
  GuideEntry(
    'Anggaran',
    'Rencanakan',
    'Batas belanja per kategori tiap bulan atau minggu. Kamu diberi tahu saat '
        'hampir habis.',
    titles: ['Anggaran baru', 'Ubah anggaran', 'Anggaran dari kebiasaan'],
    steps: [
      'Pilih kategori dan batasnya.',
      'Nyalakan Bergulir supaya sisa bulan ini ditambahkan ke bulan depan.',
      'Anggaran dari kebiasaan mengusulkan batas dari belanja beberapa bulan terakhir.',
    ],
  ),
  GuideEntry(
    'Keinginan',
    'Rencanakan',
    'Daftar barang yang ingin dibeli. Tahan dulu beberapa hari sebelum '
        'memutuskan, supaya tidak beli karena terburu-buru.',
    titles: ['Daftar keinginan', 'Keinginan baru', 'Ubah keinginan'],
  ),
  GuideEntry(
    'Tagihan',
    'Rencanakan',
    'Tagihan dan langganan rutin, mis. listrik, internet, sewa, atau streaming. '
        'Dicatat otomatis saat jatuh tempo, dengan pengingat sebelumnya.',
    titles: ['Tagihan & langganan', 'Aturan berulang baru'],
    steps: [
      'Isi nama, jumlah, dompet, dan jadwalnya.',
      'Gaji bulanan juga bisa dibuat berulang.',
    ],
  ),
  GuideEntry(
    'Acara',
    'Rencanakan',
    'Rencana biaya acara besar seperti nikah, mudik, atau syukuran, dengan pos '
        'biaya dan yang sudah dibayar.',
    titles: ['Rencana acara', 'Acara baru', 'Ubah acara'],
  ),
  GuideEntry(
    'Arisan',
    'Rencanakan',
    'Mencatat arisan: iuran tiap putaran, siapa yang sudah bayar, kocok '
        'pemenang, dan giliran.',
    titles: ['Arisan baru', 'Ubah arisan'],
  ),
  GuideEntry(
    'Simulasi cicilan',
    'Rencanakan',
    'Menghitung cicilan KPR, motor, HP, paylater, atau pinjaman bank, termasuk '
        'total bunga yang dibayar.',
  ),
  GuideEntry(
    'Masa depan',
    'Rencanakan',
    'Menghitung dana sekolah anak, pensiun, atau hasil nabung rutin, dengan '
        'memperhitungkan inflasi.',
    titles: ['Simulasi masa depan'],
  ),
  GuideEntry(
    'Bebas finansial',
    'Rencanakan',
    'Menghitung dana yang cukup untuk hidup dari hasilnya saja, berapa yang '
        'sudah terkumpul, dan kapan tercapai dengan tabunganmu sekarang.',
    steps: [
      'Periksa pengeluaran per bulan; sudah terisi dari rata-rata catatanmu.',
      'Atur bagian yang diambil per tahun (lazimnya 4%) dan hasil investasi.',
      'Tekan Jadikan target untuk mulai mengumpulkannya.',
    ],
    tip: 'Dana 4% berarti 25 kali pengeluaran setahun.',
  ),
  GuideEntry(
    'Mampu cicil',
    'Rencanakan',
    'Batas aman cicilan baru sebelum mengambil KPR, kredit motor, atau '
        'paylater, dan pinjaman paling besar yang masih aman.',
    steps: [
      'Pemasukan dan cicilan yang sudah berjalan terisi dari catatanmu.',
      'Isi bunga dan lama cicilan dari penawaran kreditnya.',
    ],
    tip: 'Patokannya semua cicilan tidak lebih dari 30% pemasukan.',
  ),
  GuideEntry(
    'Bagi bonus & THR',
    'Rencanakan',
    'Saran pembagian bonus, THR, atau uang tambahan: utang berbunga, dana '
        'darurat, target, tabungan, dan sedikit untuk dinikmati.',
    steps: [
      'Isi jumlah uangnya.',
      'Nyalakan zakat atau sedekah 2,5% bila ingin disisihkan lebih dulu.',
    ],
  ),
  GuideEntry(
    'Perjalanan',
    'Rencanakan',
    'Anggaran liburan atau mudik dengan tanggalnya sendiri: terpakai, sisa, '
        'aman per hari, dan kategori terbesarnya.',
    steps: [
      'Tekan Perjalanan baru, isi nama, tanggal, dan anggarannya.',
      'Catat belanja seperti biasa selama perjalanan.',
    ],
    tip:
        'Beri tanda seperti #bali di catatan bila hanya sebagian belanja yang '
        'ingin dihitung.',
  ),
  GuideEntry(
    'Bertahan tanpa gaji',
    'Rencanakan',
    'Berapa bulan uangmu cukup bila berhenti kerja atau pindah kota, dengan '
        'biaya hidup yang bisa diubah dan pemasukan lain bila ada.',
    steps: [
      'Uang, biaya hidup, dan cicilan sudah terisi dari catatanmu.',
      'Isi perubahan biaya hidup, mis. -30 untuk kota yang lebih murah.',
      'Isi pemasukan lain, mis. dari usaha, bila ada.',
    ],
    tip: 'Patokan umum: 6 bulan kebutuhan sebelum berhenti kerja.',
  ),
  GuideEntry(
    'Tabel cicilan',
    'Rencanakan',
    'Rincian pokok, bunga, dan sisa pinjaman tiap bulan untuk KPR atau kredit, '
        'dan hitungan bila dilunasi lebih cepat.',
    steps: [
      'Isi pokok, bunga, dan lama cicilan, lalu pilih anuitas atau flat.',
      'Isi bayar lebih tiap bulan untuk melihat berapa bulan dan bunga yang '
          'dihemat.',
    ],
  ),
  GuideEntry(
    'Dana tagihan tahunan',
    'Rencanakan',
    'Tagihan yang jarang tapi besar, seperti pajak kendaraan atau asuransi, '
        'dibagi jadi tabungan per bulan.',
    tip: 'Yang dihitung adalah tagihan berulang tiap 3 bulan atau lebih.',
  ),
  // ------------------------------------------------------------ hasil
  GuideEntry(
    'Cek kesehatan',
    'Lihat hasilnya',
    'Skor keuangan dari catatanmu sendiri: dana darurat, tabungan, cicilan, '
        'dan kebiasaan belanja, dengan saran perbaikan.',
    titles: ['Cek kesehatan keuangan'],
  ),
  GuideEntry(
    'Peringatan belanja',
    'Lihat hasilnya',
    'Menunjukkan jenis belanja yang terlalu tinggi dibanding pemasukan, belanja '
        'yang melonjak dari kebiasaan, anggaran yang kemungkinan habis sebelum '
        'waktunya, dan barang dari struk yang harganya naik.',
    steps: [
      'Ketuk satu jenis belanja untuk mengubah batasnya.',
      'Ketuk barang yang naik harga untuk melihat catatannya.',
    ],
  ),
  GuideEntry(
    'Level belanja',
    'Lihat hasilnya',
    'Julukan hemat atau boros tiap bulan, dilihat dari bagian pemasukan yang '
        'terpakai.',
  ),
  GuideEntry(
    'Struk bulanan',
    'Lihat hasilnya',
    'Belanja sebulan disusun seperti struk kasir, bisa disimpan atau dibagikan '
        'sebagai gambar.',
  ),
  GuideEntry(
    'Cerita mingguan',
    'Lihat hasilnya',
    'Cerita singkat tentang keuanganmu minggu ini, diceritakan oleh Cipi.',
  ),
  GuideEntry(
    'Kilas balik',
    'Lihat hasilnya',
    'Cerita keuanganmu dalam setahun: angka dan kebiasaan yang menarik, bisa '
        'dibagikan sebagai gambar.',
  ),
  GuideEntry(
    'Bandingkan bulan',
    'Lihat hasilnya',
    'Membandingkan dua bulan: kategori mana yang naik dan mana yang turun.',
  ),
  GuideEntry(
    'Perkiraan',
    'Lihat hasilnya',
    'Perkiraan saldo beberapa minggu ke depan dari gaji, tagihan, cicilan, dan '
        'rata-rata belanja harian. Bisa dicoba: bagaimana kalau membeli sesuatu.',
    titles: ['Perkiraan saldo'],
  ),
  GuideEntry(
    'Bocor halus',
    'Lihat hasilnya',
    'Belanja kecil yang sering, seperti kopi atau jajan, dijumlah setahun dan '
        'dihitung hasilnya bila ditabung 10 tahun.',
    tip:
        'Yang dihitung: di bawah Rp50.000 sekali bayar, paling sedikit 6 kali '
        'dalam 3 bulan.',
  ),
  GuideEntry(
    'Biaya hidup',
    'Lihat hasilnya',
    'Belanja per bulan 3 bulan terakhir dibanding bulan yang sama setahun lalu, '
        'per kategori, supaya terlihat mana yang paling naik.',
    tip: 'Ini perubahan belanjamu sendiri, bukan angka inflasi resmi.',
  ),
  GuideEntry(
    'Toko termurah',
    'Lihat hasilnya',
    'Dari struk yang pernah di-scan, toko mana yang paling murah untuk barang '
        'yang sama.',
    tip: 'Nama toko diambil dari catatan transaksinya.',
  ),
  GuideEntry(
    'Tonggak kekayaan',
    'Lihat hasilnya',
    'Kekayaan bersih yang naik setahap demi setahap, dari 1 juta sampai '
        'miliaran, dengan perkiraan kapan tonggak berikutnya tercapai.',
  ),
  GuideEntry(
    'Kalender arus kas',
    'Lihat hasilnya',
    'Lima minggu ke depan dalam bentuk kalender: hari gajian, tagihan, '
        'cicilan, dan perkiraan saldo di akhir tiap hari.',
    steps: [
      'Titik hijau berarti uang masuk, titik merah tagihan.',
      'Ketuk satu hari untuk melihat rinciannya.',
    ],
    tip: 'Hari berwarna merah berarti saldo diperkirakan kurang.',
  ),
  GuideEntry(
    'Aliran uang',
    'Lihat hasilnya',
    'Satu gambar dari sumber pemasukan ke tiap kategori belanja dan sisa, '
        'supaya terlihat ke mana uang pergi.',
  ),
  GuideEntry(
    'Kalender belanja',
    'Lihat hasilnya',
    'Setahun dalam kotak-kotak harian: makin gelap makin besar belanjanya, '
        'dan hari tanpa belanja terlihat kosong.',
  ),
  GuideEntry(
    'Peta kategori',
    'Lihat hasilnya',
    'Kategori belanja sebulan digambar sebagai kotak yang besarnya sesuai '
        'jumlahnya.',
    steps: ['Ketuk kotak untuk melihat subkategorinya.'],
  ),
  GuideEntry(
    'Cerita bulanan',
    'Lihat hasilnya',
    'Bulan lalu dalam beberapa slide seperti Story: total, kategori terbesar, '
        'hari paling boros, hari tanpa belanja, dan dibanding bulan sebelumnya.',
    steps: [
      'Geser untuk pindah slide.',
      'Tekan Bagikan untuk mengirim gambarnya.',
    ],
  ),
  GuideEntry(
    'Riwayat',
    'Lihat hasilnya',
    'Semua catatan, bisa dicari dan disaring menurut kategori, dompet, tanggal, '
        'dan jumlah.',
    steps: [
      'Cari dengan kata di catatan, nama kategori, dompet, jumlah, atau nama barang di struk.',
      'Tekan lama satu catatan untuk memilih beberapa sekaligus.',
    ],
  ),
  GuideEntry(
    'Penjaga catatan',
    'Lihat hasilnya',
    'Mencari yang tampak salah: catatan kembar, nol yang kurang atau lebih, '
        'belanja jauh di atas kebiasaan, dan catatan yang menunjuk dompet atau '
        'kategori yang sudah dihapus.',
    steps: [
      'Periksa tiap temuan.',
      'Betulkan, hapus yang kembar, atau tandai sudah benar.',
    ],
  ),
  GuideEntry(
    'Asisten',
    'Lihat hasilnya',
    'Tanya keuanganmu seperti chat, mis. "berapa kali beli kopi bulan ini?", '
        'atau beri perintah seperti "pindahkan semua gojek ke transportasi".',
    titles: ['Asisten AI'],
  ),
  GuideEntry(
    'Baju Cipi',
    'Lihat hasilnya',
    'Pakaian untuk Cipi, maskot Celengin. Terbuka satu per satu lewat lencana.',
  ),
  GuideEntry(
    'Tag',
    'Lihat hasilnya',
    'Label bebas di catatan, mis. #kantor atau #liburan, untuk melihat total '
        'di luar kategori.',
    titles: ['Tambah tag'],
    steps: ['Tulis #label di catatan transaksi.'],
  ),
  GuideEntry(
    'Laporan PDF',
    'Lihat hasilnya',
    'Laporan bulanan atau tahunan dalam PDF, siap dicetak atau dikirim.',
  ),
  GuideEntry(
    'Level kekayaan',
    'Lihat hasilnya',
    'Perkiraan posisi kekayaanmu dibanding orang dewasa lain di Indonesia, dari '
        'semua aset dikurangi utang.',
    tip: 'Ini perkiraan kasar, bukan desil resmi pemerintah.',
  ),
  // ------------------------------------------------------------ harta
  GuideEntry(
    'Aset & liabilitas',
    'Harta dan kewajiban',
    'Daftar harta seperti rumah, motor, HP, atau tanah beserta nilainya, dan '
        'utang, untuk menghitung kekayaan bersih.',
    titles: ['Aset baru', 'Ubah aset'],
  ),
  GuideEntry(
    'Investasi',
    'Harta dan kewajiban',
    'Emas, saham, reksa dana, deposito, kripto, SBN, dan lainnya: modal, nilai '
        'sekarang, dividen, dan untung rugi.',
    titles: ['Rekap investasi', 'Perbarui harga', 'Susunan target'],
    steps: [
      'Tambah investasi dan catat pembeliannya.',
      'Perbarui harga dari aplikasi investasimu.',
      'Susunan target membantu menyeimbangkan jenis aset.',
    ],
  ),
  GuideEntry(
    'Utang',
    'Harta dan kewajiban',
    'Utang dan piutang beserta cicilan dan jatuh temponya, dengan pengingat.',
    titles: ['Utang & piutang', 'Utang / piutang baru'],
  ),
  GuideEntry(
    'Rencana lunas',
    'Harta dan kewajiban',
    'Urutan melunasi beberapa utang dan kapan semuanya lunas, termasuk bunga '
        'kartu kredit.',
    titles: ['Rencana lunas utang'],
  ),
  GuideEntry(
    'Proteksi',
    'Harta dan kewajiban',
    'Daftar asuransi dan BPJS: premi, jatuh tempo, dan cek cepat apakah '
        'perlindungan kesehatan dan jiwanya sudah cukup.',
    steps: ['Tekan Tambah polis, isi premi, jangka bayar, dan jatuh temponya.'],
    tip: 'Premi tiga bulanan atau tahunan ikut masuk Dana tagihan tahunan.',
  ),
  GuideEntry(
    'Cicilan kartu',
    'Harta dan kewajiban',
    'Belanja kartu kredit atau paylater yang dicicil 0%: tagihan per bulan, '
        'sisa, dan bulan lunasnya.',
    steps: [
      'Tekan Tandai belanja yang dicicil, pilih belanjanya, lalu lama cicilan.',
      'Tekan lama satu cicilan untuk melepas tandanya.',
    ],
  ),
  GuideEntry(
    'Reimburse',
    'Harta dan kewajiban',
    'Biaya yang kamu bayar dulu dan akan diganti, mis. oleh kantor.',
    titles: ['Catat penggantian'],
    steps: [
      'Tandai pengeluaran sebagai reimburse dan siapa yang mengganti.',
      'Catat penggantiannya saat uang masuk.',
    ],
  ),
  GuideEntry(
    'Rekap SPT',
    'Harta dan kewajiban',
    'Harta, utang, dan perkiraan pajak untuk mengisi SPT Tahunan di Coretax.',
    titles: ['Rekap SPT Tahunan'],
  ),
  GuideEntry(
    'Sedekah',
    'Harta dan kewajiban',
    'Menghitung sedekah yang wajib dan yang sukarela dari pemasukanmu, dan '
        'yang sudah diberikan.',
    titles: ['Hitung sedekah'],
  ),
  GuideEntry(
    'Zakat',
    'Harta dan kewajiban',
    'Kalkulator zakat harta, penghasilan, dan fitrah, dengan nisab.',
    titles: ['Kalkulator zakat'],
  ),
  GuideEntry(
    'Usaha',
    'Harta dan kewajiban',
    'Keuangan usaha: nota penjualan, stok, kasir, pelanggan, piutang, dan laba.',
  ),
];

const glossary = <GlossaryTerm>[
  GlossaryTerm(
    'QRIS',
    'Kode QR pembayaran standar Bank Indonesia. Celengin membaca nama toko dan '
        'nominalnya untuk catatan, tanpa membayar apa pun.',
  ),
  GlossaryTerm(
    'Uang pertanggungan',
    'Jumlah yang dibayar asuransi bila terjadi risiko yang ditanggung, mis. '
        'meninggal atau sakit.',
  ),
  GlossaryTerm(
    'Aturan 4%',
    'Patokan bebas finansial: mengambil 4% dana per tahun untuk hidup, jadi '
        'dananya 25 kali pengeluaran setahun.',
  ),
  GlossaryTerm(
    'DSR (rasio cicilan)',
    'Bagian pemasukan yang habis untuk cicilan. Batas amannya sekitar 30%.',
  ),
  GlossaryTerm(
    'Aman per hari',
    'Uang yang bisa dipakai tiap hari sampai akhir periode tanpa mengganggu tagihan dan target.',
  ),
  GlossaryTerm(
    'Anggaran bergulir',
    'Anggaran yang sisanya ditambahkan ke periode berikutnya.',
  ),
  GlossaryTerm(
    'Aset',
    'Harta yang punya nilai, mis. rumah, motor, emas, atau saham.',
  ),
  GlossaryTerm(
    'Buku',
    'Kumpulan catatan yang terpisah, mis. pribadi dan usaha.',
  ),
  GlossaryTerm('Cadangan', 'Salinan semua data untuk dipulihkan bila perlu.'),
  GlossaryTerm(
    'Dana darurat',
    'Simpanan untuk keadaan mendesak, umumnya 3 sampai 6 kali pengeluaran sebulan.',
  ),
  GlossaryTerm(
    'Dompet',
    'Tempat uang: tunai, rekening bank, e-wallet, kartu kredit, atau e-money.',
  ),
  GlossaryTerm(
    'Enkripsi',
    'Mengunci data dengan kata sandi supaya tidak bisa dibaca orang lain.',
  ),
  GlossaryTerm('Inflasi', 'Kenaikan harga barang dari tahun ke tahun.'),
  GlossaryTerm(
    'Kantong',
    'Pembagian isi satu dompet untuk keperluan berbeda; saldo dompetnya tetap.',
  ),
  GlossaryTerm('Kategori', 'Kelompok catatan, mis. Makanan atau Gaji.'),
  GlossaryTerm(
    'Kekayaan bersih',
    'Semua aset dan saldo dikurangi semua utang.',
  ),
  GlossaryTerm('Liabilitas', 'Kewajiban atau utang yang harus dibayar.'),
  GlossaryTerm('Mutasi', 'Daftar uang masuk dan keluar di rekening bank.'),
  GlossaryTerm(
    'Nisab',
    'Batas harta minimal yang membuat zakat menjadi wajib.',
  ),
  GlossaryTerm('Piutang', 'Uang milikmu yang dipinjam orang lain.'),
  GlossaryTerm(
    'Reimburse',
    'Uang yang kamu keluarkan dulu dan nanti diganti orang lain atau kantor.',
  ),
  GlossaryTerm(
    'Saldo awal',
    'Isi dompet saat pertama kali dicatat di Celengin.',
  ),
  GlossaryTerm(
    'Sinkronisasi',
    'Menyamakan data di beberapa perangkat lewat server.',
  ),
  GlossaryTerm(
    'Subkategori',
    'Kategori di dalam kategori, mis. Kopi di dalam Makanan.',
  ),
  GlossaryTerm('Tag', 'Label bebas berawalan #, mis. #liburan.'),
  GlossaryTerm(
    'Target',
    'Jumlah uang yang ingin dikumpulkan untuk satu tujuan.',
  ),
  GlossaryTerm(
    'Transfer',
    'Perpindahan uang antar dompetmu sendiri; bukan pengeluaran atau pemasukan.',
  ),
];

/// Panduan untuk nama fitur atau judul lembar, tanpa membedakan huruf besar.
GuideEntry? guideFor(String nameOrTitle) {
  final k = nameOrTitle.trim().toLowerCase();
  for (final g in featureGuide) {
    if (g.name.toLowerCase() == k) return g;
  }
  for (final g in featureGuide) {
    if (g.titles.any((t) => t.toLowerCase() == k)) return g;
  }
  return null;
}

bool _has(String hay, String q) => q
    .toLowerCase()
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .every(hay.toLowerCase().contains);

/// Fitur yang cocok dengan [q] di nama, fungsi, atau langkahnya.
List<GuideEntry> searchGuide(String q) => [
  for (final g in featureGuide)
    if (_has(
      [
        g.name,
        g.group,
        g.what,
        ...g.steps,
        g.tip ?? '',
        g.where ?? '',
      ].join(' '),
      q,
    ))
      g,
];

/// Istilah yang cocok dengan [q], urut abjad.
List<GlossaryTerm> searchGlossary(String q) => [
  for (final t in glossary)
    if (_has('${t.term} ${t.meaning}', q)) t,
]..sort((a, b) => a.term.compareTo(b.term));
