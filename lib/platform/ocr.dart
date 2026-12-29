import 'ocr_io.dart' if (dart.library.js_interop) 'ocr_web.dart' as impl;

/// Pembaca teks struk di perangkat, tanpa internet: ML Kit di HP, PaddleOCR di
/// Windows dan Linux. Belum ada di web dan macOS.
bool get ocrSupported => impl.ocrSupported;

/// Mengembalikan teks dari foto di [path], atau null bila tidak didukung.
Future<String?> recognizeText(String path) => impl.recognizeText(path);
