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

Future<String?> autoBackup(String json) async {
  final dir = await backupDir();
  if (dir == null) return null;
  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final f = File(
    p.join(dir, 'catatku-${now.year}${two(now.month)}${two(now.day)}.json'),
  );
  await f.writeAsString(json);
  final all =
      Directory(dir)
          .listSync()
          .whereType<File>()
          .where((f) => p.basename(f.path).startsWith('catatku-'))
          .toList()
        ..sort((a, b) => b.path.compareTo(a.path));
  for (final old in all.skip(5)) {
    await old.delete();
  }
  return f.path;
}
