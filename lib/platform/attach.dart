import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'attach_io.dart' if (dart.library.js_interop) 'attach_web.dart' as impl;

/// Ambil foto struk dari kamera atau galeri, simpan, dan kembalikan rujukannya
/// (path berkas di perangkat, atau data URI di web).
Future<String?> pickReceipt(String id, {bool camera = false}) async {
  final f = await ImagePicker().pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    maxWidth: 1600,
    imageQuality: 70,
  );
  if (f == null) return null;
  return impl.storeReceipt(f, id);
}

/// Menyimpan foto struk dari byte (mis. kiriman bot Telegram).
Future<String> storeReceiptBytes(List<int> bytes, String mime, String id) =>
    impl.storeReceiptBytes(bytes, mime, id);

bool get canUseCamera => impl.canUseCamera;

/// Rujukan foto dari luar (cadangan yang dipulihkan) hanya boleh menunjuk ke
/// folder foto struk Catatku.
Widget receiptImage(String ref, {BoxFit fit = BoxFit.cover}) =>
    impl.receiptImage(ref, fit: fit);

Future<void> deleteReceipt(String ref) => impl.deleteReceipt(ref);

/// Menghapus semua foto struk yang tersimpan di perangkat.
Future<void> deleteAllReceipts() => impl.deleteAllReceipts();
