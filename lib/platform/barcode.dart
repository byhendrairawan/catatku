import 'package:flutter/foundation.dart';

/// Pemindai barcode dengan kamera: HP dan Mac. Windows dan Linux memakai alat
/// pindai USB/Bluetooth; di web pustakanya harus diunduh dari situs lain,
/// jadi tidak dipakai.
bool get cameraScanSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS);
