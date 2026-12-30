# NOTICE: komponen pihak ketiga

Celengin (hak cipta © 2026 Hendra Irawan, lihat [LICENSE](LICENSE)) memakai
komponen pihak ketiga berikut. Masing-masing tetap tunduk pada lisensinya.
Di aplikasi, daftar lengkap teks lisensi bisa dibuka di
**Pengaturan › Tentang › Lisensi**.

## Aset yang dipaket di aplikasi

| Aset | Lokasi | Pemilik / sumber | Lisensi | Catatan |
|---|---|---|---|---|
| Huruf Figtree (400–700) | `assets/fonts/Figtree-*.ttf` | The Figtree Project Authors ([erikdkennedy](https://github.com/erikdkennedy/figtree)) | SIL Open Font License 1.1 | Diubah oleh `tool/gen_fonts.py`: diperbesar 5%, angka selebar jadi bawaan, tanda ฿ dan ₩ ditambahkan. Teks lisensi: `assets/fonts/OFL-Figtree.txt`. Boleh dipaket dan dipakai komersial; tidak boleh dijual tersendiri. |
| Huruf Struk Mono (400, 600) | `assets/fonts/StrukMono-*.ttf` | Subset IBM Plex Mono, Copyright © 2017 IBM Corp. ([google/fonts](https://github.com/google/fonts/tree/main/ofl/ibmplexmono)) | SIL Open Font License 1.1 | Dipakai di struk bulanan. Diganti nama karena "Plex" adalah nama terlindung (Reserved Font Name). Teks lisensi: `assets/fonts/OFL-IBMPlexMono.txt`. |
| Huruf JudulJepang | `assets/fonts/JudulJepang.ttf` | Subset Zen Antique Soft, The Zen Antique Project Authors ([google/fonts](https://github.com/google/fonts/tree/main/ofl/zenantiquesoft)) | SIL Open Font License 1.1 | Huruf judul tema Lukisan Jepang, dibuat `tool/gen_fonts.py`. Teks lisensi: `assets/fonts/OFL-JudulJepang.txt`. |
| Huruf JudulJawa | `assets/fonts/JudulJawa.ttf` | Subset Almendra, Copyright © 2011-2012 Ana Sanfelippo ([google/fonts](https://github.com/google/fonts/tree/main/ofl/almendra)) | SIL Open Font License 1.1 | Huruf judul tema Batik Jawa, dibuat `tool/gen_fonts.py`. Diganti nama karena "Almendra" adalah nama terlindung (Reserved Font Name). Teks lisensi: `assets/fonts/OFL-JudulJawa.txt`. |
| Lukisan latar semua tema | `assets/seni/*.webp` | Dibuat untuk Celengin | Milik Celengin (LICENSE) | Digambar dengan kode oleh `tool/gen_seni.js`, `tool/seni_jepang.js`, dan `tool/seni_jawa.js`; tidak ada gambar stok dan tidak disalin dari cetakan mana pun. |
| Ikon Phosphor (regular, bold, fill) | `assets/fonts/Phosphor*.ttf` | Phosphor Icons ([phosphor-icons/core](https://github.com/phosphor-icons/core)) | MIT | Font subset dibuat `tool/gen_icons.py`. Teks lisensi: `assets/fonts/LICENSE-Phosphor.txt`. |
| Emoji 3D Fluent (226 berkas) | `assets/emoji/*.webp` | Microsoft ([fluentui-emoji](https://github.com/microsoft/fluentui-emoji)), diambil dari paket npm `@lobehub/fluent-emoji-3d` | MIT | Dipakai untuk gaya ikon "Emoji 3D". Disalin dengan `tool/gen_emoji.py`. Teks lisensi: `assets/emoji/LICENSE-FluentEmoji.txt`. |
| Efek suara (koin, hore, pop) | `assets/sfx/*.wav` | Kenney ([Interface Sounds](https://kenney.nl/assets/interface-sounds)): glass_001, confirmation_004, drop_002, diubah ke mono 22 kHz | CC0 1.0 (domain publik) | Tidak wajib atribusi; tetap dicantumkan. Teks: `assets/sfx/LICENSE-Kenney.txt`. |
| Animasi Lottie (koin, kilau, kelip) | `assets/lottie/*.json` | Dibuat sendiri untuk Celengin oleh `tool/gen_lottie.py` | Milik Celengin (lihat LICENSE) | Tidak memakai aset LottieFiles. |
| Logo bank, e-wallet, dan e-money (33 berkas) | `assets/banks/*.png` | Koleksi [idn-finlogos](https://github.com/hafidznoor/idn-finlogos) oleh Hafidz Noor Fauzi; merek milik masing-masing bank/penyedia | **CC BY-NC 4.0** (non-komersial) + hak merek dagang | Hanya untuk pemakaian pribadi. **Wajib diganti atau dihapus** sebelum rilis ke toko aplikasi atau monetisasi. Detail: [docs/logo-bank.md](docs/logo-bank.md). |
| Ikon Celengin | `assets/ikon/*.svg`, `assets/ikon-kertas/*.svg`, `assets/ikon-jepang/*.svg`, `assets/ikon-jawa/*.svg`, `lib/core/icon_art.dart` | Dibuat untuk Celengin | Milik Celengin (LICENSE) | Digambar sendiri; versi Dart dihasilkan `tool/gen_icon_art.py`. |
| Logo Celengin | `assets/brand/logo.svg`, `logo-1024.png`, ikon platform | Dibuat untuk Celengin | Milik Celengin (LICENSE) | Ikon semua platform dihasilkan `tool/gen_logo.js`. |
| Maskot "Cipi" | `lib/ui/widgets/mascot.dart` (digambar dengan kode) | Dibuat untuk Celengin | Milik Celengin (LICENSE) | Desain sendiri, bukan turunan maskot aplikasi lain. |
| Ikon khas Indonesia (galon, elpiji, helm ojek, token listrik, amplop, ketupat, arisan, asisten) | `lib/core/drawn_icons.dart` (digambar dengan kode) | Dibuat untuk Celengin | Milik Celengin (LICENSE) | Gambar sendiri mengikuti ukuran garis Phosphor; tidak menyalin bentuk ikon lain. |
| Ilustrasi kategori, grafik | Digambar dengan kode di `lib/ui/` | Dibuat untuk Celengin | Milik Celengin (LICENSE) | Tidak ada gambar stok. |

Tidak ada aset dari aplikasi "Meow: Catatan Keuangan" atau aplikasi lain yang
disalin. Aplikasi open source yang dipelajari sebatas ide fitur tercantum di
[docs/referensi.md](docs/referensi.md).

## Paket pustaka (Dart/Flutter)

176 paket dari pub.dev, semuanya berlisensi permisif: BSD-3-Clause, MIT,
Apache-2.0, BSD-2-Clause, dan satu MPL-2.0 (`dbus`, dipakai plugin Linux,
tidak diubah; kode sumbernya tersedia di pub.dev). Tidak ada GPL/AGPL/LGPL.
Daftar per paket: [docs/lisensi-dependensi.md](docs/lisensi-dependensi.md),
dibuat ulang dengan `python3 tool/audit_licenses.py` dan diperiksa di CI.

Paket langsung yang paling penting:

| Paket | Lisensi | Untuk |
|---|---|---|
| Flutter SDK, material_ui | BSD-3-Clause | Kerangka aplikasi |
| sembast, sembast_web | BSD-3-Clause | Basis data lokal |
| supabase_flutter | MIT | Sinkronisasi (opsional) |
| cryptography | Apache-2.0 | Enkripsi AES-256-GCM dan PBKDF2 |
| pdf | Apache-2.0 | Laporan dan nota PDF |
| google_mlkit_text_recognition | MIT (plugin) | Scan struk di HP |
| speech_to_text | BSD-3-Clause | Catat suara |
| mobile_scanner | BSD-3-Clause | Pindai barcode dengan kamera |
| flutter_local_notifications, local_auth, image_picker, file_picker, share_plus, url_launcher, home_widget | BSD-3-Clause / Apache-2.0 / MIT | Fitur platform |

## Komponen native dan layanan

| Komponen | Lisensi / ketentuan | Catatan |
|---|---|---|
| Google ML Kit Text Recognition (Android/iOS) | [Ketentuan Layanan ML Kit](https://developers.google.com/ml-kit/terms) | Berjalan di perangkat. Gambar struk tidak dikirim ke Google. |
| [ONNX Runtime](https://github.com/microsoft/onnxruntime) 1.20.1 (Windows dan Linux) | MIT | Menjalankan model pembaca struk. Lisensi lengkapnya ikut di folder `data/ocr/onnxruntime` aplikasi. |
| Model [PaddleOCR](https://github.com/PaddlePaddle/PaddleOCR) PP-OCRv3 dan PP-OCRv4 (Windows dan Linux) | Apache-2.0 | Diperkecil dengan `tool/gen_ocr_models.py`: hanya huruf Latin, bobot float16. Lisensinya ikut di `data/ocr`. |
| Google ML Kit Barcode Scanning (Android, lewat Layanan Google Play) | [Ketentuan Layanan ML Kit](https://developers.google.com/ml-kit/terms) | Berjalan di perangkat. Di iOS dan macOS dipakai Apple Vision. |
| [Frankfurter](https://frankfurter.dev) | Layanan gratis tanpa kunci | Kurs dan harga emas dunia, hanya bila diminta. |
| Pengenal suara sistem (Android, iOS, macOS, Windows, peramban) | Ketentuan pembuat perangkat | Hanya saat Catat suara dipakai. Suaranya bisa diproses di server pembuatnya. |
| Mesin Flutter dan pustaka pihak ketiganya (Skia, ICU, dll.) | BSD-3-Clause dan lainnya | Tercantum otomatis di halaman Lisensi aplikasi. |
| Supabase (server sinkron) | [Ketentuan Supabase](https://supabase.com/terms) | Hanya bila sinkronisasi diaktifkan. Lihat [PRIVACY.md](PRIVACY.md). |
| Inno Setup (pembuat pemasang Windows, hanya saat build) | [Lisensi Inno Setup](https://jrsoftware.org/files/is/license.txt) | Tidak ikut dipaket sebagai pustaka. |

## Alat dan berkas pengembangan

- `docs/prototype/index.html` memuat huruf Nunito dari Google Fonts (OFL)
  lewat internet saat dibuka; tidak dipaket di aplikasi.
- `tool/gen_logo.js` memakai Playwright (Apache-2.0) dan `tool/gen_icons.py`
  memakai fontTools (MIT) saat membuat aset. Keduanya tidak dipaket.
