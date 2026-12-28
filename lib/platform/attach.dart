import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'shrink.dart';
import 'attach_io.dart' if (dart.library.js_interop) 'attach_web.dart' as impl;

/// Ambil foto struk dari kamera atau galeri, simpan, dan kembalikan rujukannya
/// (nama berkas di folder foto struk, atau data URI di web).
Future<String?> pickReceipt(String id, {bool camera = false}) async {
  final f = await ImagePicker().pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    maxWidth: 1600,
    imageQuality: 70,
  );
  if (f == null) return null;
  return impl.storeReceipt(f, id);
}

/// Melampirkan foto yang dibagikan aplikasi lain, dikecilkan seperti foto dari
/// kamera. Melempar galat bila isinya bukan gambar.
Future<String> attachPhoto(Uint8List bytes, String id) async {
  final jpg = await shrinkImage(bytes, width: 1600, height: 8000);
  return impl.storeReceiptBytes(jpg!, 'image/jpeg', id);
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

/// Mengingat folder foto struk supaya gambar langsung tampil.
Future<void> initReceipts() => impl.initReceipts();

/// Nama berkas foto dari rujukannya (null untuk data URI atau rujukan asing).
String? receiptName(String ref) => impl.receiptName(ref);

/// Alamat berkas foto di perangkat ini, null bila tidak ada.
Future<String?> receiptPath(String ref) => impl.receiptPath(ref);

/// Isi foto struk, null bila berkasnya tidak ada.
Future<Uint8List?> readReceipt(String ref) => impl.readReceipt(ref);

/// Menyimpan foto dari cadangan. Mengembalikan rujukannya.
Future<String?> importReceipt(String name, List<int> bytes) =>
    impl.importReceipt(name, bytes);
