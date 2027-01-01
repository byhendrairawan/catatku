/// Warna aksen yang mengikuti wallpaper HP.
library;

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/repository.dart';
import 'device.dart';

/// Membaca warna wallpaper bila pilihannya menyala, lalu memberi tahu layar
/// supaya temanya digambar ulang. Aman dipanggil berkali-kali.
Future<void> loadWallpaperAccent(Repository r) async {
  final want = r.settings.wallAccent && Device.supported;
  final argb = want ? await Device.wallpaperColor() : null;
  final next = argb == null ? null : Color(argb);
  if (next?.toARGB32() == wallpaperAccent?.toARGB32()) return;
  wallpaperAccent = next;
  r.redraw();
}
