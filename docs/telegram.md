# Bot Telegram

Bot Telegram membuat Celengin bisa dipakai dari chat:

1. **Catat lewat chat**: `makan siang 25rb`, `gaji 8jt`, `kopi 18rb, parkir 2rb`.
   Satuan sama dengan catat cepat: `rb` = ribu, `jt` = juta, `M` = miliar.
2. **Foto struk**: kirim foto (boleh dengan keterangan `belanja 125rb`).
   Dibaca oleh Gemini bila `GEMINI_API_KEY` diisi; kalau tidak, dibaca OCR di
   HP saat aplikasi dibuka, atau diisi manual di Pengaturan › Bot Telegram.
3. **Cek cepat**: `/saldo`, `/hariini`, `/bulanini`, `/budget`, `/tagihan`.
4. **Pengingat**: ringkasan harian (jam bisa dipilih), ringkasan mingguan tiap
   Senin, peringatan anggaran 80% dan terlampaui, pengingat tagihan/cicilan/utang
   jam 08.00 untuk yang jatuh tempo hari ini atau besok.

Lainnya: `/batal` (batalkan kiriman terakhir yang belum masuk aplikasi),
`/putus`, `/bantuan`. Bot hanya melayani chat pribadi, bukan grup.

## Cara kerja dan privasi

```
Telegram ──► Edge Function telegram-bot ──► telegram_inbox (terenkripsi X25519 + AES-GCM)
                                                     │
Celengin (setelah sinkron) ◄── buka dengan kunci dari brankas sinkron ──┘
     │
     └─(opsional) ringkasan angka ──► telegram_summary ──► /saldo, pengingat (pg_cron tiap jam)
```

- Akun Telegram dihubungkan ke **akun Sinkronisasi** dengan kode sekali pakai
  (8 huruf, berlaku 15 menit) dari Pengaturan › Bot Telegram. Chat yang sudah
  terhubung ke akun lain harus `/putus` dulu sebelum bisa dihubungkan ulang.
- Kunci kotak masuk diturunkan dari kunci brankas sinkron, jadi semua
  perangkat yang sudah membuka sinkron bisa membaca kotak masuk. Server hanya
  memegang kunci publiknya. Pesan dienkripsi bot saat itu juga, sehingga yang
  tersimpan di database tidak bisa dibaca. (Telegram sendiri dan fungsi bot
  tetap melihat pesannya sesaat saat diproses.)
- Transaksi dari bot memakai id tetap per kiriman, jadi dua perangkat yang
  memproses kiriman sama tidak membuat catatan dobel. Masuk ke buku utama dan
  dompet pertama, dengan penanda `extra.via = telegram`.
- **Ringkasan untuk bot** (opt-in, mati secara bawaan) berisi angka total:
  saldo per dompet, total per hari/minggu/bulan, 5 kategori terbesar,
  anggaran, dan tagihan 35 hari ke depan. Tanpa memo/catatan transaksi, nomor
  rekening, atau foto. Diperbarui tiap kali aplikasi sinkron (hanya bila
  berubah) dan dihapus saat dimatikan atau Telegram diputuskan.
- Tanpa ringkasan, bot tetap bisa mencatat dan mengirim ajakan mencatat harian.
- Batas: 300 kiriman menunggu per akun, teks 2.000 karakter, foto disimpan
  bila ≤ 1,1 MB. Kiriman yang tidak pernah diambil dihapus setelah 60 hari.
- Kode: `supabase/telegram.sql`, `supabase/functions/telegram-bot/`,
  `lib/platform/telegram*.dart`, `lib/data/inbox_crypto.dart`,
  `lib/domain/telegram_inbox.dart`, `lib/domain/bot_summary.dart`.

## Menyiapkan (sekali saja)

Semua gratis: Telegram Bot API, Supabase Edge Functions (paket gratis
500.000 panggilan/bulan), pg_cron, dan Gemini paket gratis (opsional).

### 1. Buat bot di Telegram

