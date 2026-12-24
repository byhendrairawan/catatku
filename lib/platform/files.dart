import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';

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

/// Pilih berkas cadangan: `.json`, atau `.json.gz` yang diunduh dari Google
/// Drive. Mengembalikan nama dan isinya.
Future<(String, String)?> pickBackup() async {
  // Android tidak mengenali akhiran .gz ganda, jadi saringannya longgar dan
  // isinya yang diperiksa saat dipulihkan.
  final f = await FilePicker.pickFile();
  if (f == null) return null;
  return (f.name, decodeBackup(await f.xFile.readAsBytes()));
}

/// Teks JSON dari isi berkas cadangan, dikompres gzip atau tidak.
String decodeBackup(List<int> bytes) {
  final gz = bytes.length > 2 && bytes[0] == 0x1f && bytes[1] == 0x8b;
  return utf8.decode(gz ? const GZipDecoder().decodeBytes(bytes) : bytes);
}

/// Berkas cadangan otomatis yang tersimpan di perangkat ini.
Future<int> countAutoBackups() => impl.countAutoBackups();

/// Menghapus semua cadangan otomatis di perangkat ini.
Future<void> deleteAutoBackups() => impl.deleteAutoBackups();

/// Cadangan otomatis ke folder aplikasi (bukan web). Menyimpan 5 terakhir.
Future<String?> autoBackup(String json) => impl.autoBackup(json);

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
