# Kebijakan Privasi Celengin

Berlaku sejak 30 Desember 2026.

Celengin (sampai versi 1.87 bernama Catatku) adalah aplikasi catatan keuangan
pribadi. Prinsip kami sederhana:
**data keuangan Anda milik Anda.** Secara bawaan semua data hanya tersimpan di
perangkat. Sinkronisasi antar perangkat bersifat **opsional** dan isinya
dienkripsi di perangkat sebelum dikirim.

Kebijakan ini disusun dengan mengacu pada Undang-Undang Nomor 27 Tahun 2022
tentang Pelindungan Data Pribadi (UU PDP).

## 1. Siapa pengelola data

Pengembang Celengin (Hendra Irawan) adalah pengendali data untuk akun
sinkronisasi. Untuk data yang hanya ada di perangkat Anda, Anda sendiri yang
memegang kendali penuh; pengembang tidak bisa melihat atau mengaksesnya.

Kontak: lihat bagian 9.

## 2. Data yang disimpan di perangkat Anda

Tanpa akun dan tanpa internet, Celengin menyimpan di perangkat:

- transaksi, akun/dompet, kategori, anggaran, target, utang, tagihan,
  kendaraan, gaji yang dicicil, data usaha (produk, kontak, nota), dan
  pengaturan;
- nomor rekening, nomor akun e-wallet, atau nomor kartu e-money yang Anda isi
  di dompet, dan pembagian kantongnya. Semuanya opsional, tampil tersamar di
  kartu dompet, dan tidak dikirim ke asisten AI maupun bot Telegram;
- profil yang Anda isi sendiri: foto, nama, tanggal lahir, dan jenis
  kelamin. Foto profil diperkecil dan keterangan di dalamnya (mis. lokasi) tidak
  disimpan. Semuanya opsional, bisa dikosongkan kapan saja, dan tidak dikirim ke asisten
  AI maupun bot Telegram;
- isian SPT yang Anda tulis sendiri: status keluarga (PTKP), angka bukti potong,
  dan keterangan harta atau utang, misalnya nomor rekening, alamat, atau NIK/NPWP
  pihak lain. Semuanya opsional;
- foto struk yang Anda lampirkan;
- cadangan otomatis harian (bila diaktifkan), maksimal 5 salinan, tanpa foto
  struk, dan satu salinan keadaan sebelum pemulihan terakhir supaya pemulihan
  bisa dibatalkan;
- isian layar Catat yang belum disimpan, sampai Anda melanjutkan atau
  membuangnya;
- catatan galat (maksimal 30): jenis galat, jejak kode, versi, dan waktunya,
  tanpa isi catatan. Tidak pernah dikirim sendiri; Anda yang memilih
  menyalinnya di Pengaturan › Catatan galat;
- PIN aplikasi (bila diaktifkan).

Lokasinya: folder data aplikasi (Android, iOS, Windows, macOS, Linux) atau
penyimpanan browser/IndexedDB (versi web). Cadangan otomatis di desktop
disimpan di folder `Dokumen/Celengin/cadangan`, di Android di folder data
aplikasi pada penyimpanan internal.

Fitur-fitur berikut **berjalan sepenuhnya di perangkat** dan tidak mengirim
data ke mana pun:

- **Scan struk**: teks dibaca di perangkat, oleh Google ML Kit di HP dan oleh
  model PaddleOCR di Windows dan Linux. Gambar tidak diunggah.
- **Sidik jari/wajah**: diperiksa oleh sistem operasi. Celengin hanya menerima
  hasil "berhasil/gagal", tidak pernah menerima data biometrik.
- **Notifikasi pengingat**: dijadwalkan lokal oleh sistem operasi.
- **Notifikasi bank** (Android, mati sampai Anda menyalakannya dan memberi izin
  di pengaturan HP): Celengin hanya membaca notifikasi dari aplikasi bank dan
  dompet digital yang ada di daftarnya. Yang diambil hanya jumlah, arah uang,
  waktu, dan keterangan singkat, lalu menunggu persetujuan Anda sebelum dicatat.
  Untuk bank yang Anda izinkan sendiri, transaksi yang jelas langsung dicatat dan
  bisa dibatalkan.
  Notifikasi lain diabaikan dan tidak ada yang dikirim ke mana pun.
- **Bagikan ke Celengin**: teks atau gambar yang Anda bagikan dari aplikasi lain
  hanya dipakai untuk mengisi layar Catat.
