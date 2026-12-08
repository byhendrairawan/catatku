import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

bool get canUseCamera => true;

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
    Image.memory(base64Decode(ref.split(',').last), fit: fit);

Future<void> deleteReceipt(String ref) async {}

// Di web foto tersimpan di dalam data transaksi, jadi ikut terhapus bersamanya.
Future<void> deleteAllReceipts() async {}
