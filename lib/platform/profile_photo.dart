/// Foto profil: dipilih dari kamera atau galeri lalu dikecilkan sampai muat di
/// satu baris sinkron.
library;

import 'dart:math' show max, min;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../data/models.dart' show UserProfile;

/// Sisi foto tersimpan. Lingkaran terbesar di layar 72 titik.
const photoSide = 256;

/// Null bila pengguna batal memilih.
Future<Uint8List?> pickProfilePhoto({bool camera = false}) async {
  final f = await ImagePicker().pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    preferredCameraDevice: CameraDevice.front,
    maxWidth: 1024,
    maxHeight: 1024,
  );
  return f == null ? null : shrinkPhoto(await f.readAsBytes());
}

/// Memotong foto jadi persegi dan menyimpannya ulang sebagai JPEG kecil.
/// Keterangan di berkas aslinya (lokasi, jenis HP) tidak ikut tersimpan.
/// Melempar galat bila [bytes] bukan gambar.
Future<Uint8List> shrinkPhoto(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(bytes),
    // Dikecilkan sejak dibaca, supaya foto besar tidak menghabiskan memori.
    getTargetSize: (w, h) {
      final k = photoSide / min(w, h);
      return k >= 1
          ? ui.TargetImageSize(width: w, height: h)
          : ui.TargetImageSize(
              width: max(photoSide, (w * k).round()),
              height: max(photoSide, (h * k).round()),
            );
    },
  );
  final src = (await codec.getNextFrame()).image;
  codec.dispose();
  final w = src.width.toDouble(), h = src.height.toDouble();
  final side = min(w, h);
  const out = ui.Rect.fromLTWH(0, 0, photoSide * 1.0, photoSide * 1.0);
  final rec = ui.PictureRecorder();
  ui.Canvas(rec)
    // JPEG tidak mengenal transparan.
    ..drawRect(out, ui.Paint()..color = const ui.Color(0xFFFFFFFF))
    ..drawImageRect(
      src,
      // Foto tegak dipotong agak ke atas: di situ biasanya wajahnya.
      ui.Rect.fromLTWH((w - side) / 2, (h - side) * .35, side, side),
      out,
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
  final pic = rec.endRecording();
  final small = await pic.toImage(photoSide, photoSide);
  final rgba = await small.toByteData();
  pic.dispose();
  src.dispose();
  small.dispose();
  final raw = img.Image.fromBytes(
    width: photoSide,
    height: photoSide,
    bytes: rgba!.buffer,
    numChannels: 4,
  );
  for (final q in const [85, 70, 55, 40, 25]) {
    final jpg = img.encodeJpg(raw, quality: q);
    if (jpg.length <= UserProfile.maxPhoto) return jpg;
  }
  throw const FormatException('Foto terlalu rumit untuk dikecilkan');
}
