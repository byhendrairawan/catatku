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

Nama berkas rilis tidak boleh diubah: pembaruan di dalam aplikasi mencarinya
menurut nama (`lib/domain/update.dart`).

Kunci penandatangan Android dan Client ID Google Drive disimpan sebagai
*secret* GitHub Actions. Tanpa kunci penandatangan, rilis dibatalkan.

## Membangun sendiri

| Platform | Perintah |
|---|---|
| Android | `flutter build apk` (atau `appbundle` untuk Play Store) |
| Windows | `flutter build windows`, pemasangnya lewat `tool/catatku.iss` |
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
