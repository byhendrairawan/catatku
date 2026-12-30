/// Isi berkas cadangan: catatan (JSON) dan, bila diminta, foto struknya.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../data/models.dart';
import '../data/repository.dart';
import 'attach.dart';
import 'files.dart';

/// Seluruh catatan sebagai JSON. Foto struk hanya disebut namanya. [added]
/// hanya untuk salinan sebelum pemulihan (lihat [undoJson]).
Json _snapshot(Repository r, {List<(String, String)>? added}) => {
  'app': 'catatku',
  'version': 1,
  'made_at': DateTime.now().toUtc().toIso8601String(),
  // Bukan daftar, jadi versi lama melewatinya tanpa menganggapnya rusak.
  'settings': portableSettings(r.settings),
  if (added != null)
    'undo': {
      'added': [
        for (final (t, id) in added) [t, id],
      ],
    },
  // Kunci buku bersama tidak pernah masuk berkas cadangan.
  for (final t in dataTables)
    t: [
      for (final e in r.all(t))
        e is Book ? (e.toJson()..remove('share')) : e.toJson(),
    ],
};

String exportJson(Repository r) => jsonEncode(_snapshot(r));

/// Seperti [exportJson], tetapi ditulis sedikit demi sedikit supaya layar tidak
/// tersendat saat cadangan harian berjalan di latar. Isinya tetap satu keadaan
/// yang utuh: semuanya disalin dulu sebelum mulai menulis.
Future<Uint8List> exportBytes(
  Repository r, {
  List<(String, String)>? added,
}) async {
  final out = BytesBuilder(copy: false);
  final enc = JsonUtf8Encoder();
  void text(String s) => out.add(utf8.encode(s));
  var first = true;
  text('{');
  for (final MapEntry(key: k, value: v) in _snapshot(r, added: added).entries) {
    text('${first ? '' : ','}${jsonEncode(k)}:');
    first = false;
    if (v is! List) {
      out.add(enc.convert(v));
      continue;
    }
    text('[');
    for (var i = 0; i < v.length; i++) {
      if (i > 0) text(',');
      out.add(enc.convert(v[i]));
      if (i % 500 == 499) await Future<void>.delayed(Duration.zero);
    }
    text(']');
  }
  text('}');
  return out.takeBytes();
}

bool _isInt(Object? v, int min, int max) => v is int && v >= min && v <= max;
bool _isStrings(Object? v) => v is List && v.every((e) => e is String);

/// Pengaturan yang ikut cadangan, dengan pemeriksa isinya: berkas cadangan bisa
/// berasal dari mana saja. PIN, token, kunci, dan izin tidak pernah ikut.
final _portable = <String, bool Function(Object?)>{
  'theme': (v) => const {'system', 'light', 'dark'}.contains(v),
  'currencySymbol': (v) => v is String && v.length <= 8,
  'showSymbol': (v) => v is bool,
  'thousandsSeparator': (v) => v is bool,
  'monthStart': (v) => _isInt(v, 1, 28),
  'weekStart': (v) => _isInt(v, 1, 7),
  'goldPrice': (v) => _isInt(v, 0, 1000000000000),
  'palette': (v) => v is String,
  'tabColors': (v) => v is bool,
  'amoled': (v) => v is bool,
  'iconStyle': (v) => const {'illus', 'emoji', 'line'}.contains(v),
  'simple': (v) => v is bool,
  'home_order': _isStrings,
  'watch_limits': (v) => v is Map && v.values.every((e) => _isInt(e, 0, 100)),
  'rent_months': (v) => _isInt(v, 0, 12),
  'home_hidden': _isStrings,
  'profile': (v) => v is String,
  'badges': (v) => v is Map && v.values.every((e) => e is String),
  'wonChallenges': _isStrings,
};

Json portableSettings(Settings s) => {
  for (final MapEntry(key: k, value: v) in s.toJson().entries)
    if (_portable[k]?.call(v) ?? false) k: v,
};

/// Memasang pengaturan dari cadangan; isian yang tidak dikenali dilewati.
void applyPortableSettings(Settings s, Map<Object?, Object?> from) {
  final ok = <String, Object?>{
    for (final MapEntry(key: k, value: v) in from.entries)
      if (k is String && (_portable[k]?.call(v) ?? false)) k: v,
  };
  final merged = Settings.fromJson({...s.toJson(), ...ok});
  s
    ..theme = merged.theme
    ..currencySymbol = merged.currencySymbol
    ..showSymbol = merged.showSymbol
    ..thousandsSeparator = merged.thousandsSeparator
    ..monthStart = merged.monthStart
    ..weekStart = merged.weekStart
    ..goldPrice = merged.goldPrice
    ..extra = merged.extra;
}

