import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'files.dart' show LocalBackup;

/// Folder cadangan di Dokumen selama aplikasi ini masih bernama Catatku.
const _oldSub = 'Catatku/cadangan';

Future<String?> backupDir() async {
  Directory base;
  var sub = 'Celengin/cadangan';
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
  if (sub != 'cadangan') {
    adoptOldFolder(Directory(p.join(base.path, _oldSub)), d);
  }
  await d.create(recursive: true);
  adoptOldNames(d.path);
  await ownerOnly(d.path);
  return d.path;
}

/// Memindahkan isi folder cadangan [old] ke [now]. Dicoba lagi setiap kali
/// selama folder lama masih ada: bila sekali gagal (folder di disk lain,
/// OneDrive, berkas sedang dibuka), cadangan lama tidak tertinggal selamanya.
/// Folder "Catatku" di atasnya dihapus hanya bila sudah kosong.
void adoptOldFolder(Directory old, Directory now) {
  if (!old.existsSync()) return;
  try {
    if (!now.existsSync()) {
      now.parent.createSync(recursive: true);
      try {
        old.renameSync(now.path);
      } on FileSystemException {
        // Beda disk: dipindah per berkas di bawah.
      }
    }
    if (old.existsSync()) {
      now.createSync(recursive: true);
      for (final f in old.listSync().whereType<File>()) {
        final to = File(p.join(now.path, p.basename(f.path)));
        // Nama yang sudah ada di folder baru dibiarkan di tempat lama.
        if (to.existsSync()) continue;
        f.copySync(to.path);
        f.deleteSync();
      }
      if (old.listSync().isEmpty) old.deleteSync();
    }
    if (old.parent.existsSync() && old.parent.listSync().isEmpty) {
      old.parent.deleteSync();
    }
  } catch (e) {
    debugPrint('Memindahkan folder cadangan: $e');
  }
}

final _oldName = RegExp(r'^catatku-(\d{8}|sebelum-pulihkan)\.json$');

/// Cadangan otomatis bernama "catatku-…" diberi nama baru supaya tetap bisa
/// dipulihkan, dirapikan, dan ikut terhapus saat data dihapus.
void adoptOldNames(String dir) {
  for (final f in Directory(dir).listSync().whereType<File>()) {
    final m = _oldName.firstMatch(p.basename(f.path));
    if (m == null) continue;
    try {
      final to = File(p.join(dir, 'celengin-${m[1]}.json'));
      if (to.existsSync() &&
          to.lastModifiedSync().isAfter(f.lastModifiedSync())) {
        f.deleteSync();
      } else {
        f.renameSync(to.path);
      }
    } catch (e) {
      debugPrint('Mengganti nama cadangan: $e');
    }
  }
}

final _private = <String>{};

/// Linux dan macOS: folder hanya bisa dibuka pemiliknya, bukan pengguna lain
/// di komputer yang sama. Sekali per folder selama aplikasi berjalan.
Future<void> ownerOnly(String dir) async {
  if (!(Platform.isLinux || Platform.isMacOS) || !_private.add(dir)) return;
  try {
    await Process.run('chmod', ['700', dir]);
  } catch (e) {
    debugPrint('Izin folder $dir: $e');
  }
}

/// Nama berkas cadangan otomatis. Berkas lain di folder yang sama (mis.
/// cadangan yang disimpan sendiri oleh pengguna) tidak pernah disentuh.
final _autoName = RegExp(r'^celengin-\d{8}\.json$');

/// Cadangan otomatis di [dir], terbaru di atas.
List<File> autoBackupsIn(String dir) =>
    Directory(dir)
        .listSync()
        .whereType<File>()
        .where((f) => _autoName.hasMatch(p.basename(f.path)))
        .toList()
      ..sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));

/// Keadaan sebelum pemulihan terakhir (lihat restoreData).
const undoBackupName = 'celengin-sebelum-pulihkan.json';

/// Salinan yang bisa dipulihkan di [dir]: cadangan otomatis, terbaru di atas,
/// lalu keadaan sebelum pemulihan terakhir.
List<File> localBackupsIn(String dir) {
  final undo = File(p.join(dir, undoBackupName));
  return [...autoBackupsIn(dir), if (undo.existsSync()) undo];
}

Future<List<LocalBackup>> listLocalBackups() async {
  final dir = await backupDir();
  return [
    if (dir != null)
      for (final f in localBackupsIn(dir))
        (
          path: f.path,
          at: f.lastModifiedSync(),
          size: f.lengthSync(),
          undo: p.basename(f.path) == undoBackupName,
        ),
  ];
}

Future<Uint8List> readLocalBackup(LocalBackup b) => File(b.path).readAsBytes();

Future<String?> saveUndoBackup(Uint8List json) async {
  final dir = await backupDir();
  return dir == null ? null : _write(dir, undoBackupName, json);
}

Future<int> countAutoBackups() async {
  final dir = await backupDir();
  return dir == null ? 0 : localBackupsIn(dir).length;
}

Future<void> deleteAutoBackups() async {
  final dir = await backupDir();
  if (dir == null) return;
  for (final f in localBackupsIn(dir)) {
    await f.delete();
  }
}

Future<String?> autoBackup(Uint8List json) async {
  final dir = await backupDir();
  return dir == null ? null : writeAutoBackup(dir, json);
}

Future<String> writeAutoBackup(String dir, Uint8List json) async {
  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final path = await _write(
    dir,
    'celengin-${now.year}${two(now.month)}${two(now.day)}.json',
    json,
  );
  for (final old in autoBackupsIn(dir).skip(5)) {
    try {
      await old.delete();
    } catch (e) {
      // Cadangan hari ini sudah tersimpan; yang lama dirapikan lain kali.
      debugPrint('Merapikan cadangan: $e');
    }
  }
  return path;
}

/// Ditulis ke berkas sementara dulu: bila terputus di tengah (baterai habis,
/// penyimpanan penuh), berkas lama dengan nama yang sama tidak rusak.
Future<String> _write(String dir, String name, Uint8List bytes) async {
  final f = File(p.join(dir, name));
  final tmp = File('${f.path}.tmp');
  try {
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(f.path);
  } catch (_) {
    if (await tmp.exists()) await tmp.delete();
    rethrow;
  }
  return f.path;
}
