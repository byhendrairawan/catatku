# Catatku

Aplikasi catatan keuangan pribadi lintas platform: Android, iOS, web, Windows, macOS, dan Linux dari satu basis kode Flutter. Semua data tersimpan **hanya di perangkat** (privat dan offline). Tidak ada akun dan tidak ada server.

## Fitur

- **Beranda**: sisa uang bulan ini, batas aman belanja per hari, wawasan bulanan (proyeksi akhir bulan, perbandingan dengan bulan lalu, kategori terbesar), tagihan yang segera jatuh tempo, dan ringkasan anggaran.
- **Catatan**: pengeluaran, pendapatan, dan transfer. Keypad bisa menghitung (+ − × ÷), ada catatan, tanggal, jam, bookmark, dan tanda reimburse.
- **Rencana**:
  - Target tabungan dengan setoran/penarikan, tenggat, dan kebutuhan per bulan.
  - Utang & piutang dengan cicilan dan jatuh tempo.
  - Tagihan & langganan rutin beserta total biaya bulanan.
  - Anggaran per kategori.
- **Statistik**: donut per kategori, kalender, kurva, histogram, pencarian, dan perbandingan periode.
- **Dompet**: kekayaan bersih, aset & liabilitas, arus 30 hari, transfer.
- **Buku besar**: buku terpisah (pribadi, keluarga, bisnis) dan arsip.
- **Pengaturan**: tema terang/gelap, periode, kunci PIN, sembunyikan jumlah, ekspor CSV, cadangkan/pulihkan file JSON.
- **Responsif**: bilah bawah di HP; sidebar dan pintasan keyboard (N = catat, 1–5 = pindah tab) di tablet, desktop, dan web.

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
