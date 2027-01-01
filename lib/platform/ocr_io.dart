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
  if (_phone) return layoutText(await _mlKit(path));
  final files = _desktop;
  return files == null ? null : layoutText(await readImageFile(path, files));
}

/// Dipakai ulang untuk scan berikutnya: membuat pembacanya lagi tiap foto
/// membuat scan kedua sama lambatnya dengan yang pertama.
TextRecognizer? _recognizer;

Future<List<OcrPiece>> _mlKit(String path) async {
  final r = _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);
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
  } catch (_) {
    // Pembaca yang rusak dibuang supaya scan berikutnya membuat yang baru.
    _recognizer = null;
    await r.close();
    rethrow;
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
