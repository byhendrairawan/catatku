import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Mengecilkan [bytes] menjadi JPEG yang muat di [width] × [height] piksel.
/// Mutu di [qualities] dicoba berurutan sampai ukurannya tidak lebih dari
/// [maxBytes]; null bila yang terkecil pun masih lebih besar. Keterangan di
/// berkas aslinya (lokasi, jenis HP) tidak ikut. Melempar galat bila [bytes]
/// bukan gambar.
Future<Uint8List?> shrinkImage(
  Uint8List bytes, {
  required int width,
  required int height,
  List<int> qualities = const [70],
  int? maxBytes,
}) async {
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(bytes),
    // Dikecilkan sejak dibaca, supaya foto besar tidak menghabiskan memori.
    getTargetSize: (w, h) {
      final k = min(1.0, min(width / w, height / h));
      return ui.TargetImageSize(
        width: max(1, (w * k).round()),
        height: max(1, (h * k).round()),
      );
    },
  );
  final src = (await codec.getNextFrame()).image;
  codec.dispose();
  final area = ui.Rect.fromLTWH(0, 0, src.width * 1.0, src.height * 1.0);
  final rec = ui.PictureRecorder();
  ui.Canvas(rec)
    // JPEG tidak mengenal transparan.
    ..drawRect(area, ui.Paint()..color = const ui.Color(0xFFFFFFFF))
    ..drawImage(src, ui.Offset.zero, ui.Paint());
  final pic = rec.endRecording();
  final flat = await pic.toImage(src.width, src.height);
  final rgba = await flat.toByteData();
  final job = (
    rgba: rgba!.buffer.asUint8List(),
    w: src.width,
    h: src.height,
    qualities: qualities,
    max: maxBytes,
  );
  pic.dispose();
  src.dispose();
  flat.dispose();
  return compute(_encode, job);
}

Uint8List? _encode(
  ({Uint8List rgba, int w, int h, List<int> qualities, int? max}) j,
) {
  final raw = img.Image.fromBytes(
    width: j.w,
    height: j.h,
    bytes: j.rgba.buffer,
    bytesOffset: j.rgba.offsetInBytes,
    numChannels: 4,
  );
  for (final q in j.qualities) {
    final jpg = img.encodeJpg(raw, quality: q);
    if (j.max == null || jpg.length <= j.max!) return jpg;
  }
  return null;
}
