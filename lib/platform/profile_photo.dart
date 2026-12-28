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

/// Ukuran foto impian di target tabungan (4:3).
const dreamWidth = 480, dreamHeight = 360;

/// Null bila pengguna batal memilih.
Future<Uint8List?> pickDream({bool camera = false}) async {
  final f = await ImagePicker().pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    maxWidth: 1600,
    maxHeight: 1600,
  );
  if (f == null) return null;
  return shrinkPhoto(
    await f.readAsBytes(),
    width: dreamWidth,
    height: dreamHeight,
    top: .5,
  );
}

/// Memotong foto jadi [width] x [height] dan menyimpannya ulang sebagai JPEG kecil.
/// Keterangan di berkas aslinya (lokasi, jenis HP) tidak ikut tersimpan.
/// [top]: bagian atas yang dibuang dari foto yang terlalu tinggi (0 sampai 1).
/// Melempar galat bila [bytes] bukan gambar.
Future<Uint8List> shrinkPhoto(
  Uint8List bytes, {
  int width = photoSide,
  int height = photoSide,
  // Foto tegak dipotong agak ke atas: di situ biasanya wajahnya.
  double top = .35,
}) async {
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(bytes),
    // Dikecilkan sejak dibaca, supaya foto besar tidak menghabiskan memori.
    getTargetSize: (w, h) {
      final k = max(width / w, height / h);
      return k >= 1
          ? ui.TargetImageSize(width: w, height: h)
          : ui.TargetImageSize(
              width: max(width, (w * k).round()),
              height: max(height, (h * k).round()),
            );
    },
  );
  final src = (await codec.getNextFrame()).image;
  codec.dispose();
  final w = src.width.toDouble(), h = src.height.toDouble();
  final k = min(w / width, h / height);
  final cw = width * k, ch = height * k;
  final out = ui.Rect.fromLTWH(0, 0, width * 1.0, height * 1.0);
  final rec = ui.PictureRecorder();
  ui.Canvas(rec)
    // JPEG tidak mengenal transparan.
    ..drawRect(out, ui.Paint()..color = const ui.Color(0xFFFFFFFF))
    ..drawImageRect(
      src,
      ui.Rect.fromLTWH((w - cw) / 2, (h - ch) * top, cw, ch),
      out,
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
  final pic = rec.endRecording();
  final small = await pic.toImage(width, height);
  final rgba = await small.toByteData();
  pic.dispose();
  src.dispose();
  small.dispose();
  final raw = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: rgba!.buffer,
    numChannels: 4,
  );
  for (final q in const [85, 70, 55, 40, 25]) {
    final jpg = img.encodeJpg(raw, quality: q);
    if (jpg.length <= UserProfile.maxPhoto) return jpg;
  }
  throw const FormatException('Foto terlalu rumit untuk dikecilkan');
}
