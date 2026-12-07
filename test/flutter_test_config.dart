import 'dart:async';

import 'package:catatku/platform/sfx.dart';

/// Dijalankan otomatis sebelum setiap berkas tes: tes tidak punya plugin
/// audio, jadi efek suara dimatikan.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  Sfx.disabledForTests = true;
  await testMain();
}
