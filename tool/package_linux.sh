#!/usr/bin/env bash
# Membungkus hasil `flutter build linux --release` menjadi .deb dan .tar.gz.
# Pemakaian: tool/package_linux.sh v1.1.0
set -euo pipefail
TAG="${1:?tag, mis. v1.1.0}"
VER="${TAG#v}"
BUNDLE=build/linux/x64/release/bundle
OUT=dist
rm -rf "$OUT" && mkdir -p "$OUT"

# .tar.gz portabel (ekstrak lalu jalankan ./catatku/catatku)
cp -r "$BUNDLE" "$OUT/catatku"
cp web/icons/Icon-512.png "$OUT/catatku/catatku.png"
tar -C "$OUT" -cf - catatku | gzip -9n > "$OUT/Celengin-${TAG}-linux-x64.tar.gz"
rm -rf "$OUT/catatku"

# .deb untuk Ubuntu, Linux Mint, Debian
PKG="$OUT/deb"
mkdir -p "$PKG/DEBIAN" "$PKG/opt/catatku" "$PKG/usr/bin" \
  "$PKG/usr/share/applications" "$PKG/usr/share/icons/hicolor/512x512/apps"
cp -r "$BUNDLE"/. "$PKG/opt/catatku/"
ln -s /opt/catatku/catatku "$PKG/usr/bin/catatku"
cp web/icons/Icon-512.png "$PKG/usr/share/icons/hicolor/512x512/apps/catatku.png"
cat > "$PKG/usr/share/applications/catatku.desktop" <<DESK
[Desktop Entry]
Type=Application
Name=Celengin
Comment=Catatan keuangan pribadi
Exec=/opt/catatku/catatku
Icon=catatku
Categories=Office;Finance;
Keywords=Catatku;keuangan;tabungan;
StartupWMClass=id.catatku.catatku
Terminal=false
DESK
SIZE=$(du -sk "$PKG/opt" | cut -f1)
cat > "$PKG/DEBIAN/control" <<CTRL
Package: catatku
Version: ${VER}
Section: office
Priority: optional
Architecture: amd64
Depends: libgtk-3-0 | libgtk-3-0t64, libsecret-1-0, libgstreamer1.0-0, libgstreamer-plugins-base1.0-0, gstreamer1.0-plugins-good
Installed-Size: ${SIZE}
Maintainer: Celengin
Description: Catatan keuangan pribadi
 Catat pemasukan, pengeluaran, anggaran, target tabungan, utang, dan tagihan.
 Semua data tersimpan di perangkat ini.
CTRL
# xz lebih kecil daripada zstd (bawaan Ubuntu) dan bisa dibuka dpkg lama di Debian.
dpkg-deb -Zxz -z9 --root-owner-group --build "$PKG" "$OUT/celengin_${VER}_amd64.deb"
rm -rf "$PKG"
ls -lh "$OUT"
