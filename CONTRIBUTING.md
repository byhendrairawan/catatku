# Panduan Kontribusi

Terima kasih sudah mau membantu Celengin. Repositori ini berlisensi hak cipta
penuh (lihat [LICENSE](LICENSE)): kontribusi diterima atas undangan pemilik,
dan dengan mengirim perubahan Anda setuju hak cipta atas perubahan itu
dialihkan ke pemilik proyek.

## Persiapan

- Flutter **stable** terbaru (proyek memakai `package:material_ui`).
- Linux: `clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev
  libunwind-dev libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev`.
- Docker (opsional) untuk integration test sinkronisasi.

```bash
flutter pub get
flutter run -d linux        # atau chrome, windows, macos, android
```

## Sebelum membuka pull request

Jalankan pemeriksaan yang sama dengan CI:

```bash
dart format --set-exit-if-changed lib test
flutter analyze
flutter test --coverage
tool/coverage_check.sh          # ambang: total 40%, lib/domain + lib/data 85%
python3 tool/audit_licenses.py --check
```

Integration test sinkronisasi (butuh Docker):

```bash
tool/sync_test_server.sh start
SYNC_TEST_URL=http://localhost:3000 flutter test test/integration
tool/sync_test_server.sh stop
```

## Gaya kode

Susunan foldernya dijelaskan di [docs/arsitektur.md](docs/arsitektur.md).

- Logika murni (perhitungan, aturan) di `lib/domain/` dan wajib ada unit
  test. Coverage lapisan logika dijaga minimal 85%.
- Tes baru ditaruh di `test/logika/` (tanpa layar) atau `test/layar/`, dengan
  nama menurut fiturnya, bukan nomor versinya.
- Satu berkas untuk satu urusan. Bila sebuah berkas mulai memuat beberapa
  lembar atau fitur, pecah menurut fiturnya.
- Akses data lewat `Repository` (`lib/data/`). Field baru disimpan di
  `extra` bila memungkinkan supaya tidak perlu migrasi skema.
- Teks antarmuka, komentar, dan pesan commit berbahasa Indonesia yang
  jelas. Hindari istilah teknis di teks yang dilihat pengguna.
- Ikon dari Phosphor lewat `lib/core/ph.dart` (jalankan `tool/gen_icons.py`
  bila menambah ikon). Jangan menambah paket `phosphor_flutter` karena
  merusak build web.
- Warna dari tema (`context.c`), jangan angka warna langsung di layar.

## Aset dan lisensi

- Jangan menambah gambar, huruf, ikon, atau suara tanpa mencatat sumber dan
  lisensinya di [NOTICE.md](NOTICE.md).
- Hanya lisensi permisif (MIT, BSD, Apache-2.0, OFL, MPL-2.0 tanpa
  modifikasi). GPL/AGPL/LGPL ditolak oleh `tool/audit_licenses.py` di CI.
- Jangan menyalin aset atau teks dari aplikasi lain, termasuk aplikasi yang
  menjadi inspirasi.
- Aset non-komersial (mis. logo bank CC BY-NC) harus ditandai jelas dan
  diganti sebelum rilis komersial.

## Data dan privasi

- Jangan menambah analitik, pelacak, atau iklan.
- Data baru yang ikut sinkron harus tetap lewat `Vault` (terenkripsi).
- Perubahan pada pengumpulan data wajib memperbarui [PRIVACY.md](PRIVACY.md).
  Aplikasi membaca berkas itu langsung, jadi teksnya otomatis ikut.
- Perubahan skema server ditulis di `supabase/sync.sql` (idempoten, aman
  dijalankan ulang) dan dicatat di [docs/supabase.md](docs/supabase.md).

## Pesan commit dan PR

- Satu PR untuk satu tujuan. Jelaskan apa yang berubah bagi pengguna dan
  cara mengujinya.
- Catat perubahan yang terasa bagi pengguna di [CHANGELOG.md](CHANGELOG.md),
  bagian **Belum dirilis**.
- Naikkan versi hanya saat menyiapkan rilis: [docs/rilis.md](docs/rilis.md).

## Melaporkan bug

Buka issue dengan versi aplikasi, platform, langkah reproduksi, dan
tangkapan layar bila ada. Untuk celah keamanan, ikuti
[SECURITY.md](SECURITY.md).
