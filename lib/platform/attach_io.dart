import 'dart:convert';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

bool get canUseCamera => Platform.isAndroid || Platform.isIOS;

/// Id bisa berasal dari luar (cadangan, server): jangan sampai menjadi bagian
/// dari alamat folder.
String safeFileId(String id) {
  final s = id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  return s.length > 80 ? s.substring(0, 80) : s;
}

/// Hanya berkas di folder foto struk yang boleh dibuka atau dihapus. Alamat
/// jaringan (`\\\\server\\...`) ditolak: membukanya di Windows mengirim
/// kredensial masuk pengguna ke server itu.
bool isReceiptPath(String ref, {p.Context? context}) {
  final c = context ?? p.context;
  if (RegExp(r'^[\\/]{2}').hasMatch(ref)) return false;
  final n = c.normalize(ref);
  return c.isAbsolute(n) && c.basename(c.dirname(n)) == 'struk';
}

Widget _missing() => const Center(child: Text('Foto tidak ditemukan'));

Widget _memoryImage(String ref, BoxFit fit) {
  try {
    return Image.memory(
      base64Decode(ref.split(',').last),
      fit: fit,
      errorBuilder: (_, _, _) => _missing(),
    );
  } on FormatException {
    return _missing();
  }
}

Future<String> storeReceipt(XFile f, String id) async {
  final dir = Directory(
    p.join((await getApplicationSupportDirectory()).path, 'struk'),
  );
  await dir.create(recursive: true);
  final ext = p.extension(f.path).isEmpty ? '.jpg' : p.extension(f.path);
  final out = p.join(
    dir.path,
    '${safeFileId(id)}-${DateTime.now().millisecondsSinceEpoch}$ext',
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
    '${safeFileId(id)}-${DateTime.now().millisecondsSinceEpoch}$ext',
  );
  await File(out).writeAsBytes(bytes);
  return out;
}

Widget receiptImage(String ref, {BoxFit fit = BoxFit.cover}) {
  if (ref.startsWith('data:')) {
    return _memoryImage(ref, fit);
  }
  if (!isReceiptPath(ref)) return _missing();
  return Image.file(File(ref), fit: fit, errorBuilder: (_, _, _) => _missing());
}

Future<void> deleteReceipt(String ref) async {
  if (ref.startsWith('data:') || !isReceiptPath(ref)) return;
  final f = File(ref);
  if (await f.exists()) await f.delete();
}

Future<void> deleteAllReceipts() async {
  final dir = Directory(
    p.join((await getApplicationSupportDirectory()).path, 'struk'),
  );
  if (await dir.exists()) await dir.delete(recursive: true);
}
