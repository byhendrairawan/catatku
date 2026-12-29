# Catatku

Aplikasi catatan keuangan pribadi lintas platform: Android, iOS, web, Windows, macOS, dan Linux dari satu basis kode Flutter.

**Offline lebih dulu, sinkron bila Anda mau.** Secara bawaan semua data tersimpan hanya di perangkat, tanpa akun dan tanpa server. Bila ingin memakai catatan yang sama di beberapa perangkat, aktifkan **sinkronisasi opsional**: isi catatan dienkripsi di perangkat (AES-256-GCM) dengan kata sandi sinkron sebelum dikirim ke server Supabase, jadi server hanya menyimpan teks acak. Rinciannya di [Privasi dan sinkronisasi](#privasi-dan-sinkronisasi).

## Fitur

- **Beranda**: sisa uang bulan ini, batas aman belanja per hari (sudah dikurangi tagihan yang akan datang), **perkiraan saldo** 30 sampai 90 hari ke depan (bisa mencoba "bagaimana kalau" beli sesuatu, ada tagihan baru, atau lebih hemat), insight bulanan, tagihan terdekat, ringkasan anggaran, dan hari tanpa belanja.
- **Catat**:
  - **Scan struk otomatis** di HP: foto struk, lalu total, tanggal, dan nama toko terisi sendiri (dibaca di perangkat, tanpa internet).
  - Pengeluaran, pemasukan, dan transfer, dengan keypad kalkulator.
  - **Catat cepat** dari teks ("makan siang 25rb", "gaji 8jt"). Tekan lama tombol +, atau tombol Q di desktop.
  - **Split** satu transaksi ke beberapa kategori, **#tag** di catatan, **mata uang asing** dengan kurs terbaru sekali ketuk, dan **bukti transaksi** (foto struk, nota, atau tangkapan layar transfer) untuk pengeluaran, pemasukan, dan transfer, langsung dari tombol **Bukti** di layar catat.
- **Riwayat**: cari di semua waktu, saring menurut jenis, kategori, dompet, tanggal, dan jumlah, lalu **pilih banyak** untuk mengganti kategori atau dompet, memberi tag, atau menghapus sekaligus.
  - **Tempat sampah**: catatan terhapus bisa dikembalikan selama 90 hari, dihapus permanen satu per satu, atau dikosongkan sekaligus.
- **Asisten**: mencatat lewat obrolan, menjawab dari **seluruh riwayat** di perangkat ("berapa kali beli kopi tahun ini?", "kapan terakhir servis motor?", "belanja di atas 500 ribu bulan lalu"), dan **menjalankan perintah** ("buat anggaran makan 1,5 juta", "pindahkan semua Gojek ke Transportasi", "tambah tagihan internet 350 ribu tiap tanggal 5"). Setiap perintah ditampilkan dulu untuk disetujui dan bisa dibatalkan.
- **Penjaga catatan**: menandai catatan kembar, nol yang kurang atau lebih, dan belanja jauh di atas kebiasaan. Tidak ada yang diubah tanpa ditekan.
- **Kilas balik**: cerita keuangan setahun dengan gambar yang bisa dibagikan (nominal disembunyikan kecuali diminta).
- **Cerita mingguan** dari Cipi, **kenangan** di tanggal yang sama tahun lalu, dan pertanyaan **puas atau menyesal** beberapa hari setelah belanja besar.
- **Harga dalam jam kerja**: saat mencatat belanja, terlihat berapa jam atau hari kerja nilainya.
- **Tiga tema lukisan**: *Lukisan kertas* (lanskap kertas berlapis, malam bulan di mode gelap) dan *Lukisan Jepang* (cetak kayu ombak dan Gunung Fuji, sapuan tinta di mode gelap), dan edisi khusus *Batik Jawa* (parang, gunungan, dan Merapi, bayangan wayang di mode gelap). Tiap tema punya huruf judul, jilid buku, bentuk kartu, dan **paket ikon** sendiri.
- **Lukisan yang hidup** di Beranda: langitnya mengikuti pagi, siang, sore, dan malam; tanamannya tumbuh seiring hari mencatat dan tidak pernah layu; ada hiasan di Ramadan, Lebaran, bulan Agustus, dan ulang tahunmu.
- **Ikon aplikasi** di Android bisa dipilih: Zamrud, Kertas, Malam, atau Cipi.
- **Baju Cipi**: topi, kacamata, dan syal yang terbuka lewat lencana.
- **Rencana**: target tabungan, utang & piutang (uangnya ikut mengubah saldo dompet tanpa dihitung sebagai pemasukan atau belanja), tagihan & langganan, anggaran (bisa **bergulir**, **dibuatkan dari kebiasaan** tiga bulan terakhir, dan digeser saat ada yang lewat batas), dan **reimburse**.
  - **Tantangan hemat** (hari tanpa belanja, batas kategori, batas harian, sisihkan uang), **rangkaian hari mencatat**, dan 12 **lencana**. Hari tanpa belanja bisa ditandai supaya rangkaian tidak putus, dan tiap 7 hari mencatat memberi satu jatah libur.
  - **Foto impian** di target tabungan: buram di awal, makin jelas seiring terkumpul.
  - **Nabung 52 minggu**: papan 52 kotak dengan jumlah naik, turun, atau tetap.
  - **Celengan receh**: belanja dibulatkan ke atas, selisihnya terkumpul dan dipindahkan ke target sekali ketuk.
  - **Surat untuk diri sendiri** di target tabungan: tersegel, terbuka saat targetnya tercapai.
  - Reimburse tidak dihitung ke statistik pribadi. Bisa diberi nama siapa yang mengganti, dan dicicil sampai lunas.
  - Saat ditandai diganti, uang masuknya tercatat otomatis.
- **Dompet**:
  - Jenis dompet: tunai, bank, e-wallet, e-money (Mandiri e-money, Flazz, Brizzi, TapCash, JakCard, Kartu Multi Trip), investasi, kartu kredit, dan paylater, dengan pilihan cepat bank/e-wallet Indonesia.
  - **Nomor rekening** bank, nomor akun e-wallet, dan nomor kartu e-money bisa disimpan di dompetnya, tampil tersamar di kartunya, dan disalin sekali ketuk.
  - **Kantong**: saldo satu dompet dibagi ke beberapa kantong seperti di bank digital, bisa diberi target, dan dipilih saat mencatat. Saldo dompetnya tidak berubah.
  - **Grafik kekayaan bersih** 12 bulan.
  - **Aset & liabilitas**: catat HP, laptop, sepeda, motor, rumah, tanah, dan jenis lain. Penyusutannya dihitung tiap bulan, nilainya bisa diperbarui sendiri, dan hasil jualnya masuk dompet. Utang bisa diberi jenis (KPR, kredit kendaraan, dan lainnya). Neracanya dibandingkan dengan akhir tahun lalu, dan masa garansi bisa diingatkan.
  - **Rekap SPT Tahunan**: harta dan utang per 31 Desember menurut kode dan tabel Coretax, perkiraan PPh Pasal 17 dan PPh final UMKM, pemeriksaan sebelum lapor, dan ekspor Excel atau PDF.
  - **Level kekayaan**: julukan dari Miskin sampai Konglomerat, perkiraan desil, dan kelas pengeluaran, lengkap dengan sumber datanya. Bukan desil resmi pemerintah.
  - **Investasi**: emas, reksa dana, saham, SBN, deposito, dan kripto, dengan modal rata-rata dan untung/rugi. Beli dan jual memindahkan saldo dompet tanpa dihitung sebagai belanja. Harga diisi sendiri; harga emas bisa mengikuti harga emas dunia tiap hari.
  - Kartu kredit dengan limit, tanggal cetak tagihan, dan jatuh tempo.
- **Statistik**: donut pengeluaran dan **pemasukan per sumber**, tiga kategori penyebab naik atau turunnya belanja, satu grafik waktu (per hari, per minggu, atau kalender), dan pencarian.
- **Usaha (opsional)**: nota, stok, piutang, laba rugi, dan PPh UMKM.
  - **Kasir**: ketuk barang atau pindai barcode dengan kamera HP atau alat pindai USB/Bluetooth, diskon, tahan pesanan, hitung kembalian, bayar nanti. Stok yang kira-kira habis minggu ini diberi tahu lebih awal.
  - **Struk** PDF 58/80 mm atau lewat WhatsApp, dan **rekap harian** untuk mencocokkan uang di laci.
- **Rencana keuangan**: **bagi gaji** (50/30/20 dan pola lain, langsung jadi anggaran), **cek kesehatan keuangan** (tabungan, dana darurat, cicilan, utang), **simulasi cicilan** beserta bunga aslinya, dan **rencana lunas utang**.
- **Level belanja**: laporan setiap akhir bulan yang menggolongkan bulanmu dari sangat hemat sampai sangat boros, lengkap dengan julukannya (Raja Hemat, Juru Irit, Si Imbang, Tukang Jajan, Dompet Bocor), alasannya, dan cara naik level.
- **Daftar belanja**: tulis barangnya, centang di toko, lalu catat sekali jadi. Harga terakhir diingat untuk belanja berikutnya.
- **Rencana acara**: nikah, mudik, syukuran, dan lainnya, dengan perkiraan dan pembayaran per pos serta yang perlu disisihkan per bulan.
- **Buku bersama** (opsional, lewat akun sinkron): satu buku dicatat berdua atau sekeluarga dari HP masing-masing, dengan undangan sekali pakai dan isi terenkripsi. Dompet dan saldo pribadi tidak ikut. Ada **tantangan bersama**: adu rajin mencatat, atau berhemat bareng di bawah satu batas.
- **Catat lebih cepat**: tebakan dompet dan kategori dari kebiasaan, geser baris untuk mengubah atau menghapus, pintasan di ikon aplikasi, tombol **Catat** di pengaturan cepat Android, widget layar utama dengan rangkaian hari mencatat, dan bagikan teks atau foto struk dari aplikasi lain ke Catatku.
- **Notifikasi bank** (Android, mati secara bawaan): notifikasi bank dan dompet digital menjadi usulan catatan yang menunggu persetujuan. Bank yang dipercaya bisa langsung dicatat; yang meragukan tetap bertanya.
- **Catat suara**: sebut beberapa transaksi sekaligus ("makan siang dua puluh lima ribu pakai GoPay, bensin 50 ribu"), periksa, lalu simpan. Belum tersedia di Linux.
- **Aturan otomatis**: kata di catatan menentukan kategori, dompet, dan tag, mis. "Indomaret" selalu masuk Belanja. Bisa diterapkan ke catatan lama.
- **Struk per barang**: barang di foto struk dibaca satu per satu, dibagi ke kategorinya, dan harganya diingat untuk Daftar belanja.
- **Kas bersama**: iuran anggota RT, kelas, atau komunitas, uang keluar masuk, dan laporan siap tempel di grup. Terpisah dari saldo pribadi.
- **Jadwal uang**: tagihan, cicilan, utang, kartu, dan arisan sebulan ke depan dalam satu daftar bertanggal, langsung bisa dibayar.
- **Profil**: foto, nama, tanggal lahir (umurnya dihitung otomatis), dan jenis kelamin. Semuanya opsional, ikut cadangan dan sinkron terenkripsi.
- **Tagihan & langganan**: biaya rutin per bulan dan per tahun, pembayaran berulang yang belum tercatat, dan yang harganya naik.
- **Bandingkan bulan** per kategori, dan **simulasi masa depan** (dana sekolah, pensiun, nabung rutin).
- **Gaji dicicil**: gaji yang dibayar bertahap (mis. 2 juta menjadi 800, 800, 400 ribu), lengkap dengan yang sudah dibayar, sisanya, dan pengingat cicilan berikutnya.
- **Arisan**: kocok pemenang, catat iuran dan uang yang didapat, salin giliran untuk grup.
- **Hitung sedekah**: dari pemasukan sebulan, berapa yang wajib (zakat penghasilan, nisab BAZNAS) dan berapa yang sukarela. Untuk sedekah, pilih persen dari pemasukan (2,5%, 5%, 10%, atau sendiri), lihat nominalnya, yang sudah diberikan bulan ini, dan sisanya.
- **Alat**: kalkulator **zakat** (harta, penghasilan, fitrah), ringkasan tag, bookmark.
- **Sinkronisasi (opsional)**: satu akun untuk HP, laptop, dan browser, terenkripsi ujung-ke-ujung, dengan kode pemulihan, ganti kata sandi sinkron, dan hapus akun dari aplikasi.
- **Bot Telegram (opsional)**: catat lewat chat ("makan 25rb") atau foto struk, cek `/saldo` dan `/budget`, serta ringkasan harian, peringatan anggaran, dan pengingat tagihan. Lihat [docs/telegram.md](docs/telegram.md).
- **Data**:
  - Catatan yang lebih dari setahun disimpan ringkas, supaya aplikasi tetap ringan setelah bertahun-tahun. Semuanya tetap ada di Riwayat dan tetap bisa diubah.
  - **Laporan PDF** bulanan/tahunan.
  - **Impor mutasi bank** dari e-statement PDF (termasuk yang berkata sandi), Excel, CSV, atau teks tempel. Dibaca di perangkat, catatan ganda dikenali, transfer antar dompet digabung, dan semua baris ditinjau sebelum disimpan.
  - **Impor CSV** dari aplikasi lain, ekspor **Excel (.xlsx)** dan CSV.
  - Cadangan ke berkas (`.zip` bila ada foto struk, `.json` bila tidak) atau Google Drive, **termasuk foto struk**, plus **cadangan otomatis harian** (5 salinan terakhir, tanpa foto) yang bisa dipulihkan langsung dari aplikasi. Isi cadangan diperiksa dulu sebelum dipulihkan, dan pemulihan bisa dibatalkan.
- **Keamanan & pengingat**:
  - PIN plus **sidik jari/wajah**, **kunci otomatis** yang bisa diatur, dan batas tebakan PIN.
  - **Layar kunci mengikuti tema**: lukisan, jam, salam, dan Cipi; di laptop PIN bisa diketik dari keyboard. Tidak menampilkan nama, nominal, atau catatan.
  - **Database terenkripsi AES-256** di HP dan desktop (kunci di Keystore/Keychain/keyring/Windows); data lama dipindahkan otomatis.
  - **Konfirmasi PIN** sebelum ekspor, pulihkan, hapus semua data, dan ganti kata sandi sinkron.
  - **Peringatan** bila catatan berisi PIN, kata sandi, atau nomor kartu.
  - **Notifikasi** pengingat mencatat harian (diam di hari yang sudah dicatat, dengan tombol **Tidak belanja**), serta pengingat H-1 untuk tagihan, utang, kartu kredit, paylater, dan arisan, dan laporan level di hari terakhir bulan (Android, iOS, macOS, Windows; di Linux selama aplikasi terbuka). Pengingat tagihan punya tombol **Sudah dibayar** dan **Ingatkan besok**.
- **Pembaruan**: aplikasi memberi tahu bila ada rilis baru, lalu mengunduh dan memasangnya langsung dari dalam aplikasi (Android, Linux .deb/.tar.gz, pemasang Windows). Versi .zip Windows dan perangkat lain diarahkan ke halaman unduhan.
- **Responsif**: kapsul navigasi mengambang di bawah pada HP; menu samping penuh dengan profil di aplikasi Windows dan Linux; kapsul tegak di kiri pada tablet dan web; pintasan keyboard (N = catat, Q = catat cepat, 1–5 = pindah tab) di semua layar lebar.

## Privasi dan sinkronisasi

| | Tanpa sinkron (bawaan) | Dengan sinkron |
|---|---|---|
| Lokasi data | Hanya di perangkat | Di perangkat + salinan terenkripsi di Supabase (Singapura) |
| Butuh akun / internet | Tidak | Email + kata sandi akun; internet saat sinkron |
| Yang bisa dibaca server | Tidak ada | Email, jumlah dan waktu ubah baris; **isi catatan tidak** |
| Foto struk | Di perangkat | Di perangkat, atau ikut tersinkron terenkripsi bila dinyalakan |
| Scan struk, biometrik, notifikasi | Di perangkat | Di perangkat |

- Tanpa iklan, pelacak, analitik, atau pelaporan crash pihak ketiga.
- Kebijakan lengkap dan cara menghapus data/akun: [PRIVACY.md](PRIVACY.md) (juga ada di **Pengaturan › Tentang & privasi**).
- Setup server, mitigasi lupa kata sandi, dan cara menguji: [docs/supabase.md](docs/supabase.md).

## Desain

- Huruf Figtree (OFL) dengan angka tabular untuk nominal.
- Ikon SVG buatan sendiri untuk kategori, dompet, dan fitur: 222 di `assets/ikon` dipakai semua tema dengan warna dan cetakan masing-masing, ditambah gambar khas di `assets/ikon-kertas` (lipatan origami), `assets/ikon-jepang` (benda Jepang), dan `assets/ikon-jawa` (benda Jawa); semuanya diubah menjadi `lib/core/icon_art.dart` oleh `tool/gen_icon_art.py`.
- Ikon Phosphor (MIT) dalam gaya regular, bold, dan fill untuk tombol kecil, dipaket sebagai font subset (`tool/gen_icons.py`).
- Tiga palet (`lib/core/theme.dart`) dengan kontras teks yang memenuhi WCAG AA, terang dan gelap. Gambarnya dibuat `tool/gen_seni.js`.

## Struktur

```
lib/
  core/        tema, format, ikon (ph.dart dihasilkan), AppScope
  data/        model, Repository (sembast, offline-first), seed, Vault (enkripsi)
  domain/      logika murni: periode, anggaran, saldo, wawasan, tagihan, target
  platform/    fitur platform; sync_core.dart = inti sinkron, sync.dart = akun
  ui/          shell responsif, layar, sheet editor
supabase/sync.sql                   skema server sinkron (tabel, RLS, hapus akun)
supabase/shared.sql                 skema buku bersama (anggota, undangan, RLS)
tool/gen_icon_art.py                generator ikon Catatku dari assets/ikon
tool/gen_icons.py                   generator ikon Phosphor
tool/audit_licenses.py              audit lisensi dependensi
tool/sync_test_server.sh            Postgres + PostgREST lokal untuk integration test
docs/prototype/index.html           prototipe HTML tahap desain
test/                               unit test logika dan widget
test/integration/                   integration test sinkron multi-perangkat
```

## Menjalankan

```bash
flutter pub get
flutter run
flutter test                      # unit + widget test
tool/coverage_check.sh            # setelah flutter test --coverage
```

Integration test sinkronisasi (butuh Docker):

```bash
tool/sync_test_server.sh start
SYNC_TEST_URL=http://localhost:3000 flutter test test/integration
```

## Build rilis

| Platform | Perintah |
|---|---|
| Android | `flutter build appbundle` (Play Store) |
| iOS | `flutter build ipa` (App Store, butuh macOS + akun Apple Developer) |
| Web | `flutter build web` (bisa dihosting di Vercel/Netlify) |
| Windows | `flutter build windows` |
| macOS | `flutter build macos` |
| Linux | `flutter build linux` lalu `tool/package_linux.sh vX.Y.Z` (.deb + .tar.gz) |

macOS dan iOS tidak dibangun di CI (menghemat kuota GitHub Actions); bangun manual di Mac bila perlu. Rilis ke App Store butuh akun Apple Developer.

## CI

- `ci.yml`: format, analisis, test + ambang coverage (total 40%, `lib/domain` + `lib/data` 85%), audit lisensi, integration test sinkron, lalu build web, Android, Linux, Windows.
- Dependabot memperbarui paket pub, GitHub Actions, dan Gradle.

## Dokumen

- [LICENSE](LICENSE): hak cipta penuh, semua hak dilindungi.
- [NOTICE.md](NOTICE.md): komponen pihak ketiga dan audit lisensi aset.
- [PRIVACY.md](PRIVACY.md): kebijakan privasi dan penghapusan data.
- [SECURITY.md](SECURITY.md): cara melaporkan celah keamanan.
- [CONTRIBUTING.md](CONTRIBUTING.md): panduan kontribusi.
