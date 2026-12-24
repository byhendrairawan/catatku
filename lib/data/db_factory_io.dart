import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';
import 'package:sembast/utils/sembast_import_export.dart';

import '../platform/files_io.dart' show ownerOnly;
import 'db_crypto.dart';
import 'db_status.dart';

export 'db_status.dart';

/// Nama berkas database terenkripsi (berkas lama tanpa enkripsi: [name]).
const secureDbName = 'catatku-aman.db';

Future<Database> openAppDatabase(String name) async {
  final dir = await getApplicationSupportDirectory();
  await dir.create(recursive: true);
  // Folder ini juga memuat sesi akun sinkron dan foto struk.
  await ownerOnly(dir.path);
  if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
    await holdDbLock(dir.path);
  }
  return openSecureDatabase(
    dir.path,
    name,
    Platform.isLinux ? LinuxKeyVault() : SecureKeyVault(),
  );
}

RandomAccessFile? _lock;

/// Memegang kunci berkas selama aplikasi berjalan (dilepas sistem saat aplikasi
/// tertutup, juga bila mati mendadak). Melempar [DbInUse] bila dipegang yang lain.
Future<void> holdDbLock(String dir) async {
  if (_lock != null) return;
  final RandomAccessFile f;
  try {
    f = await File(p.join(dir, 'catatku.lock')).open(mode: FileMode.write);
  } catch (e) {
    debugPrint('Berkas kunci tidak bisa dibuat: $e');
    return;
  }
  try {
    await f.lock(FileLock.exclusive);
    _lock = f;
  } on FileSystemException catch (e) {
    await f.close();
    // Hanya "sedang dipakai" yang menghentikan aplikasi (EACCES/EAGAIN, atau
    // ERROR_LOCK_VIOLATION di Windows); sistem berkas tanpa dukungan kunci,
    // mis. folder jaringan, tetap bisa dipakai.
    if (const {11, 13, 33, 35}.contains(e.osError?.errorCode)) {
      throw const DbInUse();
    }
    debugPrint('Kunci berkas tidak didukung: $e');
  }
}

/// Membuka database terenkripsi. Data lama tanpa enkripsi dipindahkan sekali
/// dengan aman: salinan terenkripsi ditulis ke berkas sementara, diperiksa
/// jumlah barisnya, baru diganti namanya; berkas lama dihapus paling akhir.
/// Bila penyimpanan kunci perangkat tidak tersedia, database lama tetap dipakai.
Future<Database> openSecureDatabase(
  String dir,
  String name,
  KeyVault vault,
) async {
  final f = databaseFactoryIo;
  final plain = p.join(dir, name);
  final secure = p.join(dir, secureDbName);
  final tmp = '$secure.tmp';
  DbStatus.encrypted = false;
  DbStatus.problem = null;
  DbStatus.migrated = false;

  if (File(secure).existsSync()) {
    String? key;
    Object? cause;
    try {
      key = await vault.read();
    } catch (e) {
      cause = e;
    }
    if (key == null) throw DbKeyMissing(secure, cause ?? 'kunci kosong');
    final Database db;
    try {
      db = await f.openDatabase(secure, codec: dbCodec(key));
    } catch (e) {
      // Kunci di brankas tidak cocok (mis. keyring diganti) atau berkas rusak:
      // tampilkan layar pemulihan, jangan sampai aplikasi macet di layar kosong.
      throw DbKeyMissing(secure, e);
    }
    DbStatus.encrypted = true;
    // Sisa pemindahan yang terputus setelah berkas aman sudah lengkap.
    await _delete(plain);
    await _delete(tmp);
    return db;
  }

  final key = await _ensureKey(vault);
  if (key == null) {
    DbStatus.problem = 'Penyimpanan kunci di perangkat ini tidak tersedia, jadi data disimpan tanpa enkripsi.';
    return f.openDatabase(plain);
  }
  if (!File(plain).existsSync()) {
    final db = await f.openDatabase(secure, codec: dbCodec(key));
    DbStatus.encrypted = true;
    return db;
  }

  try {
    final old = await f.openDatabase(plain);
    final export = await exportDatabase(old);
    final want = await _counts(old);
    await old.close();
    await _delete(tmp);
    final copy = await importDatabase(export, f, tmp, codec: dbCodec(key));
    await copy.close();
    final check = await f.openDatabase(tmp, codec: dbCodec(key));
    final got = await _counts(check);
    await check.close();
    if (!mapEquals(want, got)) {
      throw StateError('jumlah baris berbeda: $want vs $got');
    }
    await File(tmp).rename(secure);
    await _delete(plain);
    DbStatus.migrated = true;
  } catch (e) {
    debugPrint('Enkripsi database gagal, memakai berkas lama: $e');
    await _delete(tmp);
    DbStatus.problem = 'Data belum bisa dienkripsi ($e).';
    return f.openDatabase(plain);
  }
  final db = await f.openDatabase(secure, codec: dbCodec(key));
  DbStatus.encrypted = true;
  return db;
}

