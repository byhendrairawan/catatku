# Arsitektur

Celengin adalah satu aplikasi Flutter yang bekerja penuh tanpa internet. Server
(Supabase) hanya dipakai bila sinkronisasi, buku bersama, atau bot Telegram
dinyalakan.

## Lapisan

```
lib/
  main.dart    titik masuk
  core/        tema, ikon, format, dan AppScope (memberi Repository ke layar)
  domain/      hitungan dan aturan murni: anggaran, saldo, investasi, pajak, asisten
  data/        model, Repository, data awal, enkripsi
  platform/    kamera, notifikasi, berkas, sinkron, pembaruan, layanan luar
  ui/
    shell.dart kerangka: navigasi dan tab
    screens/   layar penuh
    sheets/    lembar yang dibuka dari bawah
    widgets/   bagian yang dipakai bersama
```

- **`domain/` tidak bergantung pada tampilan.** Semua angka uang dihitung di
  sini dan wajib punya tes. Satu angka punya satu fungsi; layar tidak
  menghitung ulang sendiri.
- **`data/repository.dart` satu-satunya pintu ke data.** Repository memuat
  semua tabel ke memori, menyimpan perubahan ke sembast, dan memberi tahu layar
  (`ChangeNotifier`).
- **`platform/` memisahkan perbedaan perangkat.** Berkas `x_io.dart` dan
  `x_web.dart` dipilih lewat impor bersyarat di `x.dart`.

## Data

- Model ada di `lib/data/models/`, disimpan sebagai JSON. Field baru
  disimpan di `Entity.extra` bila bisa, supaya tidak perlu migrasi.
- Nominal selalu bilangan bulat rupiah.
- Menghapus berarti memberi tanda `deleted`, supaya perangkat lain ikut
  menghapus saat sinkron. Tempat sampah menampilkan catatan bertanda itu.
- Catatan lebih dari setahun dipadatkan per bulan (`lib/data/txn_pack.dart`).
- Berkas database dienkripsi AES-256-GCM (`db_crypto.dart`), kuncinya di
  penyimpanan aman milik sistem.

## Tes

```
test/
  logika/       hitungan dan data, tanpa layar
  layar/        layar dan alur pemakaian
  rilis/        penjaga perbaikan dan fitur per versi, supaya bug lama tidak kembali
  ocr/          pembaca struk dengan foto sungguhan (butuh mesin OCR, jalan di CI)
  integration/  sinkron dengan database sungguhan (butuh Docker)
  fixtures/     data dan foto contoh
```

## Sinkronisasi

`lib/platform/sync_core.dart` berisi inti yang bisa dites tanpa server,
`lib/platform/sync.dart` mengurus akun. Tiap baris dienkripsi `Vault` sebelum
dikirim, jadi server hanya menyimpan teks acak. Rinciannya di
[supabase.md](supabase.md).

## Desain

- Huruf Figtree (OFL) dengan angka tabular untuk nominal.
- Ikon SVG buatan sendiri untuk kategori, dompet, dan fitur: 222 di `assets/ikon` dipakai semua tema dengan warna dan cetakan masing-masing, ditambah gambar khas di `assets/ikon-kertas` (lipatan origami), `assets/ikon-jepang` (benda Jepang), dan `assets/ikon-jawa` (benda Jawa); semuanya diubah menjadi `lib/core/icon_art.dart` oleh `tool/gen_icon_art.py`.
- Ikon Phosphor (MIT) dalam gaya regular, bold, dan fill untuk tombol kecil, dipaket sebagai font subset (`tool/gen_icons.py`).
- Tiga palet (`lib/core/theme.dart`) dengan kontras teks yang memenuhi WCAG AA, terang dan gelap. Gambarnya dibuat `tool/gen_seni.js`.

## Berkas yang dihasilkan alat

Jangan diedit dengan tangan; jalankan alatnya.

| Berkas | Alat |
|---|---|
| `lib/core/ph.dart`, `assets/fonts/Phosphor*.ttf` | `tool/gen_icons.py` |
| `lib/core/icon_art.dart` | `tool/gen_icon_art.py` |
| `assets/fonts/Figtree-*`, `StrukMono-*`, `Judul*` | `tool/gen_fonts.py` |
| `assets/seni/` | `tool/gen_seni.js` |
| `assets/emoji/` | `tool/gen_emoji.py` |
| `assets/lottie/` | `tool/gen_lottie.py` |
| Logo dan ikon aplikasi | `tool/gen_logo.js`, `tool/gen_app_icons.js` |
| Kata kunci bot Telegram | `tool/gen_bot_keywords.py` |
| `docs/lisensi-dependensi.md` | `tool/audit_licenses.py` |
