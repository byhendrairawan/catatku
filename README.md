# Catatku

Aplikasi catatan keuangan lintas platform: Android, iOS, web, Windows, macOS, dan Linux dari satu basis kode Flutter. Datanya disimpan di perangkat dulu (bisa dipakai offline), lalu disinkronkan antar perangkat lewat Supabase.

Fungsinya mengikuti aplikasi pencatat keuangan populer (catatan harian, anggaran, buku besar, statistik, akun), dengan nama, maskot, warna, dan ikon sendiri.

## Fitur

- **Catatan**: pengeluaran, pendapatan, dan transfer antar akun. Keypad bisa menghitung (+ − × ÷), ada catatan, tanggal, jam, bookmark, dan tanda reimburse.
- **Buku besar**: buku terpisah (pribadi, keluarga, liburan, bisnis), arsip, dan tampilan semua buku.
- **Anggaran**: siklus harian, mingguan, bulanan, tahunan, atau kustom; batas per kategori; peringatan di 80% dan 100%.
- **Statistik**: donut per kategori, kalender harian, kurva, histogram, pencarian, dan perbandingan dengan periode lalu.
- **Akun**: aset dan liabilitas, saldo otomatis, grafik 30 hari, transfer.
- **Transaksi berulang**: dibuat otomatis saat jatuh tempo (tanggal 31 tetap akhir bulan).
- **Pengaturan**: tema terang/gelap, tanggal mulai bulan, hari pertama minggu, simbol mata uang, kunci PIN, sembunyikan jumlah, ekspor CSV, cadangkan/pulihkan JSON.
- **Sinkronisasi**: masuk dengan kode OTP email, push/pull berdasarkan `updated_at`, realtime antar perangkat, aturan RLS untuk buku bersama.
- **Responsif**: navigasi bawah + tombol pensil di HP; sidebar dan pintasan keyboard (N = catat, 1–4 = pindah tab) di tablet/desktop/web.

## Struktur

```
lib/
  core/        tema, format angka/tanggal, ikon, AppScope
  data/        model, Repository (sembast, offline-first), seed, SyncService (Supabase)
  domain/      logika murni: periode, anggaran, saldo, ekspresi keypad, berulang
  ui/          shell responsif, layar (Catatan, Statistik, Akun, Saya), sheet editor
supabase/migrations/0001_init.sql   skema, trigger, RLS, realtime
docs/prototype/index.html           prototipe HTML tahap desain
test/                               unit test logika & sinkron
```

## Menjalankan

```bash
flutter pub get
flutter run                 # mode lokal (tanpa sinkron)
flutter test
```

### Mengaktifkan sinkronisasi

1. Buat proyek di [Supabase](https://supabase.com), lalu jalankan `supabase/migrations/0001_init.sql` di SQL editor (atau `supabase db push`).
2. Di Authentication → Providers, aktifkan Email. Ubah template email "Magic Link" agar menampilkan `{{ .Token }}` (kode 6 digit).
3. Jalankan dengan kunci proyek:

```bash
flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=<publishable key>
```

## Build rilis

| Platform | Perintah |
|---|---|
| Android | `flutter build appbundle` (Play Store) |
| iOS | `flutter build ipa` (App Store, butuh macOS + akun Apple Developer) |
| Web | `flutter build web` (bisa dihosting di Vercel/Netlify) |
| Windows | `flutter build windows` |
| macOS | `flutter build macos` |
| Linux | `flutter build linux` |
