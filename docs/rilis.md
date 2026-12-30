# Membangun dan merilis

## Merilis versi baru

1. Naikkan `version` di `pubspec.yaml` dan `appVersion` di
   `lib/core/version.dart`. Keduanya harus sama; ada tes yang menjaganya.
2. Di `CHANGELOG.md`, ganti judul **Belum dirilis** menjadi
   `## X.Y.Z (tanggal)`, lalu buat bagian **Belum dirilis** yang baru dan
   kosong di atasnya.
3. Gabungkan ke `main` setelah CI hijau.
4. Di tab **Actions**, jalankan **Rilis** dengan tag `vX.Y.Z`. Berkas Android,
   Linux, dan Windows terbit di GitHub Releases, dan keterangannya diambil
   dari `CHANGELOG.md` lewat `tool/release_notes.sh`.

Akhiran nama berkas rilis (`-arm64-v8a.apk`, `.deb`, `-linux-x64.tar.gz`,
`-windows-setup.exe`, dan lainnya) tidak boleh diubah: pembaruan di dalam
aplikasi mencarinya menurut akhiran itu (`lib/domain/update.dart`).

## Yang sengaja masih bernama catatku

Sampai v1.87 aplikasi ini bernama Catatku. Nama di bawah ini tidak terlihat atau
jarang terlihat pengguna, dan mengubahnya membuat data atau pembaruan pengguna
lama terputus:

- **ID aplikasi** `id.catatku.catatku` (Android, iOS, macOS, Linux). ID baru
  berarti aplikasi baru yang kosong.
- **`CompanyName` dan `ProductName`** di `windows/runner/Runner.rc`: menentukan
  folder data di Windows.
- **`catatku.db`, `catatku-aman.db`**, kunci di brankas sistem, tanda
  `"app": "catatku"` di berkas cadangan, dan awalan `catatku:` pada ID catatan.
- **Nama program dan paket** `catatku`, folder `/opt/catatku`, dan folder
  `catatku/` di dalam `.tar.gz`: v1.87 dan yang lebih lama mencari nama itu saat
  memasang pembaruan.
- **Repo GitHub** `byhendrairawan/catatku`: aplikasi lama hanya mau memasang
  pembaruan dari alamat ini.

Kunci penandatangan Android dan Client ID Google Drive disimpan sebagai
*secret* GitHub Actions. Tanpa kunci penandatangan, rilis dibatalkan.

## Membangun sendiri

| Platform | Perintah |
|---|---|
| Android | `flutter build apk` (atau `appbundle` untuk Play Store) |
| Windows | `flutter build windows`, pemasangnya lewat `tool/celengin.iss` |
| Linux | `flutter build linux`, lalu `tool/package_linux.sh vX.Y.Z` |
| Web | `flutter build web` |
| iOS | `flutter build ipa` (butuh Mac dan akun Apple Developer) |
| macOS | `flutter build macos` (butuh Mac) |

macOS dan iOS tidak dibangun di CI.

## Yang diperiksa CI

`ci.yml` berjalan di setiap pull request: format, analisis, tes dan ambang
coverage (total 40%, `lib/domain` dan `lib/data` 85%), audit lisensi, tes bot
Telegram, tes sinkron dengan database sungguhan, lalu build web, Android,
Linux, dan Windows. Dependabot memperbarui paket pub, GitHub Actions, dan Gradle.
