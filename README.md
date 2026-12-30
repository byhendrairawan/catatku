# Celengin

[![CI](https://github.com/byhendrairawan/catatku/actions/workflows/ci.yml/badge.svg)](https://github.com/byhendrairawan/catatku/actions/workflows/ci.yml)
[![Rilis terbaru](https://img.shields.io/github/v/release/byhendrairawan/catatku?label=rilis)](https://github.com/byhendrairawan/catatku/releases/latest)

Aplikasi catatan keuangan pribadi untuk Android, Windows, Linux, web, iOS, dan macOS, dari satu basis kode Flutter.

**Offline lebih dulu, sinkron bila Anda mau.** Secara bawaan semua data tersimpan hanya di perangkat, tanpa akun dan tanpa server. Tidak ada iklan, pelacak, atau analitik.

![Beranda, Statistik, dan Dompet Celengin dalam tiga tema: Lukisan kertas, Lukisan Jepang, dan Batik Jawa](docs/gambar/layar.webp)

## Unduh

Semua berkas ada di [halaman rilis terbaru](https://github.com/byhendrairawan/catatku/releases/latest).

| Perangkat | Berkas |
|---|---|
| Android (2017 ke atas) | `Celengin-…-arm64-v8a.apk` |
| Android lain | `Celengin-….apk`, cocok untuk semua HP |
| Windows 10/11 | `Celengin-…-windows-setup.exe` |
| Linux Mint, Ubuntu, Debian | `celengin_…_amd64.deb` |
| Linux lain | `Celengin-…-linux-x64.tar.gz` |

Versi iOS dan macOS belum dirilis; keduanya bisa dibangun sendiri di Mac.

## Fitur utama

- **Mencatat cepat**: teks ("makan siang 25rb"), suara, foto struk, notifikasi bank, atau keypad kalkulator.
- **Batas aman belanja per hari**, anggaran, tagihan dan langganan, target tabungan, utang dan piutang, serta reimburse.
- **Dompet lengkap**: tunai, bank, e-wallet, e-money, kartu kredit, paylater, dan investasi, dengan grafik kekayaan bersih.
- **Asisten** yang menjawab dari seluruh riwayat dan menjalankan perintah setelah disetujui.
- **Impor mutasi bank** dari PDF, Excel, atau CSV, dibaca di perangkat. Ekspor ke Excel, CSV, dan PDF.
- **Khas Indonesia**: arisan, zakat dan sedekah, kas bersama, rekap SPT Tahunan, dan pajak UMKM.
- **Usaha**: kasir, nota, stok, dan laba rugi.
- **Buku bersama** untuk pasangan atau keluarga, terenkripsi.
- **Aman**: PIN, sidik jari atau wajah, dan database terenkripsi di HP dan desktop.

Daftar lengkapnya di [docs/fitur.md](docs/fitur.md), perubahan tiap versi di [CHANGELOG.md](CHANGELOG.md).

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

## Untuk pengembang

Butuh Flutter **stable** terbaru.

```bash
flutter pub get
flutter run                       # atau: flutter run -d linux
flutter test                      # unit dan widget test
```

| Folder | Isi |
|---|---|
| `lib/domain/` | Hitungan dan aturan tanpa tampilan |
| `lib/data/` | Model, penyimpanan lokal, enkripsi |
| `lib/platform/` | Yang bergantung pada perangkat atau layanan luar |
| `lib/ui/` | Layar, lembar isian, dan widget |
| `lib/core/` | Tema, ikon, format angka dan tanggal |
| `supabase/` | Skema server sinkron dan bot Telegram |
| `tool/` | Pembuat aset, pengemas rilis, dan pemeriksaan |

- [docs/arsitektur.md](docs/arsitektur.md): susunan kode dan aturan pentingnya.
- [docs/rilis.md](docs/rilis.md): cara membangun dan merilis.
- [CONTRIBUTING.md](CONTRIBUTING.md): pemeriksaan sebelum membuka pull request.
- [docs/](docs/README.md): semua dokumen lain.

## Lisensi

Hak cipta penuh, semua hak dilindungi: lihat [LICENSE](LICENSE). Komponen pihak ketiga tercantum di [NOTICE.md](NOTICE.md), kebijakan privasi di [PRIVACY.md](PRIVACY.md), dan cara melaporkan celah keamanan di [SECURITY.md](SECURITY.md).
