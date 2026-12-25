/// Isi berkas cadangan: catatan (JSON) dan, bila diminta, foto struknya.
library;

import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show Uint8List, debugPrint;

import '../data/models.dart';
import '../data/repository.dart';
import 'attach.dart';

/// Seluruh catatan sebagai JSON. Foto struk hanya disebut namanya.
String exportJson(Repository r) => const JsonEncoder.withIndent(' ').convert({
  'app': 'catatku',
  'version': 1,
  for (final t in dataTables) t: [for (final e in r.all(t)) e.toJson()],
});

/// Membaca teks cadangan JSON menjadi daftar entitas. Baris yang rusak
/// dilewati supaya data lain tetap bisa diselamatkan; banyaknya dilaporkan ke
/// [onSkipped]. Melempar [FormatException] bila bukan cadangan Catatku.
List<Entity> parseBackup(String text, {void Function(int n)? onSkipped}) {
  final j = jsonDecode(text);
  if (j is! Map || j['app'] != 'catatku') {
    throw const FormatException('Bukan cadangan Catatku');
  }
  final out = <Entity>[];
  var bad = 0;
  for (final MapEntry(key: t, value: rows) in j.entries) {
    if (rows is! List) continue;
    if (!dataTables.contains(t)) {
      bad += rows.length; // dibuat oleh versi yang lebih baru
      continue;
    }
    for (final row in rows) {
      try {
        out.add(entityFromJson('$t', Map<String, dynamic>.from(row as Map)));
      } catch (e) {
        bad++;
        debugPrint('Baris cadangan $t dilewati: $e');
      }
    }
  }
  if (out.isEmpty && bad > 0) {
    throw const FormatException('Isi cadangan rusak');
  }
  if (bad > 0) onSkipped?.call(bad);
  return out;
}

/// Hasil memulihkan: banyaknya data, baris yang tidak terbaca, dan foto struk
/// yang tidak ditemukan di cadangan maupun di perangkat ini.
typedef Restored = ({int rows, int bad, int lostPhotos});

/// Pesan setelah memulihkan.
String restoredMessage(Restored x, [String from = '']) =>
    '${x.rows} data dipulihkan$from'
    '${x.bad == 0 ? '' : ', ${x.bad} tidak terbaca (perbarui aplikasi lalu coba lagi)'}'
    '${x.lostPhotos == 0 ? '' : ', ${x.lostPhotos} foto struk tidak ditemukan'}';

/// Isi berkas cadangan yang sudah dibuka: teks JSON dan foto per nama berkas.
class BackupData {
  BackupData(this.text, [this.photos = const {}]);
  final String text;
  final Map<String, Uint8List> photos;
}

const _jsonName = 'catatku.json';
const _photoDir = 'struk/';

/// Foto di atas batas ini tidak dimuat ke satu berkas: seluruh isinya harus
/// muat di memori HP saat disimpan.
const maxPhotoBytes = 120 * 1024 * 1024;

/// Nama berkas foto struk dari catatan yang masih ada.
Set<String> photoNames(Repository r) => {
  for (final t in r.allTxns)
    if (t.attachment != null) ?receiptName(t.attachment!),
};

/// Berkas cadangan siap simpan. Tanpa foto bentuknya `.json` seperti biasa;
/// dengan foto menjadi `.zip` berisi JSON yang sama dan folder `struk`.
/// [skipped] true bila fotonya terlalu besar sehingga tidak disertakan.
Future<({String ext, Uint8List bytes, int photos, bool skipped})> makeBackup(
  Repository r, {
  required bool withPhotos,
  int limit = maxPhotoBytes,
}) async {
  final json = utf8.encode(exportJson(r));
  final photos = <String, Uint8List>{};
  var size = 0;
  if (withPhotos) {
    for (final name in photoNames(r)) {
      final b = await readReceipt(name);
      if (b == null) continue;
      size += b.length;
      if (size > limit) break;
      photos[name] = b;
    }
  }
  if (photos.isEmpty || size > limit) {
    return (ext: 'json', bytes: json, photos: 0, skipped: size > limit);
  }
  final zip = Archive()..addFile(ArchiveFile.bytes(_jsonName, json));
  for (final MapEntry(key: name, value: b) in photos.entries) {
    // Foto sudah terkompres, jadi cukup disimpan apa adanya.
    zip.addFile(ArchiveFile.noCompress('$_photoDir$name', b.length, b));
  }
  return (
    ext: 'zip',
    bytes: ZipEncoder().encodeBytes(zip),
    photos: photos.length,
    skipped: false,
  );
}

/// Membuka berkas cadangan: `.json`, `.json.gz` (Google Drive), atau `.zip`.
BackupData readBackup(List<int> bytes) {
  final zipped = bytes.length > 3 && bytes[0] == 0x50 && bytes[1] == 0x4b;
  if (!zipped) return BackupData(decodeBackup(bytes));
  final zip = ZipDecoder().decodeBytes(bytes);
  final json = zip.findFile(_jsonName);
  if (json == null) throw const FormatException('Bukan cadangan Catatku');
  return BackupData(utf8.decode(json.content), {
    for (final f in zip.files)
      if (f.isFile && f.name.startsWith(_photoDir))
        // Hanya nama berkas polos: isi zip tidak boleh menunjuk folder lain.
        if (f.name.substring(_photoDir.length) case final n
            when receiptName(n) == n)
          n: f.content,
  });
}

/// Teks JSON dari isi berkas cadangan, dikompres gzip atau tidak.
String decodeBackup(List<int> bytes) {
  final gz = bytes.length > 2 && bytes[0] == 0x1f && bytes[1] == 0x8b;
  return utf8.decode(gz ? const GZipDecoder().decodeBytes(bytes) : bytes);
}

/// Memulihkan [data] ke [r]. Foto yang tidak ada di berkasnya dicari di
/// perangkat, lalu lewat [fetch] (Google Drive). Foto yang gagal tidak
/// menggagalkan catatannya.
Future<Restored> restoreData(
  Repository r,
  BackupData data, {
  Future<List<int>?> Function(String name)? fetch,
}) async {
  var bad = 0, lost = 0;
  final list = parseBackup(data.text, onSkipped: (n) => bad = n);
  final later = <String>{};
  for (final t in list.whereType<Txn>()) {
    final name = t.attachment == null ? null : receiptName(t.attachment!);
    if (name == null) continue;
    final bytes = data.photos[name];
    final mine = r.txn(t.id)?.attachment;
    if (bytes != null) {
      try {
        t.attachment = await importReceipt(name, bytes) ?? name;
        continue;
      } catch (e) {
        debugPrint('Foto $name tidak tersimpan: $e');
      }
    } else if (mine != null && mine.startsWith('data:')) {
      t.attachment = mine; // web: fotonya ada di catatan yang ditimpa
      continue;
    }
    t.attachment = name;
    if (!t.deleted) later.add(name);
  }
  final n = await r.restoreBackup(list);
  for (final name in later) {
    if (await receiptPath(name) != null) continue;
    try {
      final b = await fetch?.call(name);
      if (b != null && await importReceipt(name, b) != null) continue;
    } catch (e) {
      debugPrint('Foto $name tidak terunduh: $e');
    }
    lost++;
  }
  return (rows: n, bad: bad, lostPhotos: lost);
}
