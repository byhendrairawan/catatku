import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

/// Buka kunci dengan sidik jari / wajah (Android, iOS, macOS, Windows).
class Biometric {
  Biometric._();
  static final _a = LocalAuthentication();

  static bool get platformOk =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows);

  static Future<bool> available() async {
    if (!platformOk) return false;
    try {
      return await _a.canCheckBiometrics || await _a.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> authenticate([String reason = 'Buka Celengin']) async {
    if (!platformOk) return false;
    try {
      return await _a.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}
