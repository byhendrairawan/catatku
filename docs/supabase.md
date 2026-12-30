# Sinkronisasi dengan Supabase

Sinkronisasi bersifat **opsional**. Tanpa akun, Celengin sepenuhnya offline.
Dokumen ini menjelaskan cara kerja, cara menyiapkan server sendiri, dan cara
menangani kata sandi yang hilang.

## Cara kerja singkat

```
Perangkat A                         Supabase (Postgres + Auth)       Perangkat B
catatan ──► JSON ──► AES-256-GCM ──► vault_items (blob acak) ──► dekripsi ──► catatan
            kunci = PBKDF2(kata sandi sinkron, salt, 150.000 putaran)
```

- **Dua kata sandi berbeda:**
  - *Kata sandi akun* (email + kata sandi) untuk masuk ke Supabase Auth.
    Bisa diatur ulang lewat email.
  - *Kata sandi sinkron* untuk mengenkripsi isi catatan. **Tidak pernah
    dikirim ke server** dan tidak bisa diatur ulang oleh siapa pun.
- Tabel `vault_meta` menyimpan salt dan penanda pemeriksa per akun.
  Tabel `vault_items` menyimpan satu baris terenkripsi per entitas
  (`tbl`, `id`, `blob`, `client_updated_at`, `server_ts`).
- Konflik: yang paling baru diubah (`updatedAt`) menang. Tarikan berjalan
  bertahap dengan kursor `(server_ts, tbl, id)`.
- Row Level Security: setiap akun hanya bisa membaca dan menulis barisnya
  sendiri.
- Kode: `lib/platform/sync_core.dart` (inti, bisa diuji tanpa Supabase),
  `lib/platform/sync.dart` (akun dan penjadwalan), `lib/data/vault.dart`
  (enkripsi).

## Server bawaan

Aplikasi memakai proyek Supabase `catatku` (wilayah Singapura) yang alamat
dan *publishable key*-nya tertanam di `lib/platform/sync.dart`. Kunci itu
memang publik; keamanan bergantung pada RLS dan enkripsi di perangkat.

Paket gratis Supabase **menjeda proyek yang tidak aktif sekitar seminggu**.
Bila sinkron gagal dengan galat jaringan setelah lama tidak dipakai, buka
dasbor Supabase dan pulihkan (*Restore*) proyeknya. Data tidak hilang.

## Menyiapkan server sendiri

