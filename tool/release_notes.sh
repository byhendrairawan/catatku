#!/usr/bin/env bash
# Menulis keterangan rilis: bagian versi itu di CHANGELOG.md, lalu cara memasang.
# Aplikasi menampilkannya sebagai teks biasa, jadi jangan memakai judul (##).
# Pemakaian: tool/release_notes.sh vX.Y.Z
set -euo pipefail
cd "$(dirname "$0")/.."
versi="${1:?Pemakaian: tool/release_notes.sh vX.Y.Z}"
versi="${versi#v}"
isi="$(awk -v v="$versi" '
  /^## / { ada = ($2 == v); next }
  ada
' CHANGELOG.md | sed -e '/./,$!d')"
if [ -n "$isi" ]; then
  printf '**Yang baru**\n\n%s\n\n' "$isi"
else
  echo "::warning::CHANGELOG.md belum punya bagian $versi" >&2
fi
cat <<'NOTES'
**Android:** unduh `Celengin-…-arm64-v8a.apk` (HP Android 2017 ke atas, jauh lebih kecil), buka filenya, lalu izinkan instal dari sumber ini. HP lama 32-bit: `…-armeabi-v7a.apk`. Ragu? Pakai `Celengin-….apk` (universal, cocok untuk semua HP). Mulai v1.77, versi berikutnya bisa dipasang langsung dari dalam aplikasi: tekan *Perbarui* saat diberi tahu.

**Linux (Mint, Ubuntu, Debian):** unduh file `.deb`, klik dua kali, lalu pilih Instal. Atau lewat terminal: `sudo apt install ./celengin_*.deb`. Untuk distro lain, ekstrak file `.tar.gz` lalu jalankan `catatku/catatku`.

**Windows 10/11:** unduh `Celengin-…-windows-setup.exe` lalu jalankan. Bila muncul layar biru "Windows protected your PC", pilih *More info* lalu *Run anyway* (aplikasi belum bertanda tangan digital). Tanpa pemasang: ekstrak file `.zip` lalu jalankan `catatku.exe`.

Versi berikutnya bisa dipasang di atas versi lama tanpa kehilangan data.
NOTES
