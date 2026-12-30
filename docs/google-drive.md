# Cadangan ke Google Drive

Celengin bisa menyimpan satu salinan data per hari ke Google Drive pengguna
(folder **Celengin Cadangan**, 14 salinan terakhir ditambah satu
per hari dan satu per bulan untuk yang lebih lama, format `.json.gz`).
Fitur ini opsional dan terpisah dari sinkronisasi Supabase.

## Cara kerja

- Login memakai **OAuth device flow** Google: aplikasi menampilkan kode,
  pengguna membuka `google.com/device` di HP/laptop mana pun lalu mengetik
  kode itu. Alur ini sama di Android, Linux, Windows, dan macOS tanpa plugin
  per platform. Versi web tidak mendukungnya.
- Cakupan izin hanya `drive.file` (+ `email` untuk menampilkan nama akun):
  aplikasi **hanya bisa melihat berkas yang ia buat sendiri**, bukan isi
  Drive lainnya.
- Token penyegar disimpan di database lokal yang terenkripsi
  (`Settings.extra['gd_refresh']`) dan tidak ikut cadangan JSON maupun sinkron.
- Cadangan berjalan otomatis saat aplikasi dibuka atau saat tanggal berganti,
  paling banyak sekali sehari. Yang gagal dicoba lagi setiap 30 menit selama
  aplikasi terbuka. Bisa juga lewat **Cadangkan sekarang**.
- Pulihkan: pilih salah satu cadangan di daftar. Data dengan id yang sama
  ditimpa; catatan yang lebih baru tetap ada.
- Kode: `lib/platform/gdrive.dart`, `lib/ui/sheets/drive_sheet.dart`,
  `runDriveBackup()` di `lib/platform/services.dart`, tes di
  `test/gdrive_test.dart`.

## Menyiapkan Client ID (sekali, gratis)

1. Buka [Google Cloud Console](https://console.cloud.google.com/) dan buat
   proyek baru, mis. `catatku`.
2. **APIs & Services › Library**: aktifkan **Google Drive API**.
3. **Google Auth Platform › Branding** (dulu *OAuth consent screen*): isi nama
   aplikasi `Celengin`, email dukungan, dan email developer. Jenis pengguna
   **External**.
4. **Data access**: tambahkan cakupan `.../auth/drive.file`. Cakupan ini
   *non-sensitive*, jadi tidak perlu verifikasi Google.
5. **Audience**: tekan **Publish app** (status *In production*). Kalau tetap
   *Testing*, Google mencabut izin setiap 7 hari dan cadangan otomatis akan
   berhenti.
6. **Clients › Create client** › jenis **TVs and Limited Input devices** ›
   beri nama › **Create**. Salin *Client ID* dan *Client secret*.
   (Untuk aplikasi terpasang, Google menyatakan *client secret* ini bukan
   rahasia sungguhan.)
7. Pakai di aplikasi dengan salah satu cara:
   - **Untuk rilis:** di GitHub › Settings › Secrets and variables › Actions,
     tambahkan `GDRIVE_CLIENT_ID` dan `GDRIVE_CLIENT_SECRET`. Workflow
     `release.yml` meneruskannya lewat `--dart-define`, jadi pengguna tinggal
     menekan **Hubungkan Google Drive**.
   - **Tanpa build ulang:** di aplikasi, Pengaturan › Cadangan Google Drive ›
     *Pengaturan lanjutan*, tempel Client ID dan Client secret.
