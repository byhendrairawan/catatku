# Logo bank, e-wallet, dan e-money

Berkas di `assets/banks/` dipakai untuk lencana akun (lihat `bankMarks` di
`lib/core/presets.dart`).

- Sumber: paket [idn-finlogos](https://github.com/hafidznoor/idn-finlogos)
  v2.5.0 (npm), dirender dari SVG ke PNG 256 px dan dipangkas.
  Permata, DANA, GoPayLater dan SeaBank dipotong ke simbolnya saja supaya terbaca di
  ukuran kecil.
- Lisensi koleksi: CC BY-NC 4.0 (atribusi, non-komersial). Kurasi oleh
  Hafidz Noor Fauzi.
- Merek dan logo tetap milik pemegang merek masing-masing (BCA, BRI,
  Mandiri, BNI, BSI, CIMB Niaga, Bank Jago, SeaBank, Superbank, blu, Permata,
  BTN, Jenius, Allo Bank, Bank Neo Commerce, OCBC, Danamon, Maybank, GoPay,
  OVO, DANA, ShopeePay, LinkAja, Flip, GoPayLater, Kredivo, Akulaku,
  Mandiri e-money, Flazz, Brizzi, TapCash, JakCard, KAI Commuter).
  Celengin tidak berafiliasi dengan mereka; logo hanya untuk menandai akun.

**Penting:** Celengin saat ini dipakai pribadi. Bila aplikasi dirilis ke
Play Store atau dimonetisasi, logo ini harus diganti atau dihapus (lisensi
NC dan aturan merek dagang). Menghapus berkas di `assets/banks/` dan
mengosongkan `logo:` di `bankMarks` mengembalikan lencana singkatan.

Membuat ulang: `npm i idn-finlogos @resvg/resvg-js`, render
`dist/icons/<nama>.svg` (tambahkan `xmlns` bila tidak ada), lalu
`convert -trim -resize 256x256`.