- **Aturan otomatis dan barang di struk**: dicocokkan di perangkat, disimpan
  bersama catatan Anda.
- **Laporan PDF, ekspor CSV/JSON**: berkas dibuat di perangkat dan hanya
  dibagikan ke tempat yang Anda pilih.

**Catat suara** adalah pengecualian: ucapan diubah menjadi teks oleh pengenal
suara milik perangkat atau peramban Anda, yang dapat mengirim suaranya ke
pembuatnya (misalnya Google, Apple, atau Microsoft) menurut kebijakan mereka.
Mikrofon hanya aktif setelah Anda menekan tombolnya. Celengin tidak menyimpan
rekaman dan tidak mengirim apa pun sendiri.

Celengin **tidak** memakai iklan, pelacak, analitik, atau pelaporan crash
pihak ketiga.

## 3. Data bila Anda mengaktifkan sinkronisasi

Sinkronisasi hanya aktif bila Anda membuat akun di **Pengaturan ›
Sinkronisasi**. Server sinkron adalah layanan [Supabase](https://supabase.com)
(wilayah Singapura, `ap-southeast-1`). Yang tersimpan di server:

| Data | Bentuk | Untuk apa |
|---|---|---|
| Alamat email | Teks biasa | Masuk akun, konfirmasi, atur ulang kata sandi |
| Kata sandi akun | Hash (dikelola Supabase Auth) | Masuk akun |
| Isi catatan keuangan dan profil | **Terenkripsi AES-256-GCM** di perangkat | Disalin ke perangkat lain |
| Salt dan penanda pemeriksa brankas | Acak / terenkripsi | Memeriksa kata sandi sinkron |
| Jenis tabel, id acak (UUID) tiap baris, waktu ubah | Teks biasa | Mengurutkan dan menggabungkan perubahan |
| Alamat IP, jenis perangkat/browser, waktu masuk | Log teknis Supabase | Keamanan dan pencegahan penyalahgunaan |

Kunci enkripsi diturunkan dari **kata sandi sinkron** Anda (PBKDF2-HMAC-SHA256,
150.000 putaran) dan tidak pernah dikirim ke server. Artinya pengembang dan
Supabase **tidak bisa membaca** nominal, catatan, nama akun, atau isi lain.
Yang masih terlihat oleh server hanyalah metadata di tabel di atas, misalnya
berapa banyak baris transaksi yang Anda punya dan kapan diubah.

Foto struk **tidak** ikut tersinkron kecuali Anda menyalakan "Ikutkan foto
struk"; bila menyala, fotonya dikirim dalam bentuk terenkripsi. Foto profil
ikut, dalam bentuk terenkripsi.

### Buku bersama (opsional)

Bila Anda membagikan sebuah buku atau bergabung ke buku orang lain, anggota buku
itu bisa melihat catatan yang Anda tulis **di buku tersebut**: jumlah, kategori,
tanggal, catatan, dan nama yang Anda isi. Dompet, saldo, foto struk, transfer,
dan buku lain tidak ikut. Isinya dienkripsi dengan kunci milik buku itu, yang
berpindah lewat kode undangan dan tidak dikirim ke server. Siapa pun yang
memegang kode undangan yang masih berlaku (24 jam, untuk satu orang) bisa
bergabung, jadi kirim hanya ke orangnya. Server menyimpan siapa anggota buku itu
serta jumlah dan waktu ubah catatannya.

Catatan yang sudah sampai di perangkat anggota lain tetap ada di sana walau Anda
keluar, berhenti berbagi, atau menghapus akun.

### Cadangan Google Drive (opsional)

Bila Anda menghubungkan Google Drive, salinan data (berkas `.json.gz`, tidak
terenkripsi oleh Celengin) disimpan di folder **Celengin Cadangan** pada Drive
Anda sendiri: 14 salinan terakhir, ditambah satu per hari (14 hari) dan satu
per bulan (6 bulan) untuk yang lebih lama. Cadangan juga memuat profil dan pengaturan
tampilan, tetapi tidak pernah PIN, kunci, atau token. Izin yang diminta hanya `drive.file`:
Celengin hanya bisa melihat berkas yang dibuatnya, bukan isi Drive lainnya.
Foto struk ikut disimpan di folder **Celengin Foto Struk** selama pilihan
"Foto struk ikut cadangan" menyala. Foto di Drive tidak terhapus sendiri saat
foto atau catatannya dihapus; pakai "Hapus foto struk di Drive" di layar yang
sama. Pengembang tidak menerima salinan ini. Putuskan kapan saja di Pengaturan ›
Cadangan Google Drive, atau cabut akses di myaccount.google.com. Salinan bisa
dihapus satu per satu di layar yang sama; memutuskan sambungan atau menghapus
data di perangkat tidak menghapus salinan di Drive.

### Bot Telegram (opsional)

Bila Anda menghubungkan bot Telegram (Pengaturan › Bot Telegram, butuh akun
sinkron), server menyimpan: id chat dan nama pengguna Telegram Anda, kunci
publik kotak masuk, serta pengaturan pengingat. Pesan dan foto struk yang Anda
kirim ke bot dienkripsi saat itu juga untuk aplikasi Anda dan disimpan
sementara di kotak masuk sampai aplikasi mengambilnya (paling lama 60 hari).
Pesan tetap melewati server Telegram dan diproses sesaat oleh fungsi bot.
Bila pembaca struk Gemini diaktifkan pemilik server, foto struk dikirim ke
Google untuk dibaca.

**Ringkasan untuk bot** mati secara bawaan. Bila Anda menyalakannya, server
menyimpan ringkasan yang **tidak terenkripsi** supaya bot bisa menjawab
`/saldo` dan mengirim pengingat: saldo per dompet (nama dan jumlah), total
pemasukan/pengeluaran per hari, minggu, dan bulan, kategori terbesar,
anggaran, dan tagihan mendatang. Catatan/memo transaksi tidak ikut. Ringkasan
dihapus saat dimatikan, saat Telegram diputuskan, atau saat akun dihapus.

### Asisten AI daring (opsional)

Asisten bekerja di perangkat secara bawaan. Bila Anda mengaktifkan AI daring
dengan kunci API Anda sendiri, setiap pertanyaan dikirim ke penyedia yang
Anda pilih (Google Gemini atau Anthropic Claude) bersama ringkasan keuangan:
total per kategori, nama dan saldo dompet, anggaran, insight bulan ini
(termasuk keterangan transaksi terbesarnya), dan percakapan terakhir. Daftar
catatan tidak ikut. Bila pertanyaan butuh catatan tertentu, pencariannya
berjalan di perangkat dan hanya hasilnya yang dikirim: angka, atau paling
banyak 12 catatan yang cocok (tanggal, keterangan, jumlah). Catatan yang tampak
berisi PIN atau kata sandi diganti "(disembunyikan)". Perintah seperti membuat
anggaran selalu menunggu persetujuan Anda. Data itu diproses sesuai kebijakan privasi
penyedia tersebut; paket gratis Gemini boleh dipakai Google untuk meningkatkan
layanannya. Kunci API disimpan terenkripsi di perangkat dan tidak ikut
cadangan.

### Cek pembaruan

Di HP dan desktop, Celengin membaca daftar rilis terbaru dari GitHub
(api.github.com) paling sering sehari sekali saat aplikasi dibuka. Tidak ada
data keuangan atau akun yang dikirim; GitHub hanya melihat alamat IP dan
waktu permintaan, seperti saat membuka situs web biasa. Berkas pembaruannya
baru diunduh dari GitHub setelah Anda menekan "Perbarui", lalu dicocokkan
dengan sidik SHA-256 rilisnya sebelum dipasang. Bisa dimatikan di
Pengaturan › Pembaruan aplikasi › Periksa otomatis.

### Kurs, harga emas, dan harga kripto

Bila Anda menekan "Ambil kurs hari ini" atau "Ambil harga emas dunia", atau
menyalakan pengambilan otomatisnya, Celengin membaca angkanya dari Frankfurter
(api.frankfurter.dev). Yang dikirim hanya kode mata uangnya, misalnya USD;
nominal dan catatan Anda tidak ikut. Frankfurter melihat alamat IP dan waktu
permintaan. Pengambilan otomatis mati sampai Anda menyalakannya.

Harga kripto dibaca dari Indodax (indodax.com) dengan cara yang sama, saat Anda
menekan "Ambil harga kripto" atau menyalakan "Ikuti harga pasar". Yang dikirim
hanya kode koinnya, misalnya BTC; jumlah koin Anda tidak ikut.

### Barcode

Pemindai barcode membaca gambar kamera di perangkat. Gambarnya tidak disimpan
dan tidak dikirim. Di Android pembacanya adalah bagian dari Layanan Google
Play.

## 4. Dasar dan tujuan pemrosesan

- Data di perangkat: diproses atas tindakan Anda sendiri untuk menjalankan
  fitur aplikasi.
- Data sinkronisasi: diproses berdasarkan **persetujuan** Anda saat membuat
  akun, semata-mata untuk menyalin catatan antar perangkat Anda. Data tidak
  dijual, tidak dipakai untuk iklan, dan tidak dibagikan ke pihak lain selain
  Supabase sebagai penyedia infrastruktur (pemroses data).

## 5. Berapa lama data disimpan

- Data di perangkat: sampai Anda menghapusnya atau mencopot aplikasi.
- Data sinkronisasi: selama akun ada. Saat akun dihapus, email, kata sandi,
  dan seluruh baris terenkripsi dihapus seketika dari basis data. Salinan di
  cadangan harian Supabase (bila ada pada paket yang dipakai) ikut terhapus
  sesuai siklus cadangan penyedia. Log teknis disimpan sesuai masa retensi
  Supabase untuk paket yang dipakai.

## 6. Cara menghapus data dan akun

**Menghapus akun sinkron beserta seluruh datanya di server**

1. Buka **Pengaturan › Sinkronisasi**.
2. Ketuk **Hapus akun & data server**, lalu ketik `HAPUS` untuk konfirmasi.
3. Aplikasi menghapus semua baris terenkripsi, brankas, dan akun login Anda,
   lalu keluar. Catatan di perangkat ini **tidak** ikut terhapus.

Bila tidak bisa masuk lagi (lupa kata sandi akun), pakai **Lupa kata sandi**
di layar masuk untuk mengatur ulang lewat email, lalu ulangi langkah di atas.
Bila tetap tidak bisa, kirim permintaan ke kontak di bagian 9 dari alamat
email akun; permintaan diproses paling lambat 3 × 24 jam sesuai UU PDP.

**Menghapus data di perangkat**

- **Pengaturan › Tentang & privasi › Hapus semua data di perangkat ini**
  menghapus seluruh catatan, foto struk, dan data pribadi di pengaturan
  perangkat tersebut. Cadangan otomatis di perangkat hanya ikut terhapus bila
  pilihannya dinyalakan di layar itu.
  Bila sinkronisasi aktif, keluarlah dulu dari akun supaya data di server
  tidak ikut terhapus.
- Mencopot aplikasi juga menghapus data aplikasi. Di desktop, folder cadangan
  otomatis `Dokumen/Celengin/cadangan` perlu dihapus manual.
- Versi web: hapus data situs di pengaturan browser.

## 7. Hak Anda

Sesuai UU PDP, Anda berhak untuk:

- mendapat informasi tentang pemrosesan data (dokumen ini);
- mengakses dan mendapat salinan data: **Pengaturan › Data › Cadangkan ke
  berkas** (JSON) atau **Ekspor CSV**;
- memperbaiki data: langsung di aplikasi;
- menghapus data dan menarik persetujuan: bagian 6;
- membatasi pemrosesan: matikan sinkronisasi dengan keluar dari akun.

## 8. Keamanan

- Enkripsi ujung-ke-ujung untuk semua isi yang disinkronkan.
- Row Level Security di server: setiap akun hanya bisa membaca dan menulis
  barisnya sendiri.
- Koneksi selalu lewat HTTPS.
- Kunci aplikasi dengan PIN dan biometrik. Di Android, isi aplikasi
  disembunyikan dari daftar aplikasi terakhir selama PIN aktif, dan data
  Celengin tidak ikut cadangan otomatis Google.

Tidak ada sistem yang kebal. Bila terjadi kebocoran yang menyangkut data
akun, pengembang akan memberi tahu pengguna terdampak lewat email paling
lambat 3 × 24 jam setelah diketahui, sesuai UU PDP. Cara melaporkan celah
keamanan: [SECURITY.md](SECURITY.md).

## 9. Kontak

Pertanyaan, permintaan akses, atau penghapusan data:
GitHub [@byhendrairawan](https://github.com/byhendrairawan).

## 10. Anak-anak

Celengin tidak ditujukan untuk anak di bawah 13 tahun dan tidak dengan sengaja
mengumpulkan data mereka.

## 11. Perubahan kebijakan

Perubahan penting akan diumumkan di catatan rilis aplikasi. Tanggal berlaku
di atas selalu menunjukkan versi terbaru.
