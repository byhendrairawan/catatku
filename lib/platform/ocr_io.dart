import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../domain/ocr_layout.dart';
import 'ocr_engine.dart';

final bool _phone = Platform.isAndroid || Platform.isIOS;
final OcrFiles? _desktop = Platform.isWindows || Platform.isLinux
    ? installedOcr()
    : null;

bool get ocrSupported => _phone || _desktop != null;

Future<String?> recognizeText(String path) async {
  if (_phone) return layoutText(await readOnPhone(path));
  final files = _desktop;
  return files == null ? null : layoutText(await readImageFile(path, files));
}

/// Huruf di gambar kecil (kiriman WhatsApp, tangkapan layar) terlalu kecil
/// untuk ML Kit: 88.000 terbaca 88.00. Diperbesar dua kali jauh lebih tepat.
Future<File?> _enlarged(String path) async {
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(await File(path).readAsBytes()),
    getTargetSize: (w, h) => max(w, h) < 2000
        ? ui.TargetImageSize(width: w * 2, height: h * 2)
        // Sudah cukup besar; tidak perlu dibuka utuh.
        : const ui.TargetImageSize(width: 1, height: 1),
  );
  final img = (await codec.getNextFrame()).image;
  codec.dispose();
  try {
    if (img.width == 1) return null;
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    final dir = await Directory.systemTemp.createTemp('struk');
    return await File('${dir.path}/besar.png')
        .writeAsBytes(png!.buffer.asUint8List());
  } finally {
    img.dispose();
  }
}

/// Membaca berkas gambar dengan ML Kit (Android dan iOS).
Future<List<OcrPiece>> readOnPhone(String path) async {
  File? big;
  try {
    big = await _enlarged(path);
  } catch (_) {
    // Format yang tidak dikenali Flutter diserahkan apa adanya ke ML Kit.
  }
  try {
    return await _mlKitPieces(big?.path ?? path);
  } finally {
    await big?.parent.delete(recursive: true);
  }
}

Future<List<OcrPiece>> _mlKitPieces(String path) async {
  final r = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final res = await r.processImage(InputImage.fromFilePath(path));
    return [
      for (final b in res.blocks)
        for (final l in b.lines)
          if (l.cornerPoints.length == 4)
            OcrPiece.corners(l.text, [
              for (final p in l.cornerPoints)
                (x: p.x.toDouble(), y: p.y.toDouble()),
            ]),
    ];
  } finally {
    await r.close();
  }
}

/// Membaca berkas gambar dengan mesin [files] (Windows dan Linux).
Future<List<OcrPiece>> readImageFile(String path, OcrFiles files) async {
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(await File(path).readAsBytes()),
    // Foto kamera besar tidak perlu dibaca utuh; hurufnya sudah cukup jelas.
    getTargetSize: (w, h) {
      final k = min(1.0, max(2000 / min(w, h), 3200 / max(w, h)));
      return ui.TargetImageSize(
        width: max(1, (w * k).round()),
        height: max(1, (h * k).round()),
      );
    },
  );
  final img = (await codec.getNextFrame()).image;
  codec.dispose();
  try {
    final rgba = (await img.toByteData())!;
    return await readPixels(
      rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes),
      img.width,
      img.height,
      files,
    );
  } finally {
    img.dispose();
  }
}