/// Membaca teks cadangan JSON menjadi daftar entitas. Baris yang rusak
/// dilewati supaya data lain tetap bisa diselamatkan; banyaknya dilaporkan ke
/// [onSkipped]. Melempar [FormatException] bila bukan cadangan Celengin.
List<Entity> parseBackup(String text, {void Function(int n)? onSkipped}) =>
    _parse(jsonDecode(text), onSkipped);

List<Entity> _parse(Object? j, [void Function(int n)? onSkipped]) {
  if (j is! Map || j['app'] != 'catatku') {
    throw const FormatException('Bukan cadangan Celengin');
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
typedef Restored = ({int rows, int bad, int lostPhotos, bool canUndo});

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

  /// Dibaca sekali saja: isinya bisa beberapa MB, dan dipakai untuk pratinjau
  /// lalu untuk memulihkan.
  late final Object? json = jsonDecode(text);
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
  final json = await exportBytes(r);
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
  if (json == null) throw const FormatException('Bukan cadangan Celengin');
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
  final list = _parse(data.json, (n) => bad = n);
  final fresh = !r.worthBackup;
  final canUndo = !fresh && await _saveUndo(r, list);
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
  final (settings, drop) = _extras(data.json as Map);
  final n = await r.restoreBackup(list, drop: drop);
  // Hanya di perangkat yang masih kosong: pengaturan yang sudah dipilih sendiri
  // di perangkat ini tidak ditimpa.
  if (fresh && settings != null) {
    applyPortableSettings(r.settings, settings);
    await r.saveSettings();
  }
  var fails = 0;
  await pooled(later, 4, (name) async {
    if (await receiptPath(name) != null) return;
    // Jaringan sudah jelas putus: jangan menunggu satu per satu.
    if (fails < 3) {
      try {
        final b = await fetch?.call(name);
        if (b != null && await importReceipt(name, b) != null) {
          fails = 0;
          return;
        }
      } catch (e) {
        fails++;
        debugPrint('Foto $name tidak terunduh: $e');
      }
    }
    lost++;
  });
  return (rows: n, bad: bad, lostPhotos: lost, canUndo: canUndo);
}

/// Pengaturan dan daftar baris yang harus dibuang dari isi cadangan.
(Map<Object?, Object?>?, List<(String, String)>) _extras(
  Map<Object?, Object?> j,
) {
  final undo = j['undo'];
  final added = undo is Map ? undo['added'] : null;
  return (
    j['settings'] is Map ? j['settings'] as Map : null,
    [
      if (added is List)
        for (final e in added)
          if (e case [final String t, final String id]) (t, id),
    ],
  );
}

/// Menyimpan keadaan sekarang sebelum ditimpa [list], supaya pemulihan yang
/// keliru bisa dibatalkan. False bila tidak tersimpan (web, atau ruang penuh);
/// pemulihannya tetap jalan.
Future<bool> _saveUndo(Repository r, List<Entity> list) async {
  try {
    final added = [
      for (final e in list)
        if (!e.deleted && (r.byId(tableOf(e), e.id)?.deleted ?? true))
          (tableOf(e), e.id),
    ];
    return await saveUndoBackup(await exportBytes(r, added: added)) != null;
  } catch (e) {
    debugPrint('Salinan sebelum pemulihan gagal: $e');
    return false;
  }
}

/// Menjalankan [f] untuk tiap isi [items], paling banyak [n] sekaligus. Berhenti
/// dan meneruskan galat pertama bila [f] gagal.
Future<void> pooled<T>(
  Iterable<T> items,
  int n,
  Future<void> Function(T) f,
) async {
  final it = items.iterator;
  var stop = false;
  Future<void> worker() async {
    while (!stop && it.moveNext()) {
      try {
        await f(it.current);
      } catch (_) {
        stop = true;
        rethrow;
      }
    }
  }

  await Future.wait([for (var i = 0; i < n; i++) worker()]);
}

/// Ringkasan isi cadangan untuk diperiksa sebelum dipulihkan.
typedef BackupInfo = ({
  int txns,
  int accounts,
  int photos,
  DateTime? lastTxn,
  DateTime? madeAt,
  bool undo,
});

BackupInfo inspectBackup(BackupData data) {
  final list = _parse(data.json);
  final txns = list.whereType<Txn>().where((t) => !t.deleted);
  final j = data.json as Map;
  DateTime? last;
  for (final t in txns) {
    if (last == null || t.occurredAt.isAfter(last)) last = t.occurredAt;
  }
  return (
    txns: txns.length,
    accounts: list.whereType<Account>().where((a) => !a.deleted).length,
    photos: data.photos.length,
    lastTxn: last,
    madeAt: DateTime.tryParse('${j['made_at']}')?.toLocal(),
    undo: j['undo'] is Map,
  );
}
