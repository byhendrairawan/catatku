import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

Future<String?> backupDir() async {
  Directory base;
  var sub = 'Catatku/cadangan';
  try {
    if (Platform.isAndroid) {
      base = (await getExternalStorageDirectory())!;
      sub = 'cadangan';
    } else {
      base = await getApplicationDocumentsDirectory();
    }
  } catch (_) {
    // Mis. Linux tanpa folder Documents: simpan di folder data aplikasi.
    base = await getApplicationSupportDirectory();
    sub = 'cadangan';
  }
  final d = Directory(p.join(base.path, sub));
  await d.create(recursive: true);
  return d.path;
}

/// Nama berkas cadangan otomatis. Berkas lain di folder yang sama (mis.
/// cadangan yang disimpan sendiri oleh pengguna) tidak pernah disentuh.
final _autoName = RegExp(r'^catatku-\d{8}\.json$');

/// Cadangan otomatis di [dir], terbaru di atas.
List<File> autoBackupsIn(String dir) =>
    Directory(dir)
        .listSync()
        .whereType<File>()
        .where((f) => _autoName.hasMatch(p.basename(f.path)))
        .toList()
      ..sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));

Future<int> countAutoBackups() async {
  final dir = await backupDir();
  return dir == null ? 0 : autoBackupsIn(dir).length;
}

Future<void> deleteAutoBackups() async {
  final dir = await backupDir();
  if (dir == null) return;
  for (final f in autoBackupsIn(dir)) {
    await f.delete();
  }
}

Future<String?> autoBackup(String json) async {
  final dir = await backupDir();
  return dir == null ? null : writeAutoBackup(dir, json);
}

Future<String> writeAutoBackup(String dir, String json) async {
  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final f = File(
    p.join(dir, 'catatku-${now.year}${two(now.month)}${two(now.day)}.json'),
  );
  // Ditulis ke berkas sementara dulu: bila terputus di tengah (baterai habis,
  // penyimpanan penuh), cadangan hari ini yang sudah ada tidak rusak.
  final tmp = File('${f.path}.tmp');
  try {
    await tmp.writeAsString(json, flush: true);
    await tmp.rename(f.path);
  } catch (_) {
    if (await tmp.exists()) await tmp.delete();
    rethrow;
  }
  for (final old in autoBackupsIn(dir).skip(5)) {
    await old.delete();
  }
  return f.path;
}
