# Catatku

Aplikasi catatan keuangan pribadi lintas platform: Android, iOS, web, Windows, macOS, dan Linux dari satu basis kode Flutter. Semua data tersimpan **hanya di perangkat** (privat dan offline). Tidak ada akun dan tidak ada server.

## Fitur

- **Beranda**: sisa uang bulan ini, batas aman belanja per hari, insight bulanan, tagihan terdekat, ringkasan anggaran, dan hari tanpa belanja.
- **Catat**:
  - **Scan struk otomatis** di HP: foto struk, lalu total, tanggal, dan nama toko terisi sendiri (dibaca di perangkat, tanpa internet).
  - Pengeluaran, pemasukan, dan transfer, dengan keypad kalkulator.
  - **Catat cepat** dari teks ("makan siang 25rb", "gaji 8jt"). Tekan lama tombol +, atau tombol Q di desktop.
  - **Split** satu transaksi ke beberapa kategori, **#tag** di catatan, **mata uang asing** dengan kurs, dan **foto struk**.
- **Rencana**: target tabungan, utang & piutang, tagihan & langganan, anggaran (bisa **bergulir**), dan **reimburse**.
  - **Tantangan hemat** (hari tanpa belanja, batas kategori, batas harian, sisihkan uang), **rangkaian hari mencatat**, dan 12 **lencana**.
  - Reimburse tidak dihitung ke statistik pribadi.
  - Saat ditandai diganti, uang masuknya tercatat otomatis.
- **Dompet**:
  - Jenis akun: tunai, bank, e-wallet, investasi, kartu kredit, dan paylater, dengan pilihan cepat bank/e-wallet Indonesia.
  - **Grafik kekayaan bersih** 12 bulan.
  - Kartu kredit dengan limit, tanggal cetak tagihan, dan jatuh tempo.
- **Statistik**: donut pengeluaran dan **pemasukan per sumber**, kalender, kurva, histogram, dan pencarian.
- **Alat**: kalkulator **zakat maal**, ringkasan tag, bookmark.
- **Data**:
  - **Laporan PDF** bulanan/tahunan.
  - **Impor CSV** mutasi bank/e-wallet, ekspor **Excel (.xlsx)** dan CSV.
  - Cadangan ke berkas JSON, plus **cadangan otomatis harian** (5 salinan terakhir).
- **Keamanan & pengingat**:
  - PIN plus **sidik jari/wajah**, **kunci otomatis** yang bisa diatur, dan batas tebakan PIN.
  - **Database terenkripsi AES-256** di HP dan desktop (kunci di Keystore/Keychain/keyring/Windows); data lama dipindahkan otomatis.
  - **Konfirmasi PIN** sebelum ekspor, pulihkan, hapus semua data, dan ganti kata sandi sinkron.
  - **Peringatan** bila catatan berisi PIN, kata sandi, atau nomor kartu.
  - **Notifikasi** pengingat mencatat harian, serta pengingat H-1 untuk tagihan dan utang (Android/iOS/macOS).
- **Responsif**: bilah bawah di HP; sidebar dan pintasan keyboard (N = catat, Q = catat cepat, 1–5 = pindah tab) di tablet, desktop, dan web.

## Desain

- Huruf Plus Jakarta Sans (OFL) dengan angka tabular untuk nominal.
- Ikon Phosphor (MIT) dalam gaya duotone, regular, bold, dan fill, dipaket sebagai font subset (`tool/gen_icons.py`).
- Palet hijau zamrud tua dengan kontras teks yang memenuhi WCAG AA, plus mode gelap.

## Struktur

```
lib/
  core/        tema, format, ikon (ph.dart dihasilkan), AppScope
  data/        model, Repository (sembast, offline-first), seed
  domain/      logika murni: periode, anggaran, saldo, wawasan, tagihan, target
  ui/          shell responsif, layar, sheet editor
tool/gen_icons.py                   generator ikon Phosphor
docs/prototype/index.html           prototipe HTML tahap desain
test/                               unit test logika
```

## Menjalankan

```bash
flutter pub get
flutter run
flutter test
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
