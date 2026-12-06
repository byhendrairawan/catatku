import 'ocr_io.dart' if (dart.library.js_interop) 'ocr_web.dart' as impl;

/// Pembaca teks struk di perangkat (ML Kit, tanpa internet). Hanya Android & iOS.
bool get ocrSupported => impl.ocrSupported;

/// Mengembalikan teks dari foto di [path], atau null bila tidak didukung.
Future<String?> recognizeText(String path) => impl.recognizeText(path);
