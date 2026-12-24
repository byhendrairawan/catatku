# Kebijakan Keamanan

## Versi yang didukung

Perbaikan keamanan hanya dibuat untuk **rilis terbaru** di
[GitHub Releases](../../releases). Perbarui aplikasi sebelum melapor.

## Melaporkan celah keamanan

**Jangan** buka issue publik untuk celah keamanan.

1. Hubungi pemilik repositori [@byhendrairawan](https://github.com/byhendrairawan)
   secara pribadi. Bila repositori ini dibuat publik, pakai juga fitur
   **Report a vulnerability** di tab *Security* (GitHub Private Vulnerability
   Reporting).
2. Sertakan: versi aplikasi dan platform, langkah reproduksi, dampak yang
   Anda perkirakan, dan bukti konsep bila ada.
3. Mohon tidak mengakses, mengubah, atau menghapus data pengguna lain saat
   menguji. Uji dengan akun Anda sendiri.

Target tanggapan: konfirmasi diterima dalam 3 hari, penilaian awal dalam
7 hari, dan perbaikan untuk celah berat secepatnya (biasanya kurang dari
30 hari). Pelapor akan disebut di catatan rilis bila bersedia.

## Ruang lingkup

Termasuk:

- Enkripsi sinkronisasi (`lib/data/vault.dart`, `lib/platform/sync.dart`):
  kebocoran isi catatan, kunci, atau kata sandi sinkron.
- Kebijakan Row Level Security di `supabase/sync.sql` dan fungsi
  `delete_my_account`: akses ke baris milik akun lain.
- Kunci aplikasi (PIN/biometrik) yang bisa dilewati.
- Berkas cadangan, impor CSV/JSON, atau nota PDF yang bisa dipakai untuk
  menjalankan kode atau merusak data.
- Rantai build dan rilis (`.github/workflows/`).

Tidak termasuk:

- Kunci *publishable* Supabase di `lib/platform/sync.dart`. Kunci ini memang
  publik; keamanan bergantung pada RLS dan enkripsi di perangkat.
- Akses fisik ke perangkat yang sudah terbuka kuncinya, atau perangkat yang
  di-root/jailbreak.
- Serangan tebak kata sandi terhadap kata sandi sinkron yang lemah (aplikasi
  mewajibkan minimal 8 karakter; pakai frasa yang panjang).
- Laporan pemindai otomatis tanpa dampak nyata.

## Model keamanan singkat

- Data lokal dienkripsi AES-256-GCM. Kuncinya disimpan di penyimpanan aman
  sistem operasi (Keystore, Keychain, Credential Manager, libsecret).
  Cadangan harian otomatis di perangkat **tidak** dienkripsi supaya tetap bisa
  dipulihkan bila kunci itu hilang. Di Linux dan macOS foldernya hanya bisa
  dibuka oleh akun pemakai perangkat.
- Kunci aplikasi menutup semua lembar dan dialog yang sedang terbuka. Salah
  PIN berulang kali memicu jeda yang tidak bisa dilewati dengan mengubah jam.
- Menghubungkan Google Drive, bot Telegram, dan akun sinkron meminta PIN lagi
  bila kunci aplikasi aktif.
- Sinkronisasi: kunci = PBKDF2-HMAC-SHA256(kata sandi sinkron, salt acak
  16 byte, 150.000 putaran) → AES-256-GCM per baris dengan nonce acak.
  Kunci tersimpan lokal setelah dibuka supaya tidak perlu diketik ulang.
- Metadata yang terlihat server: nama tabel, id acak baris, waktu ubah,
  email akun. Rinciannya di [PRIVACY.md](PRIVACY.md).