/// Membaca kunci, atau membuat yang baru lalu membacanya ulang untuk memastikan
/// kunci benar-benar tersimpan sebelum dipakai.
Future<String?> _ensureKey(KeyVault vault) async {
  try {
    final have = await vault.read();
    if (have != null && have.isNotEmpty) return have;
    final k = newDbKey();
    await vault.write(k);
    return await vault.read() == k ? k : null;
  } catch (e) {
    debugPrint('Penyimpanan kunci tidak tersedia: $e');
    return null;
  }
}

Future<Map<String, int>> _counts(Database db) async {
  final export = await exportDatabase(db);
  return {
    for (final s in (export['stores'] as List? ?? const []))
      (s as Map)['name'] as String: (s['keys'] as List).length,
  };
}

Future<void> _delete(String path) async {
  final file = File(path);
  if (file.existsSync()) await file.delete();
}

/// Kunci disimpan di Keystore (Android), Keychain (iOS/macOS),
/// libsecret (Linux), atau DPAPI (Windows).
class SecureKeyVault implements KeyVault {
  static const _k = 'catatku_db_key_v1';
  final _s = const FlutterSecureStorage(
    // Jangan pernah menghapus isi penyimpanan saat ada galat: kunci yang hilang
    // berarti database tidak bisa dibuka lagi.
    aOptions: AndroidOptions(resetOnError: false),
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );
  @override
  Future<String?> read() => _s.read(key: _k);
  @override
  Future<void> write(String value) => _s.write(key: _k, value: value);
}

/// Linux: kunci disimpan lewat saluran native `catatku/keyvault`
/// (linux/runner/key_vault.cc). Plugin flutter_secure_storage_linux menutup
/// aplikasi secara paksa bila dialog keyring dibatalkan atau Secret Service
/// tidak tersedia; saluran ini mengembalikan galat biasa. Isinya sama dengan
/// format plugin (objek JSON), jadi kunci yang sudah ada tetap terbaca.
class LinuxKeyVault implements KeyVault {
  LinuxKeyVault([MethodChannel? channel])
    : _ch = channel ?? const MethodChannel('catatku/keyvault');
  static const _k = SecureKeyVault._k;
  final MethodChannel _ch;

  Future<Map<String, dynamic>> _blob() async {
    final raw = await _ch.invokeMethod<String>('read');
    if (raw == null || raw.isEmpty) return {};
    final j = jsonDecode(raw);
    return j is Map<String, dynamic> ? j : {};
  }

  @override
  Future<String?> read() async {
    final v = (await _blob())[_k];
    return v is String && v.isNotEmpty ? v : null;
  }

  @override
  Future<void> write(String value) async {
    final blob = await _blob()
      ..[_k] = value;
    await _ch.invokeMethod<void>('write', jsonEncode(blob));
  }
}

/// Memindahkan database yang tidak bisa dibuka ke samping supaya aplikasi bisa
/// mulai lagi (berkasnya tetap disimpan, tidak dihapus).
Future<void> setAsideLockedDatabase(String path) async {
  final n = DateTime.now().millisecondsSinceEpoch;
  await File(path).rename('$path.terkunci-$n');
}
