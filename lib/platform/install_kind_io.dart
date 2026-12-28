import 'dart:ffi' show Abi;
import 'dart:io' show File, Platform;

import 'package:path/path.dart' as p;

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
  if (Platform.isWindows) {
    // Pemasang Inno Setup selalu menaruh pencopotnya di samping aplikasi.
    final dir = p.dirname(Platform.resolvedExecutable);
    return File(p.join(dir, 'unins000.exe')).existsSync()
        ? InstallKind.windows
        : InstallKind.windowsZip;
  }
  if (Platform.isLinux) {
    // Paket .deb memasang ke /opt/catatku; selain itu dari arsip .tar.gz.
    return Platform.resolvedExecutable.startsWith('/opt/catatku/')
        ? InstallKind.deb
        : InstallKind.tarball;
  }
  return InstallKind.other;
}
