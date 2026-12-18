import 'dart:ffi' show Abi;
import 'dart:io' show Platform;

import '../domain/update.dart';

/// Jenis pemasangan aplikasi yang sedang berjalan (untuk memilih unduhan).
InstallKind detectInstallKind() {
  if (Platform.isAndroid) {
    return switch (Abi.current()) {
      Abi.androidArm64 => InstallKind.androidArm64,
      Abi.androidArm => InstallKind.androidArm,
      Abi.androidX64 => InstallKind.androidX64,
      _ => InstallKind.android,
    };
  }
  if (Platform.isWindows) return InstallKind.windows;
  if (Platform.isLinux) {
    // Paket .deb memasang ke /opt/catatku; selain itu dari arsip .tar.gz.
    return Platform.resolvedExecutable.startsWith('/opt/catatku/')
        ? InstallKind.deb
        : InstallKind.tarball;
  }
  return InstallKind.other;
}