1. Buat proyek di [supabase.com](https://supabase.com) (paket gratis cukup).
   Pilih wilayah terdekat, mis. Singapura.
2. **SQL Editor › New query**, tempel seluruh isi `supabase/sync.sql`, lalu
   *Run*. Skrip ini aman dijalankan ulang (idempoten) dan membuat:
   - tabel `vault_meta`, `vault_items`, indeks, dan pemicu waktu server;
   - kebijakan RLS "pemilik";
   - fungsi `delete_my_account()` untuk menghapus akun dari aplikasi.
   Untuk **Buku bersama**, jalankan juga seluruh isi `supabase/shared.sql`
   dengan cara yang sama, sesudah `sync.sql`. Tanpa itu fitur lain tetap jalan.
3. **Authentication › Providers › Email**: biarkan aktif. *Confirm email*
   boleh aktif (pengguna membuka tautan sekali setelah daftar).
4. **Authentication › URL Configuration**: isi *Site URL* dengan alamat apa
   pun yang Anda kuasai (mis. halaman GitHub proyek). Tautan atur ulang kata
   sandi akan membuka alamat ini dengan `?code=…`; pengguna menyalin alamat
   itu ke aplikasi (lihat bagian di bawah).
5. **Project Settings › API**: salin *Project URL* dan *Publishable key*.
6. Pakai di aplikasi dengan salah satu cara:
   - build dengan
     `--dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_KEY=sb_publishable_…`;
   - atau ubah nilai bawaan di `lib/platform/sync.dart`.

### Memperbarui server yang sudah berjalan

Bila `supabase/sync.sql` berubah (mis. penambahan `delete_my_account` pada
Desember 2026, sudah dipasang di server bawaan), jalankan ulang seluruh skrip di SQL Editor. Tanpa fungsi itu, tombol
**Hapus akun & data server** tetap menghapus semua baris data, tetapi akun
login harus dihapus manual di **Authentication › Users**.

### Batas paket gratis yang relevan

- Basis data 500 MB. Satu transaksi terenkripsi sekitar 0,5–1 KB, jadi
  ratusan ribu catatan masih muat.
- Email bawaan Supabase dibatasi beberapa email per jam. Untuk banyak
  pengguna, pasang SMTP sendiri (**Authentication › SMTP Settings**).
- Proyek dijeda bila tidak aktif (lihat di atas).

## Kehilangan kata sandi

### Lupa kata sandi akun (untuk masuk)

Data aman, karena isinya dikunci kata sandi sinkron.

1. Di layar masuk, ketuk **Lupa kata sandi akun?** dan kirim email.
2. Buka email di perangkat yang sama, ketuk tautannya. Halaman yang terbuka
   boleh kosong.
3. Salin alamat lengkap halaman itu (berisi `code=`), tempel di aplikasi,
   dan buat kata sandi akun baru.

Tautan harus dibuka di perangkat yang meminta atur ulang (alur PKCE).

### Lupa kata sandi sinkron

Server tidak bisa membuka data tanpa kata sandi ini. Pilihan, dari yang
terbaik:

1. **Kode pemulihan.** Setelah membuat brankas, aplikasi menampilkan kode
   pemulihan (44 karakter, dikelompokkan per 4). Kode ini bisa diketik di
   kolom kata sandi sinkron pada perangkat mana pun. Bisa dilihat lagi kapan
   saja di **Sinkronisasi › Kode pemulihan** pada perangkat yang masih
   terbuka. Simpan di pengelola kata sandi atau kertas.
2. **Perangkat yang masih tersinkron.** Kunci tersimpan lokal setelah
   dibuka, jadi perangkat itu tetap bisa sinkron. Dari sana pilih
   **Ganti kata sandi sinkron**: semua data dienkripsi ulang dengan kata
   sandi baru, dan perangkat lain diminta kata sandi baru (perangkat lama
   otomatis berhenti mengirim data berkunci lama).
3. **Cadangan berkas.** Pulihkan dari berkas cadangan atau salinan otomatis
   harian (Pengaturan › Pulihkan), lalu hapus akun dan buat brankas baru.
4. Bila tidak ada satu pun: data di server tidak bisa dibuka. Hapus akun
   (**Hapus akun & data server**) dan mulai lagi dari data di perangkat.

Saran: aktifkan **Cadangan otomatis** di setiap perangkat utama sebagai
lapis pengaman tambahan.

## Menguji sinkronisasi tanpa Supabase

Integration test memakai Postgres + PostgREST biasa dengan tiruan skema
`auth` (`test/integration/pg_init.sql`) dengan `supabase/sync.sql` dan
`supabase/shared.sql` yang sama:

```bash
tool/sync_test_server.sh start     # butuh Docker
SYNC_TEST_URL=http://localhost:3000 flutter test test/integration
tool/sync_test_server.sh stop
```

Bila Docker Hub membatasi unduhan, pakai cermin:
`PG_IMAGE=mirror.gcr.io/library/postgres:16-alpine PGRST_IMAGE=mirror.gcr.io/postgrest/postgrest:latest tool/sync_test_server.sh start`.

Yang diuji: perangkat kedua menerima data, ubahan dan hapus antar
perangkat, konflik ubahan bersamaan, tarikan lebih dari satu halaman, isi
server terenkripsi, RLS antar akun, kata sandi salah, kode pemulihan, ganti
kata sandi sinkron, pemulihan cadangan lalu sinkron, dan hapus akun. Buku
bersama juga diuji: undangan, hak baca dan ubah, serta keluar. Test
ini berjalan otomatis di CI (job *Integration test sinkron*).

## Perlindungan server (repo publik)

Karena alamat server dan kunci publishable terlihat di repo, bagian akhir
`supabase/sync.sql` menambah pembatas:

- **Ukuran data:** `blob` maks. 64 KB per baris, nama tabel dan id dibatasi.
- **Kuota:** maks. 200.000 baris dan 100 MB per akun (penghitung di
  `vault_usage`).
- **Batas pendaftaran:** fungsi `public.hook_batas_pendaftaran` untuk hook
  *Before User Created*. Bawaan: maks. 50 akun, 5 pendaftaran per jam, 20 per
  hari, dan akun yang tidak dikonfirmasi lebih dari 3 hari dihapus. Atur di
  tabel `private_signup.batas`, mis.:

  ```sql
  update private_signup.batas set max_users = 10;
  update private_signup.batas set open = false;            -- tutup pendaftaran
  update private_signup.batas set allow_emails = '{saya@contoh.id}';
  ```

Setelah menjalankan SQL, aktifkan hook di **Authentication › Auth Hooks ›
Add hook › Before User Created › Postgres**, skema `public`, fungsi
`hook_batas_pendaftaran`. Tanpa langkah ini, batas pendaftaran belum aktif
(batas ukuran dan kuota tetap jalan).

Lapisan bawaan Supabase yang juga membantu: konfirmasi email wajib (akun
tanpa konfirmasi tidak bisa menulis) dan batas kirim email bawaan.
