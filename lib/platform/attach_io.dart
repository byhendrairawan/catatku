import 'dart:convert';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

bool get canUseCamera => Platform.isAndroid || Platform.isIOS;

Future<String> storeReceipt(XFile f, String id) async {
  final dir = Directory(
    p.join((await getApplicationSupportDirectory()).path, 'struk'),
  );
  await dir.create(recursive: true);
  final ext = p.extension(f.path).isEmpty ? '.jpg' : p.extension(f.path);
  final out = p.join(
    dir.path,
    '$id-${DateTime.now().millisecondsSinceEpoch}$ext',
  );
  await File(out).writeAsBytes(await f.readAsBytes());
  return out;
}

Future<String> storeReceiptBytes(
  List<int> bytes,
  String mime,
  String id,
) async {
  final dir = Directory(
    p.join((await getApplicationSupportDirectory()).path, 'struk'),
  );
  await dir.create(recursive: true);
  final ext = mime.contains('png')
      ? '.png'
      : mime.contains('webp')
      ? '.webp'
      : '.jpg';
  final out = p.join(
    dir.path,
    '$id-${DateTime.now().millisecondsSinceEpoch}$ext',
  );
  await File(out).writeAsBytes(bytes);
  return out;
}

Widget receiptImage(String ref, {BoxFit fit = BoxFit.cover}) {
  if (ref.startsWith('data:')) {
    return Image.memory(base64Decode(ref.split(',').last), fit: fit);
  }
  return Image.file(
    File(ref),
    fit: fit,
    errorBuilder: (_, _, _) =>
        const Center(child: Text('Foto tidak ditemukan')),
  );
}

Future<void> deleteReceipt(String ref) async {
  if (ref.startsWith('data:')) return;
  final f = File(ref);
  if (await f.exists()) await f.delete();
}

Future<void> deleteAllReceipts() async {
  final dir = Directory(
    p.join((await getApplicationSupportDirectory()).path, 'struk'),
  );
  if (await dir.exists()) await dir.delete(recursive: true);
}
