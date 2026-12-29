import 'dart:convert';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

bool get canUseCamera => true;

/// Di web rujukannya berisi foto itu sendiri. Rujukan berupa nama berkas
/// berasal dari cadangan HP atau desktop.
String? receiptName(String ref) =>
    RegExp(r'([A-Za-z0-9_-]{1,120}\.[A-Za-z0-9]{1,8})$')
        .firstMatch(ref.startsWith('data:') ? '' : ref)?[1];

Future<void> initReceipts() async {}

Future<void> markScan(bool on) async {}

Future<bool> markedScan() async => false;

Future<String?> receiptPath(String ref) async => null;

Future<Uint8List?> readReceipt(String ref) async =>
    ref.startsWith('data:') ? base64Decode(ref.split(',').last) : null;

Future<String?> importReceipt(String name, List<int> bytes) async {
  final mime = switch (name.split('.').last.toLowerCase()) {
    'png' => 'image/png',
    'webp' => 'image/webp',
    _ => 'image/jpeg',
  };
  return 'data:$mime;base64,${base64Encode(bytes)}';
}

Future<String> storeReceipt(XFile f, String id) async {
  final bytes = await f.readAsBytes();
  final mime = f.mimeType ?? 'image/jpeg';
  return 'data:$mime;base64,${base64Encode(bytes)}';
}

Future<String> storeReceiptBytes(
  List<int> bytes,
  String mime,
  String id,
) async => 'data:$mime;base64,${base64Encode(bytes)}';

Widget receiptImage(String ref, {BoxFit fit = BoxFit.cover}) =>
    ref.startsWith('data:')
    ? Image.memory(base64Decode(ref.split(',').last), fit: fit)
    : const Center(child: Text('Foto tidak ditemukan'));

Future<void> deleteReceipt(String ref) async {}

// Di web foto tersimpan di dalam data transaksi, jadi ikut terhapus bersamanya.
Future<void> deleteAllReceipts() async {}