1. Buka [@BotFather](https://t.me/BotFather), kirim `/newbot`.
2. Isi nama (mis. `Celengin Hendra`) dan username yang berakhiran `bot`
   (mis. `catatku_hendra_bot`).
3. Simpan **token** yang diberikan (`123456:ABC...`). Jangan dibagikan.

### 2. Siapkan database

Supabase › SQL Editor › New query › tempel isi `supabase/telegram.sql` › Run.

### 3. Isi rahasia Edge Function

Supabase › Edge Functions › **Secrets** › tambahkan:

| Nama | Isi |
|---|---|
| `TELEGRAM_BOT_TOKEN` | token dari BotFather |
| `TELEGRAM_WEBHOOK_SECRET` | teks acak 32+ huruf/angka (mis. dari `openssl rand -hex 24`) |
| `CRON_SECRET` | teks acak lain, 32+ huruf/angka |
| `GEMINI_API_KEY` | (opsional) kunci gratis dari aistudio.google.com/apikey untuk membaca struk |

### 4. Deploy fungsi

Dengan Supabase CLI (dari folder repo):

```bash
npx supabase login
npx supabase functions deploy telegram-bot --project-ref tsbxbqbahgalenvhmhkk --no-verify-jwt
```

`--no-verify-jwt` wajib: Telegram tidak mengirim JWT Supabase. Keamanannya
memakai `TELEGRAM_WEBHOOK_SECRET` (dicek tiap pesan) dan `CRON_SECRET`.

### 5. Pasang webhook

Buka sekali di browser (ganti `CRON_SECRET`):

```
https://tsbxbqbahgalenvhmhkk.supabase.co/functions/v1/telegram-bot/setup?key=CRON_SECRET
```

Hasilnya `{"ok":true,"bot":"@nama_bot",...}`. Ini memasang webhook, menu
perintah, dan menyimpan nama bot supaya tombol "Buka Telegram" di aplikasi
langsung mengarah ke bot.

### 6. Jadwal pengingat

SQL Editor › tempel `supabase/telegram_cron.sql`, ganti `PROJECT_REF` dan
`CRON_SECRET`, lalu Run. Pengingat berjalan tiap jam pada menit ke-5.

### 7. Hubungkan di aplikasi

Celengin › Pengaturan › **Bot Telegram** › Buat kode penghubung › Buka
Telegram (atau kirim `/start KODE` ke bot). Nyalakan **Ringkasan untuk bot**
bila ingin `/saldo` dan pengingat.

## Menguji

```bash
cd supabase/functions/telegram-bot && deno test --allow-env       # unit
tool/sync_test_server.sh start
SYNC_TEST_URL=http://localhost:3000 flutter test test/integration  # aplikasi + SQL
cd supabase/functions/telegram-bot && SYNC_TEST_URL=http://localhost:3000 deno test --allow-env --allow-net
```

Bila tabel kata kunci catat cepat di `lib/domain/quick_entry.dart` berubah,
jalankan `python3 tool/gen_bot_keywords.py` supaya balasan bot ikut sama.

## Masalah umum

- **Bot diam saja**: cek Supabase › Edge Functions › telegram-bot › Logs.
  Pastikan langkah 5 sudah dibuka dan `TELEGRAM_WEBHOOK_SECRET` tidak diubah
  setelahnya (kalau diubah, buka lagi alamat setup).
- **"Server bot belum disiapkan"** di aplikasi: langkah 2 belum dijalankan.
- **Pengingat tidak datang**: cek `select * from net._http_response order by
  created desc limit 5;`. Kode 403 berarti `CRON_SECRET` di Vault berbeda
  dengan secret Edge Function.
- **/saldo "butuh ringkasan"**: nyalakan Ringkasan untuk bot, lalu buka aplikasi
  sekali supaya ringkasan terkirim.
- **Proyek Supabase dijeda** (tidak aktif ±7 hari di paket gratis): bot ikut
  mati sampai proyek dipulihkan.
