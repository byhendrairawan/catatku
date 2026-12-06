import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

bool get ocrSupported => Platform.isAndroid || Platform.isIOS;

Future<String?> recognizeText(String path) async {
  if (!ocrSupported) return null;
  final r = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final res = await r.processImage(InputImage.fromFilePath(path));
    // Susun ulang per baris visual (kiri-ke-kanan) supaya label dan nominal satu baris.
    final lines = [for (final b in res.blocks) ...b.lines]
      ..sort(
        (a, b) => a.boundingBox.center.dy.compareTo(b.boundingBox.center.dy),
      );
    final rows = <List<TextLine>>[];
    for (final l in lines) {
      final h = l.boundingBox.height;
      if (rows.isNotEmpty &&
          (rows.last.first.boundingBox.center.dy - l.boundingBox.center.dy)
                  .abs() <
              h * .6) {
        rows.last.add(l);
      } else {
        rows.add([l]);
      }
    }
    return rows
        .map(
          (r) =>
              (r..sort(
                    (a, b) => a.boundingBox.left.compareTo(b.boundingBox.left),
                  ))
                  .map((l) => l.text)
                  .join('  '),
        )
        .join('\n');
  } finally {
    await r.close();
  }
}
