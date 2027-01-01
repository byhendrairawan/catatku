# Catatan perubahan

Yang berubah bagi pengguna di setiap rilis, dari yang terbaru. Berkas unduhannya
ada di [GitHub Releases](https://github.com/byhendrairawan/catatku/releases).

Perubahan yang belum dirilis ditulis di bagian **Belum dirilis**. Saat menyiapkan
rilis, judulnya diganti menjadi nomor versi dan tanggalnya
(lihat [docs/rilis.md](docs/rilis.md)).

## Belum dirilis

## 2.1.0 (2027-01-01)

Celengin yang lebih pintar dan lebih pribadi.

- **Catat dari QRIS**: di pilihan scan ada Scan kode QRIS toko. Nama toko
  terisi, nominal juga bila QRIS-nya dinamis, dan kategorinya ditebak dari
  kebiasaanmu atau jenis usahanya. Tidak membayar apa pun.
- **Prediksi anggaran**: Peringatan belanja menunjukkan anggaran yang
  kemungkinan habis sebelum periodenya selesai, dari kecepatan belanjamu.
  Bulan yang tahun lalu lebih boros (Lebaran, akhir tahun) ikut
  diperhitungkan. Notifikasi dini dikirim saat anggaran sudah separuh
  terpakai dan diperkirakan tidak cukup.
- **Kategori dari kebiasaan**: scan struk dan QRIS kini memakai kategori yang
  biasa kamu pilih untuk toko itu, jadi tebakannya ikut belajar setiap kamu
  membetulkannya.
- **Jam pengingat otomatis**: pengingat harian bisa diatur sendiri ke satu jam
  setelah jam kamu biasa mencatat.
- **Perjalanan**: anggaran liburan atau mudik dengan tanggalnya sendiri, sisa
  dan aman per hari, serta kategori terbesarnya.
- **Proteksi**: daftar asuransi dan BPJS dengan premi dan jatuh tempo, cek
  cepat perlindungan kesehatan dan jiwa, dan premi tahunan ikut masuk Dana
  tagihan tahunan.
- **Kunci buku**: buku tertentu bisa dikunci dengan PIN. Catatannya tidak
  tampil di Semua buku sebelum dibuka, dan terkunci lagi saat aplikasi
  terkunci.
- **Widget baru**: Catat cepat (1x1, satu ketukan) dan Target & anggaran
  (kemajuan target dan sisa anggaran).

## 2.0.0 (2027-01-01)

Tampilan baru untuk melihat uangmu, dan Celengin yang terasa lebih hidup.

- **Kalender arus kas**: lima minggu ke depan sebagai kalender, dengan hari
  gajian, tagihan, cicilan, dan perkiraan saldo tiap hari. Hari yang saldonya
  diperkirakan kurang ditandai merah.
- **Aliran uang**: satu diagram dari sumber pemasukan ke tiap kategori belanja
  dan sisa, per bulan.
- **Kalender belanja**: setahun dalam kotak-kotak harian; makin gelap makin
  besar belanjanya, lengkap dengan jumlah hari tanpa belanja.
- **Peta kategori**: kotak yang besarnya sesuai belanja tiap kategori; ketuk
  untuk melihat subkategorinya.
- **Cerita bulanan**: bulan lalu dalam slide seperti Story (total, kategori
  terbesar, hari paling boros, hari tanpa belanja, tempat paling sering, dan
  dibanding bulan sebelumnya), tiap slide bisa dibagikan sebagai gambar.
- **Warna ikut wallpaper**: pilihan baru di Pengaturan › Tampilan untuk warna
  utama yang mengikuti wallpaper HP (Android 12 ke atas).
- **Getaran**: selain saat mengetik jumlah, HP kini bergetar halus saat
  menyimpan, menghapus, dan saat target tercapai. Bisa dimatikan di pengaturan
  yang sama.

## 1.99.0 (2027-01-01)

Enam alat rencana baru di Semua fitur.

- **Bertahan tanpa gaji**: berapa bulan uangmu cukup bila berhenti kerja atau
  pindah kota, dengan biaya hidup yang bisa dinaikkan atau diturunkan dan
  pemasukan lain bila ada.
- **Tabel cicilan**: pokok, bunga, dan sisa pinjaman tiap bulan (anuitas atau
  flat), dan berapa bulan serta bunga yang dihemat bila membayar lebih.
- **Dana tagihan tahunan**: tagihan tiap 3 bulan atau lebih dibagi jadi
  tabungan per bulan, dengan yang semestinya sudah terkumpul.
- **Cicilan kartu**: tandai belanja kartu kredit atau paylater yang dicicil
  0%, lalu lihat tagihan per bulan, sisa, dan bulan lunasnya.
- **Toko termurah**: dari struk yang pernah di-scan, toko mana yang paling
  murah untuk barang yang sama.
- **Tonggak kekayaan**: kekayaan bersih dari 1 juta sampai miliaran, kapan
  tiap tonggak tercapai, perkiraan tonggak berikutnya, dan perayaan saat
  tonggak baru terlewati.

## 1.98.0 (2027-01-01)

Lima alat keuangan baru di Semua fitur, dihitung dari catatanmu sendiri.

- **Bebas finansial**: dana yang cukup untuk hidup dari hasilnya (aturan 4%,
  25 kali pengeluaran setahun), yang sudah terkumpul, dan kapan tercapai dengan
  tabunganmu sekarang. Bisa langsung dijadikan target.
- **Mampu cicil**: batas aman cicilan baru sebelum mengambil KPR, kredit, atau
  paylater (semua cicilan paling banyak 30% pemasukan), lengkap dengan pinjaman
  paling besar untuk bunga dan lama cicilannya, anuitas atau flat.
- **Bagi bonus & THR**: saran pembagian uang tambahan: zakat atau sedekah 2,5%
  bila dipilih, sedikit untuk dinikmati, utang kartu dan paylater, dana darurat
  sampai 3 bulan, target, lalu tabungan atau investasi.
- **Bocor halus**: belanja kecil yang sering (di bawah Rp50.000, paling sedikit
  6 kali dalam 3 bulan) dijumlah setahun, dan hasilnya bila ditabung 10 tahun.
- **Biaya hidup**: belanja per bulan 3 bulan terakhir dibanding setahun lalu,
  per kategori, mana yang paling naik.
- Panduan dan glosarium ikut diperbarui, termasuk istilah Aturan 4% dan DSR.

## 1.97.0 (2027-01-01)

Scan struk yang lebih lengkap dan lebih cepat.

- Selain total, tanggal, dan toko, scan struk sekarang membaca **jam belanja**,
  **cara bayar** (QRIS, GoPay, OVO, DANA, ShopeePay, debit atau kartu kredit
  bank, tunai), **pajak dan layanan** (PPN, PB1, service), dan **potongan**
  ("Anda hemat", diskon).
- Jam di struk dipakai sebagai jam transaksi, dan dompetnya dipilih otomatis
  bila cara bayarnya cocok dengan satu dompet (mis. "Debit BCA" ke rekening BCA,
  "GoPay" ke dompet GoPay), selama dompetnya belum dipilih sendiri.
- Ringkasan **Terbaca dari struk** muncul di bawah jumlah, supaya mudah dicocokkan
  dengan kertasnya.
- **Struk panjang** bisa difoto dua kali: foto bagian berikutnya lewat ringkasan
  tadi, dan baris yang terfoto dua kali tidak dihitung ganda.
- Lebih cepat: foto dilampirkan sambil dibaca, pembaca tulisan di HP dipakai
  ulang untuk scan berikutnya, dan ada bilah kemajuan dengan langkahnya.
- Tips memfoto struk di pilihan kamera.

## 1.96.0 (2027-01-01)

- **Panduan & glosarium**: fungsi setiap fitur, letaknya, dan cara memakainya langkah demi langkah, plus arti istilah seperti kantong, anggaran bergulir, nisab, atau kekayaan bersih. Bisa dicari, dan tiap fitur punya tombol untuk langsung membukanya. Ada di Pengaturan > Kelola dan di Semua fitur.
- **Tombol Cara pakai** di judul lembar setiap fitur, membuka panduan fitur itu tanpa meninggalkan lembarnya.
- Pencarian di Semua fitur kini juga mencari di penjelasan fiturnya.

## 1.95.0 (2027-01-01)

- **Buku bersama langsung terbarui**: catatan anggota keluarga muncul dalam beberapa detik, tidak lagi menunggu sampai 2 menit. Yang dikirim server hanya tanda ada perubahan; isinya tetap terenkripsi.
- **Sisihkan otomatis saat gajian**: di lembar target tabungan, pilih 5 sampai 30%. Tiap mencatat gaji, bagiannya langsung dicatat sebagai setoran di dompet tempat gaji masuk, tidak melebihi sisa target, dan bisa dibatalkan dari pesan di bawah.
- **Harga barang naik**: Peringatan belanja kini menunjukkan barang dari struk yang harganya naik 10% atau lebih dibanding biasanya, misalnya beras atau minyak. Pencarian riwayat juga menemukan nama barang di struk.
- **Laporan bulanan dari bot Telegram**: ringkasan bulan lalu (keluar, masuk, selisih, pengeluaran terbesar) dikirim sekali di awal bulan bagi yang menyalakan laporan mingguan. Menu perintah bot kini memperbarui sendiri.
- **Notifikasi bank baru**: BPD Bali Mobile, JConnect Bank Jatim, superbank, LinkAja, dan AstraPay.
- **Hemat kuota**: pilihan di Sinkron supaya sinkron otomatis hanya lewat Wi-Fi. Tombol Sinkronkan sekarang tetap jalan di data seluler.
- **Penjaga catatan** kini juga menemukan catatan yang menunjuk dompet, kategori, atau buku yang sudah dihapus di perangkat lain, dan bisa memindahkannya tanpa mengubah jumlah atau tanggalnya. Catatan yang baru disimpan dan ternyata kembar bisa langsung dihapus dari pesannya.
- **Cadangan otomatis sebelum memasang pembaruan**, supaya data tetap bisa dipulihkan bila pemasangan terhenti.
- **Versi web lebih cepat dibuka**: layar pembuka tampil seketika, dan pembuat PDF baru dimuat saat dipakai, jadi unduhan pertama 10% lebih kecil. Logo bank kini WebP tanpa mengubah tampilannya.
- **Uji baru di setiap rilis**: cadangan dari v1.41, v1.61, dan v1.89 harus tetap bisa dipulihkan utuh, hitungan utama dengan 50.000 catatan harus tetap cepat, dan versi web harus tampil di Chrome.

## 1.94.0 (2026-12-31)

- **Profil baru**: kartu profil di Pengaturan dan lembar Profil saya kini berlatar warna tema dengan motif kawung, foto berbingkai, jumlah catatan, hari mencatat, rangkaian hari beruntun, dan pengingat ulang tahun sebulan sebelumnya. Nama dan umur ikut berubah selagi diisi. Jumlah catatannya tidak lagi ikut menghitung data contoh.
- **40 subkategori baru untuk sehari-hari**, ditambahkan tanpa mengubah kategori atau catatan lama: warteg, angkringan, martabak, susu & sereal, supermarket, tukang sayur keliling, plastik & kemasan, parkir langganan, isi angin ban, paket telepon, pulsa untuk keluarga, iuran PKK dan kampung, klinik & puskesmas, bidan & posyandu, obat warung, LKS & buku paket, kas kelas, kirim mertua, uang jajan pasangan, sedekah Jumat, kotak amal masjid, infak pembangunan masjid, uang duka, perpanjang STNK, dan pemasukan seperti jual produk digital, ngajar ngaji, jasa ketik, dari mertua, refund tiket, dan beasiswa prestasi. Catat cepat langsung mengenalinya ("warteg 15rb", "sedekah jumat 10rb", "pulsa ibu 50rb").
- **Sedekah**: santunan yatim & dhuafa, donasi kemanusiaan, donasi bencana, dan kotak amal kini dihitung sebagai sedekah.
- **Anggaran bergulir** yang dimatikan lalu dinyalakan lagi sebelum disimpan tidak lagi kehilangan sisa yang sudah dibawa.
- **Kategori kembar** yang digabung kini ikut memindahkan kategori barang dari struk.

## 1.93.0 (2026-12-31)

- **Versi web**: Celengin kini bisa dibuka dari browser di https://byhendrairawan.github.io/catatku/ dan sinkron lewat akun yang sama.
- **Bot Telegram**: pesan suara dan stiker kini dijawab, bukan didiamkan. Ada perintah baru /ubah untuk mengganti kiriman terakhir (mis. "/ubah kopi 20rb") dan /mingguini untuk ringkasan minggu berjalan.
- **Notifikasi bank** kini membaca nominal seperti "Rp50rb" dan "Rp1,5jt", jadi lebih banyak transaksi tercatat otomatis.
- **Catat cepat**: "motor 2jt 500" kini Rp2.500.000, sama dengan ucapan "2 juta 500", di aplikasi dan bot.
- **Sen** dibulatkan sama di semua jalur: catat cepat, impor CSV, struk, dan notifikasi bank. "Rp1.250,50" jadi Rp1.251.
- **Struk**: angka ukuran seperti "AQUA 600" tidak lagi dibaca sebagai harga satuan atau jumlah barang.
- **Rencana lunas utang** kini menghitung bunga kartu kredit 1,75% per bulan, jadi tanggal lunasnya realistis.
- **Anggaran bergulir** yang baru dibuat atau baru dinyalakan tidak lagi langsung membawa sisa bulan sebelumnya.
- **Nota usaha**: nota yang sudah dibayar lalu diubah jadi lebih kecil kini menunjukkan lebih bayar dan cara mencatat pengembaliannya.
- **Impor CSV** mengenali ekspor Money Manager (kolom "Period", "Income/Expense", "Subcategory", jenis "Exp.") selain Money Lover, Spendee, dan Wallet.
- **Cadangan Google Drive**: dua perangkat tidak lagi membuat dua folder cadangan, dan cadangan di folder kembar lama ikut terlihat dari semua perangkat.
- **Layar pembaruan** kini menampilkan apa yang baru sebelum memasang.
- **Lebih lancar**: laporan PDF disusun di latar belakang, sinkron pertama dan pulihkan mengurai data di latar belakang, pencarian Riwayat menunggu sejenak setelah berhenti mengetik, dan hitungan statistik memakai ulang rincian catatan.
- **Pengingat** dihitung per hari kalender, jadi tidak maju sehari di zona waktu yang memakai jam musim panas.

## 1.92.0 (2026-12-31)

- **Bot Telegram**: pesan yang dikirim ulang Telegram (saat bot lambat membalas) tidak lagi tercatat dua kali.
- **Buku bersama**: batas 20.000 catatan kini hanya menghitung catatan yang masih ada, bukan yang sudah dihapus atau dipindah.

## 1.91.0 (2026-12-31)

- **Nilai bersih dan skor kesehatan keuangan** kini menghitung sisa pokok cicilan, bukan ditambah bunga yang belum jatuh tempo, jadi utangmu tidak lagi tampak lebih besar.
- **Aman per hari** saat melihat satu buku kini ikut memperhitungkan belanja buku lain yang memakai anggaran semua buku yang sama.
- **Nominal ringkas** lebih tepat: Rp1.500 tampil "1,5rb" (dulu "2rb"), dan Rp1.250.000 tampil "1,3jt".
- **Bagi gaji**: pratinjau tidak lagi membesarkan angka saat persennya belum genap 100.
- **Asisten**: pertanyaan seperti "berapa kali kopi" tidak lagi ikut menghitung catatan buku usaha.
- **Lebih cepat**: cek lencana tidak lagi menyisir semua catatan saat hanya setelan yang berubah, kartu tagihan di Beranda dan rincian di Statistik lebih ringan.

## 1.90.0 (2026-12-31)

- **Nominal campuran** seperti "kopi 3rb5", "gaji 1jt2", dan "2jt500rb" kini tercatat Rp3.500, Rp1.200.000, dan Rp2.500.000, di catat cepat dan bot Telegram. "50ribuan" dan "50.000an" juga terbaca.
- **Catat suara**: "bayar listrik tanggal 5 dua ratus ribu" kini Rp200.000, bukan Rp205.000, dan "satu koma lima juta" kini Rp1.500.000.
- Nomor HP atau token tanpa satuan ("pulsa 08123456789 50000") tidak lagi dibaca sebagai nominal.
- **Notifikasi bank**: pembayaran di toko bernama "... COFFEE" dan "Top up saldo" kini ikut tercatat, dan "Rp50rb" tidak lagi terbaca Rp5.
- **Nota pembelian**: ongkir dan diskon nota kini masuk ke harga pokok barang, jadi laba rugi tidak lagi terlalu besar atau terlalu kecil. Nomor nota yang dihapus tidak dipakai ulang.
- **Zakat**: zakat fitrah, emas, dan pertanian tidak lagi mengurangi pajak penghasilan, dan uang arisan atau hasil jual barang tidak lagi dihitung penghasilan untuk zakat penghasilan.
- **Anggaran**: saran anggaran otomatis tidak lagi ikut belanja buku usaha, dan "aman per hari" kini memakai sisa bulan lalu bila anggaran bulanannya bergulir.
- Perkiraan saldo tidak lagi mengurangi pembayaran kartu kredit yang sudah dijadwalkan dua kali. Tagihan yang nominalnya ditanya dulu tetap disisihkan di hari terakhir bulan.
- Ringkasan bulanan dan kategori di ekspor Excel kini tanpa buku usaha, sama seperti Statistik dan laporan PDF.
- **Bot Telegram**: laporan harian tidak lagi menyebut angka bulan lalu sebagai "bulan ini" bila bulanmu mulai di tanggal lain, tanggal struk yang salah baca diabaikan, dan kiriman yang tidak bisa dibuka kini bisa dihapus dari Pengaturan Telegram.
- **Lebih cepat**: Riwayat tidak lagi menyaring ulang semua catatan saat memilih atau menggulir, daftar catatan dan Beranda lebih ringan, ringkasan bot dihitung sekali per sinkron, dan layar tetap lancar saat sinkron pertama.

## 1.89.0 (2026-12-31)

- **Sinkron di HP baru** tidak lagi menghapus dompet, saldo, anggaran, dan tagihan yang sudah kamu isi sebelum masuk akun sinkron. Semuanya kini digabung dengan data di server.
- **Memulihkan cadangan** juga tidak lagi menghapus dompet, anggaran, dan tagihan yang tidak ada di cadangan.
- **Catat cepat dan bot Telegram**: "kain 2m 15rb" kini tercatat Rp15.000 (2 meter), bukan Rp2 miliar. "modal 5m" tetap berarti 5 miliar.
- "makan 2 orang, 50rb" kini satu catatan Rp50.000, bukan Rp2 dan Rp50.000.
- **Anggaran semua buku** tidak lagi ikut menghitung belanja buku usaha, sama seperti Beranda, jadi tidak ada lagi peringatan "terlampaui" yang keliru.
- Tagihan tahunan Rp100.000 kini tampil Rp100.000 setahun, bukan Rp99.996.
- Cadangan lama di folder Catatku dipindahkan lagi bila sebelumnya gagal, jadi tetap muncul di daftar Pulihkan.
- **Bot Telegram**: /batal hanya membatalkan kiriman terakhir, peringatan anggaran tahunan tidak terkirim ulang tiap 90 hari, dan "coffee" tidak lagi dianggap pemasukan.

## 1.88.0 (2026-12-30)

- **Nama baru: Celengin.** Catatku berganti nama menjadi Celengin. Semua catatan, PIN, sinkronisasi, dan pengaturanmu tetap sama.
- **Logo baru** bergambar celengan yang sedang diisi koin, di semua perangkat.
- Folder cadangan di komputer dan Google Drive ikut berganti nama. Cadangan lama tetap terbaca dan bisa dipulihkan.

## 1.87.0 (2026-12-30)

- **Peringatan belanja**: Catatku memberi tahu saat jajan, ngopi, kos, cicilan, atau belanja lain terlalu tinggi untuk pemasukanmu, atau melonjak dari biasanya, lengkap dengan saran menguranginya. Muncul di Beranda, setelah mencatat, dan lewat notifikasi. Batasnya bisa diubah per jenis.

## 1.86.0 (2026-12-29)

- **Scan struk** kini ada di Windows dan Linux juga, dibaca di komputer sendiri
  tanpa internet. Tombolnya ada di Beranda; Struk bulanan pindah ke Semua fitur.
- Scan struk jauh lebih tahan foto miring, tidur, gelap, dan struk panjang.
  Total dicocokkan dengan uang tunai dan kembaliannya, dan nama toko dikenali
  walau logonya berupa gambar.
- Bukti yang sudah terlampir bisa dibaca ulang, dan foto dari kamera tidak
  hilang lagi bila Android menutup Catatku di tengah jalan.
- **Riwayat dompet**: ketuk dompet untuk melihat semua catatannya dan saldo tiap hari.
- **Cocokkan saldo**: masukkan saldo asli dari bank, lalu Catatku menunjukkan catatan yang mungkin salah, dobel, atau terlewat.
- **Pindahan dari aplikasi lain** lewat CSV: dompet, kategori, dan transfer ikut terbaca, dan bisa dibatalkan.
- Huruf bisa dibesarkan sampai 200%, warna teks lebih jelas, dan semua tombol terbaca oleh pembaca layar.
- Daftar pintasan keyboard di layar lebar (F1), ditambah Ctrl+N untuk mencatat dan Ctrl+F untuk mencari.
- Unduhan aplikasi Android hampir separuh lebih kecil, dari sekitar 47 MB menjadi
  25 MB. Semua fitur tetap sama, termasuk membaca struk tanpa internet.
- 141 subkategori dan 3 kategori utama baru: Hobi & kerajinan, Pasangan & kencan, serta Royalti & lisensi. Kategori yang sudah kamu ubah atau hapus tidak disentuh.
- 67 ikon baru dengan emoji 3D pasangannya, dan pemilih ikon per kelompok yang bisa dicari.
- Hitungan diperiksa ulang: uang pinjaman di buku usaha bukan omzet, zakat harta hanya dikurangi utang setahun ke depan dan menghitung piutang, peringatan anggaran tidak muncul terlalu cepat, dan PDF serta Excel sama dengan Statistik.
- Versi web: nilai barang tidak lagi 0, dan sisa utang benar setelah catatan pembayarannya diubah atau dihapus.

## 1.85.0 (2026-12-29)

- Gulir lebih ringan, dan tiga perbaikan bug investasi.

## 1.84.0 (2026-12-29)

- Layout desktop rapi dengan satu kisi.

## 1.83.0 (2026-12-29)

- Investasi lebih lengkap: dompet, hasil per tahun, kupon, target susunan.

## 1.82.0 (2026-12-29)

- Layar kunci mengikuti tema, dengan jam, Cipi, dan ketik PIN.

## 1.81.0 (2026-12-29)

- Tema edisi khusus Batik Jawa dan paket ikonnya.

## 1.80.0 (2026-12-29)

- Tema Lukisan Jepang dan paket ikon tiap tema.

## 1.79.0 (2026-12-29)

- Perbaiki bug dan rumus, haluskan gerakan.

## 1.78.0 (2026-12-28)

- 18 fitur supaya betah mencatat.

## 1.77.0 (2026-12-28)

- Perbarui langsung dari dalam aplikasi.

## 1.76.1 (2026-12-28)

- Hitungan uang diaudit dan dibetulkan.

## 1.76.0 (2026-12-28)

- Huruf Figtree yang seragam, angka sejajar, dan perbaikan bug.

## 1.75.0 (2026-12-28)

- Gaji dicicil, kantong, nomor rekening, kategori baru, dan catatan bertahun-tahun.

## 1.74.0 (2026-12-28)

- Kurs dan emas, tombol notifikasi, barcode kamera, perkiraan stok.

## 1.73.0 (2026-12-28)

- Penjaga catatan, "bagaimana kalau", dan anggaran dari kebiasaan.

## 1.72.0 (2026-12-28)

- Asisten menjalankan perintah dan mencari di seluruh riwayat.

## 1.71.0 (2026-12-28)

- Catat suara, struk per barang, aturan otomatis, bank tepercaya.

## 1.70.0 (2026-12-28)

- Jenis dompet e-money.

## 1.69.0 (2026-12-28)

- Transisi lebih halus dan tampilan lebih rapi.

## 1.68.0 (2026-12-28)

- Perbaikan angka, catat lebih cepat, dan buku bersama.

## 1.67.1 (2026-12-27)

- Perbaiki 8 bug hasil audit fungsi.

## 1.67.0 (2026-12-27)

- Desktop: menu samping penuh dan pindah tab lebih ringan.

## 1.66.1 (2026-12-27)

- Tombol di atas lukisan halaman terbaca.

## 1.66.0 (2026-12-27)

- Dompet: kartu bergambar pemandangan kecil.

## 1.65.0 (2026-12-27)

- Semua fitur: kelompok alat menjadi map kertas.

## 1.64.0 (2026-12-27)

- Navigasi kapsul mengambang.

## 1.63.0 (2026-12-27)

- Tema Lukisan jadi tampilan utama.

## 1.62.0 (2026-12-27)

- Rapikan tampilan Dompet, Statistik, Rencana, dan Riwayat.

## 1.61.0 (2026-12-27)

- Perbaiki bug arisan, statistik, asisten, dan tantangan.

## 1.60.0 (2026-12-27)

- Perbaikan hitungan, utang, impor, dan tampilan.

## 1.59.0 (2026-12-26)

- Rekap SPT menurut Coretax dan neraca yang lebih lengkap.

## 1.58.0 (2026-12-26)

- Audit menyeluruh, perbaikan bug, dan aplikasi lebih ringan.

## 1.57.0 (2026-12-26)

- Level belanja: laporan boros atau hemat tiap akhir bulan.

## 1.56.0 (2026-12-26)

- Aset, liabilitas, dan level kekayaan.

## 1.55.0 (2026-12-26)

- Reimburse: siapa yang mengganti dan cicilan.

## 1.54.0 (2026-12-26)

- Beranda mozaik.

## 1.53.0 (2026-12-26)

- Tiap tema punya karakter sendiri.

## 1.52.0 (2026-12-26)

- Profil pengguna.

## 1.51.0 (2026-12-26)

- Kategori "Kasih teman".

## 1.50.0 (2026-12-26)

- Tombol Bukti untuk pengeluaran dan pemasukan.

## 1.49.0 (2026-12-26)

- Hapus permanen dan kosongkan Tempat sampah.

## 1.48.0 (2026-12-26)

- Yang wajib dan yang sukarela di Hitung sedekah.

## 1.47.0 (2026-12-26)

- Hitung sedekah dari pemasukan.

## 1.46.0 (2026-12-26)

- Kategori "Iklan & promosi".

## 1.45.0 (2026-12-26)

- Statistik menjawab "Kenapa naik?" dan satu kartu waktu.

## 1.44.0 (2026-12-26)

- Rencana dengan jadwal uang.

## 1.43.0 (2026-12-26)

- Beranda "Boleh belanja hari ini" dan sembilan perbaikan kecil.

## 1.42.0 (2026-12-26)

- Aturan berulang bisa dijeda, pengingat kartu kredit, layar lebih ringkas.

## 1.41.0 (2026-12-25)

- Cadangan, sinkron, dan pemulihan lebih hemat, tahan putus, dan bisa dibatalkan.

## 1.40.0 (2026-12-25)

- Angka dan warna yang jujur: grafik, Cek kesehatan, warna merah.

## 1.39.0 (2026-12-25)

- Beranda, Catat, dan Pengaturan lebih ringkas, warna anggaran lebih jelas.
- Dari v1.38.0 (tidak dirilis terpisah): foto struk di cadangan, utang di kekayaan bersih, draf Catat, dan catatan galat.

## 1.37.1 (2026-12-24)

- Perkuat keamanan aplikasi, server sinkron, dan rilis.

## 1.37.0 (2026-12-24)

- Audit: perbaiki sekitar 40 bug di seluruh aplikasi.

## 1.36.0 (2026-12-24)

- Perbaiki bug cadangan, hapus data, dan sinkronisasi.

## 1.35.0 (2026-12-24)

- Daftar belanja, rencana acara, kas bersama, dan tiga alat lain.

## 1.34.0 (2026-12-24)

- Ikon SVG buatan sendiri dan warna yang lebih kaya.

## 1.33.0 (2026-12-24)

- Kategori khas Indonesia dan alat keuangan lengkap.

## 1.32.0 (2026-12-24)

- Perbaikan bug dan aplikasi lebih cepat.

## 1.31.0 (2026-12-24)

- Kartu dompet, detail seperti struk, dan warna yang lebih halus.

## 1.30.0 (2026-12-24)

- Desain buku catatan batik, struk, patungan, keinginan, dan rekap SPT.

## 1.29.0 (2026-12-23)

- Impor mutasi bank dari PDF, Excel, CSV, dan teks.

## 1.28.0 (2026-12-23)

- Catatan investasi.

## 1.27.0 (2026-12-23)

- Kasir untuk usaha.

## 1.26.0 (2026-12-23)

- Riwayat, perkiraan saldo, kilas balik, dan tampilan lebih rapi.

## 1.25.0 (2026-12-22)

- Tampilan dipoles, dengan ikon buatan sendiri.

## 1.24.1 (2026-12-22)

- Beranda lebih rapi.

## 1.24.0 (2026-12-21)

- Aksesibilitas, Beranda bisa diatur, mode sederhana, pesan galat ramah.

## 1.23.0 (2026-12-21)

- Tetap cepat dengan data besar, bersihkan data terhapus, uji cadangan.

## 1.22.0 (2026-12-19)

- Navigasi bawah: dok busur + menu kipas.

## 1.21.0 (2026-12-19)

- Navigasi bawah bergaya gelembung.

## 1.20.1 (2026-12-18)

- Tujuh perbaikan bug.

## 1.20.0 (2026-12-18)

- Perbaikan bug, notifikasi Windows/Linux, cek pembaruan, APK lebih kecil.

## 1.19.0 (2026-12-09)

- Bot Telegram (catat lewat chat, foto struk, cek saldo, pengingat).

## 1.18.0 (2026-12-08)

- Kategori & subkategori rapi, cari kategori, hapus catatan dengan Backspace.

## 1.16.0 (2026-12-08)

- Asisten AI, cadangan Google Drive, proteksi server sinkron.

## 1.15.1 (2026-12-08)

- Perbaikan aplikasi tertutup karena keyring di Linux dan sembilan bug logika.

## 1.15.0 (2026-12-08)

- Desain lebih hidup: animasi, emoji 3D, Lottie, suara.
- Perbaiki bug tantangan, ekspor Excel, PIN, dan database terenkripsi.
- Keamanan, ekspor Excel, dan gamifikasi.

## 1.12.0 (2026-12-07)

- Lisensi, kebijakan privasi, hapus akun, dan CI yang lebih ketat.

## 1.11.0 (2026-12-07)

- Logo bank dan e-wallet di lencana akun.

## 1.10.0 (2026-12-07)

- Tampilan: lencana bank, linimasa, widget, grafik interaktif, dan perkenalan awal.
- Perbaikan tagihan berulang saat aplikasi tetap terbuka, sorotan donat, dan enam bug lain.

## 1.9.0 (2026-12-07)

- Logo baru, ikon berwarna, maskot, dan tema warna.

## 1.8.0 (2026-12-07)

- Layar catat transaksi lebih rapi dan detail transaksi.
- Perbaikan sinkron yang bisa kehilangan data dan sepuluh perbaikan lain.

## 1.7.0 (2026-12-06)

- Versi Windows: pemasang .exe dan .zip.

## 1.6.0 (2026-12-06)

- Sinkronisasi terenkripsi antarperangkat.

## 1.5.0 (2026-12-06)

- Mode usaha/UMKM (nota, stok, laba rugi, pajak UMKM).

## 1.4.0 (2026-12-06)

- Kendaraan dan cicilan bertenor.

## 1.3.0 (2026-12-06)

- Subkategori, kategori khas Indonesia, profil awal.

## 1.2.0 (2026-12-06)

- Akun bank dan e-wallet, reimburse, catat cepat, laporan PDF, dan pengingat.
- Desain baru dan fitur rencana keuangan; sinkron cloud versi awal dihapus.

## 1.0.0 (2026-12-05)

- Rilis pertama.
