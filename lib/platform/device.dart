/// Hal-hal milik HP Android: ikon aplikasi dan tombol di pengaturan cepat.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Pilihan ikon: (nama di AppIcon.kt, sebutannya).
const appIcons = [
  ('zamrud', 'Zamrud'),
  ('kertas', 'Kertas'),
  ('malam', 'Malam'),
  ('cipi', 'Cipi'),
];

/// Hasil menawarkan tombol pengaturan cepat.
enum TileAsk { added, there, no, manual }

class Device {
  Device._();
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const _ch = MethodChannel('catatku/device');

  static Future<T?> _call<T>(String method, [Object? arg]) async {
    if (!supported) return null;
    try {
      return await _ch.invokeMethod<T>(method, arg);
    } catch (e) {
      debugPrint('Perangkat ($method): ${e.runtimeType}');
      return null;
    }
  }

  /// Tersambung lewat jaringan berkuota (data seluler atau hotspot). Selain
  /// Android selalu false.
  static Future<bool> metered() async => await _call<bool>('metered') ?? false;

  /// Warna utama wallpaper (Android 12 ke atas), null bila tidak ada.
  static Future<int?> wallpaperColor() async =>
      await _call<int>('wallpaperColor');

  static Future<String> icon() async => await _call<String>('icon') ?? 'zamrud';

  static Future<bool> setIcon(String name) async =>
      await _call<bool>('setIcon', name) ?? false;

  /// Android 13 ke atas menampilkan tawarannya sendiri; sebelumnya pengguna
  /// memasangnya lewat tombol ubah di pengaturan cepat.
  static Future<TileAsk> addTile() async =>
      TileAsk.values.asNameMap()[await _call<String>('addTile')] ??
      TileAsk.manual;
}
