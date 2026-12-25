import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'backup.dart';
import 'files_io.dart' if (dart.library.js_interop) 'files_web.dart' as impl;

/// Pilih berkas teks (CSV/JSON) dan kembalikan isinya.
Future<String?> pickTextFile(List<String> extensions) async {
  final f = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: extensions,
  );
  if (f == null) return null;
  return utf8.decode(await f.xFile.readAsBytes(), allowMalformed: true);
}

/// Simpan berkas: dialog "Simpan sebagai" di desktop/HP, unduhan di web.
Future<bool> saveFile(
  String name,
  Uint8List bytes, {
  String mime = 'application/octet-stream',
}) async =>
    await FilePicker.saveFile(
      fileName: name,
      bytes: bytes,
      mimeType: mime,
      dialogTitle: 'Simpan $name',
    ) !=
    null;

/// Pilih berkas cadangan: `.json`, `.zip` dengan foto struk, atau `.json.gz`
/// dari Google Drive. Mengembalikan nama dan isinya.
Future<(String, BackupData)?> pickBackup() async {
  // Android tidak mengenali akhiran .gz ganda, jadi saringannya longgar dan
  // isinya yang diperiksa saat dipulihkan.
  final f = await FilePicker.pickFile();
  if (f == null) return null;
  return (f.name, readBackup(await f.xFile.readAsBytes()));
}

/// Berkas cadangan otomatis yang tersimpan di perangkat ini.
Future<int> countAutoBackups() => impl.countAutoBackups();

/// Menghapus semua cadangan otomatis di perangkat ini.
Future<void> deleteAutoBackups() => impl.deleteAutoBackups();

/// Cadangan otomatis ke folder aplikasi (bukan web). Menyimpan 5 terakhir.
Future<String?> autoBackup(Uint8List json) => impl.autoBackup(json);

/// Salinan yang tersimpan di perangkat ini. [undo] menandai keadaan sebelum
/// pemulihan terakhir.
typedef LocalBackup = ({String path, DateTime at, int size, bool undo});

/// Salinan yang bisa dipulihkan langsung dari aplikasi (kosong di web). Di
/// Android foldernya tidak bisa dibuka lewat aplikasi berkas.
Future<List<LocalBackup>> listLocalBackups() => impl.listLocalBackups();

Future<Uint8List> readLocalBackup(LocalBackup b) => impl.readLocalBackup(b);

/// Menyimpan keadaan sebelum pemulihan. Null di web.
Future<String?> saveUndoBackup(Uint8List json) => impl.saveUndoBackup(json);

/// Folder tempat cadangan otomatis disimpan (null di web).
Future<String?> backupDir() => impl.backupDir();

/// Pilih berkas apa saja dan kembalikan isinya.
Future<Uint8List?> pickBytes(List<String> extensions) async {
  final f = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: extensions,
  );
  return f?.xFile.readAsBytes();
}
