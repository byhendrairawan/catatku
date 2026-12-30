import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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

/// Nama berkas foto dari rujukan [ref]: cukup namanya yang disimpan, karena
/// alamat lengkap folder aplikasi bisa berganti (iPhone setelah pembaruan, atau
/// cadangan yang dipulihkan di perangkat lain). Rujukan lama berupa alamat
/// lengkap tetap dikenali. Null bila bukan foto struk Celengin.
String? receiptName(String ref) {
  var name = ref;
  if (ref.contains('/') || ref.contains(r'\')) {
    if (!isReceiptPath(ref, context: p.posix) &&
        !isReceiptPath(ref, context: p.windows)) {
      return null;
    }
    name = ref.split(RegExp(r'[\\/]')).last;
  }
  return RegExp(r'^[A-Za-z0-9_-]{1,120}\.[A-Za-z0-9]{1,8}$').hasMatch(name)
      ? name
      : null;
}

Directory? _dir;

/// Folder foto struk. Dicatat sekali supaya gambar bisa langsung tampil.
Future<Directory> _folder() async => _dir ??= Directory(
  p.join((await getApplicationSupportDirectory()).path, 'struk'),
);

Future<void> initReceipts() async {
  await _folder();
}

/// Alamat berkas foto di perangkat ini, null bila berkasnya tidak ada.
Future<String?> receiptPath(String ref) async {
  final name = receiptName(ref);
  if (name == null) return null;
  final f = File(p.join((await _folder()).path, name));
  return await f.exists() ? f.path : null;
}

/// Tanda bahwa kamera sedang dibuka untuk scan struk (lihat lostScan).
Future<File> _scanMark() async =>
    File(p.join((await getApplicationSupportDirectory()).path, 'scan.tanda'));

Future<void> markScan(bool on) async {
  if (!Platform.isAndroid) return;
  final f = await _scanMark();
  if (on) {
    await f.writeAsString('');
  } else if (await f.exists()) {
    await f.delete();
  }
}

Future<bool> markedScan() async =>
    Platform.isAndroid && await (await _scanMark()).exists();

Future<Uint8List?> readReceipt(String ref) async {
  final path = await receiptPath(ref);
  return path == null ? null : File(path).readAsBytes();
}

/// Menyimpan foto dari cadangan dengan nama aslinya dan mengembalikan
/// rujukannya. Foto yang sudah ada tidak ditimpa.
Future<String?> importReceipt(String name, List<int> bytes) async {
  if (receiptName(name) != name) return null;
  final dir = await _folder();
  await dir.create(recursive: true);
  final f = File(p.join(dir.path, name));
  if (!await f.exists()) {
    // Lewat berkas sementara: foto yang terputus di tengah tidak dianggap ada.
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(f.path);
  }
  return name;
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
  final dir = await _folder();
  await dir.create(recursive: true);
  final raw = p.extension(f.path);
  final ext = RegExp(r'^\.[A-Za-z0-9]{1,8}$').hasMatch(raw) ? raw : '.jpg';
  final name = '${safeFileId(id)}-${DateTime.now().millisecondsSinceEpoch}$ext';
  await File(p.join(dir.path, name)).writeAsBytes(await f.readAsBytes());
  return name;
}

Future<String> storeReceiptBytes(
  List<int> bytes,
  String mime,
  String id,
) async {
  final dir = await _folder();
  await dir.create(recursive: true);
  final ext = mime.contains('png')
      ? '.png'
      : mime.contains('webp')
      ? '.webp'
      : '.jpg';
  final name = '${safeFileId(id)}-${DateTime.now().millisecondsSinceEpoch}$ext';
  await File(p.join(dir.path, name)).writeAsBytes(bytes);
  return name;
}

Widget receiptImage(String ref, {BoxFit fit = BoxFit.cover}) {
  if (ref.startsWith('data:')) {
    return _memoryImage(ref, fit);
  }
  final name = receiptName(ref);
  if (name == null) return _missing();
  Widget show(Directory d) => Image.file(
    File(p.join(d.path, name)),
    fit: fit,
    errorBuilder: (_, _, _) => _missing(),
  );
  final dir = _dir;
  if (dir != null) return show(dir);
  return FutureBuilder(
    future: _folder(),
    builder: (_, s) => s.hasError
        ? _missing()
        : (s.hasData ? show(s.data!) : const SizedBox.shrink()),
  );
}

Future<void> deleteReceipt(String ref) async {
  final path = await receiptPath(ref);
  if (path != null) await File(path).delete();
}

Future<void> deleteAllReceipts() async {
  final dir = await _folder();
  if (await dir.exists()) await dir.delete(recursive: true);
}
