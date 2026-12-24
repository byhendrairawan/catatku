import 'dart:async';
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;

import '../data/models.dart';
import 'files.dart' show decodeBackup;

/// Klien OAuth Google bawaan (jenis "TV dan perangkat input terbatas").
/// Untuk aplikasi terpasang, "client secret" Google memang bukan rahasia
/// (lihat dokumentasi OAuth Google untuk aplikasi terpasang), jadi boleh
/// ikut di build. Bila kosong, pengguna menempelkan miliknya sendiri di
/// Pengaturan › Cadangan Google Drive › Pengaturan lanjutan.
const builtInDriveClientId = String.fromEnvironment('GDRIVE_CLIENT_ID');
const builtInDriveClientSecret = String.fromEnvironment('GDRIVE_CLIENT_SECRET');

/// Cakupan paling sempit: aplikasi hanya melihat berkas yang dibuatnya sendiri.
const driveScope = 'https://www.googleapis.com/auth/drive.file';
const driveFolderName = 'Catatku Cadangan';

/// Jumlah cadangan yang disimpan di Drive (yang lebih lama dihapus).
const driveKeep = 14;

class DeviceCode {
  DeviceCode({
    required this.deviceCode,
    required this.userCode,
    required this.verificationUrl,
    required this.interval,
    required this.expiresAt,
  });
  final String deviceCode, userCode, verificationUrl;
  final int interval;
  final DateTime expiresAt;
}

class DriveFile {
  DriveFile(this.id, this.name, this.createdAt, this.size);
  final String id, name;
  final DateTime createdAt;
  final int size;
}

class DriveException implements Exception {
  DriveException(this.message, {this.authLost = false});
  final String message;

  /// Izin dicabut/kedaluwarsa: pengguna harus menghubungkan ulang.
  final bool authLost;
  @override
  String toString() => message;
}

/// Penyimpanan token dan status di Settings.extra (database terenkripsi,
/// tidak ikut cadangan JSON maupun sinkron).
extension DriveSettings on Settings {
  String get driveClientId =>
      (extra['gd_client_id'] as String?)?.trim().nonEmpty ??
      builtInDriveClientId;
  String get driveClientSecret =>
      (extra['gd_client_secret'] as String?)?.trim().nonEmpty ??
      builtInDriveClientSecret;
  bool get driveConfigured => driveClientId.isNotEmpty;
  String? get driveRefresh => extra['gd_refresh'] as String?;
  bool get driveConnected => driveRefresh != null;
  String? get driveEmail => extra['gd_email'] as String?;
  String? get driveLast => extra['gd_last'] as String?; // yyyy-mm-dd
  String? get driveError => extra['gd_error'] as String?;
  bool get driveAuto => extra['gd_auto'] as bool? ?? true;
  set driveAuto(bool v) => extra['gd_auto'] = v;
}

extension on String {
  String? get nonEmpty => isEmpty ? null : this;
}

/// Cadangan ke Google Drive lewat OAuth "device flow": pengguna membuka
/// google.com/device di HP/laptop mana pun dan mengetik kode. Cara ini sama
/// di Android, Linux, Windows, dan macOS tanpa plugin khusus per platform.
class DriveClient {
  DriveClient(this.settings, {http.Client? client})
    : _http = client ?? http.Client();
  final Settings settings;
  final http.Client _http;
  String? _access;
  bool _folderOk = false;
  DateTime _accessExp = DateTime(2000);

  static const _oauth = 'https://oauth2.googleapis.com';
  static const _api = 'https://www.googleapis.com/drive/v3';
  static const _upload = 'https://www.googleapis.com/upload/drive/v3';

  Map<String, dynamic> _json(http.Response r) {
    try {
      return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  // ------------------------------------------------------------ masuk

  Future<DeviceCode> startDeviceFlow() async {
    if (!settings.driveConfigured) {
      throw DriveException('Client ID Google belum diisi.');
    }
    final r = await _http.post(
      Uri.parse('$_oauth/device/code'),
      body: {'client_id': settings.driveClientId, 'scope': '$driveScope email'},
    );
    final j = _json(r);
    if (r.statusCode != 200) {
      throw DriveException(
        'Google menolak permintaan: ${j['error_description'] ?? j['error'] ?? r.statusCode}',
      );
    }
    return DeviceCode(
      deviceCode: j['device_code'] as String,
      userCode: j['user_code'] as String,
      verificationUrl:
          (j['verification_url'] ?? j['verification_uri']) as String? ??
          'https://www.google.com/device',
      interval: (j['interval'] as num?)?.toInt() ?? 5,
      expiresAt: DateTime.now().add(
        Duration(seconds: (j['expires_in'] as num?)?.toInt() ?? 1800),
      ),
    );
  }

  /// Menunggu pengguna menyetujui. Mengembalikan true bila tersambung,
  /// false bila dibatalkan lewat [cancelled] atau kode kedaluwarsa.
  Future<bool> waitForApproval(
    DeviceCode code, {
    bool Function()? cancelled,
    Duration Function(int seconds)? delay,
  }) async {
    var interval = code.interval;
    while (DateTime.now().isBefore(code.expiresAt)) {
      await Future<void>.delayed(
        delay?.call(interval) ?? Duration(seconds: interval),
      );
      if (cancelled?.call() ?? false) return false;
      final r = await _http.post(
        Uri.parse('$_oauth/token'),
        body: {
          'client_id': settings.driveClientId,
          'client_secret': settings.driveClientSecret,
          'device_code': code.deviceCode,
          'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
        },
      );
      final j = _json(r);
      if (r.statusCode == 200) {
        settings.extra['gd_refresh'] = j['refresh_token'];
        settings.extra.remove('gd_error');
        settings.extra.remove('gd_folder');
        _setAccess(j);
        settings.extra['gd_email'] = _emailFromIdToken(j['id_token']);
        return true;
      }
      switch (j['error']) {
        case 'authorization_pending':
          continue;
        case 'slow_down':
          interval += 5;
          continue;
        case 'access_denied':
          throw DriveException('Izin ditolak di halaman Google.');
        case 'expired_token':
          return false;
        default:
          throw DriveException(
            'Gagal masuk: ${j['error_description'] ?? j['error'] ?? r.statusCode}',
          );
      }
    }
    return false;
  }

  static String? _emailFromIdToken(Object? idToken) {
    if (idToken is! String) return null;
    try {
      final part = idToken.split('.')[1];
      final j = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(part))),
      ) as Map<String, dynamic>;
      return j['email'] as String?;
    } catch (_) {
      return null;
    }
  }

  void _setAccess(Map<String, dynamic> j) {
    _access = j['access_token'] as String?;
    _accessExp = DateTime.now().add(
      Duration(seconds: ((j['expires_in'] as num?)?.toInt() ?? 3600) - 60),
    );
  }

  Future<String> _token() async {
    if (_access != null && DateTime.now().isBefore(_accessExp)) {
      return _access!;
    }
    final refresh = settings.driveRefresh;
    if (refresh == null) {
      throw DriveException('Belum terhubung ke Google Drive.', authLost: true);
    }
    final r = await _http.post(
      Uri.parse('$_oauth/token'),
      body: {
        'client_id': settings.driveClientId,
        'client_secret': settings.driveClientSecret,
        'refresh_token': refresh,
        'grant_type': 'refresh_token',
      },
    );
    final j = _json(r);
    if (r.statusCode != 200) {
      final lost = j['error'] == 'invalid_grant';
      throw DriveException(
        lost
            ? 'Izin Google Drive dicabut atau kedaluwarsa. Hubungkan ulang.'
            : 'Gagal memperbarui akses Google: ${j['error'] ?? r.statusCode}',
        authLost: lost,
      );
    }
    _setAccess(j);
    return _access!;
  }

  Future<void> disconnect() async {
    final refresh = settings.driveRefresh;
    if (refresh != null) {
      try {
        await _http.post(Uri.parse('$_oauth/revoke'), body: {'token': refresh});
      } catch (_) {
        // Tetap putuskan di perangkat walau server tidak terjangkau.
      }
    }
    for (final k in ['gd_refresh', 'gd_email', 'gd_folder', 'gd_error']) {
      settings.extra.remove(k);
    }
    _access = null;
    _folderOk = false;
  }

  // ------------------------------------------------------------ berkas

  Future<Map<String, String>> _auth([Map<String, String>? more]) async => {
    'Authorization': 'Bearer ${await _token()}',
    ...?more,
  };

  void _check(http.Response r, String what) {
    if (r.statusCode >= 200 && r.statusCode < 300) return;
    if (r.statusCode == 401) {
      _access = null;
      throw DriveException('Akses Google kedaluwarsa, coba lagi.');
    }
    final e = _json(r)['error'];
    final msg = (e is Map ? e['message'] : e) ?? r.statusCode;
    throw DriveException('$what gagal: $msg');
  }

  Future<String> _folder() async {
    final cached = settings.extra['gd_folder'] as String?;
    if (cached != null && _folderOk) return cached;
    if (cached != null) {
      // Foldernya bisa sudah dihapus dari Drive. Mengunggah ke folder di tempat
      // sampah tetap "berhasil", padahal isinya ikut terhapus 30 hari lagi.
      final r = await _http.get(
        Uri.parse('$_api/files/$cached?fields=id,trashed'),
        headers: await _auth(),
      );
      if (r.statusCode != 404) _check(r, 'Memeriksa folder');
      if (r.statusCode != 404 && _json(r)['trashed'] != true) {
        _folderOk = true;
        return cached;
      }
      settings.extra.remove('gd_folder');
    }
    const q =
        "name = '$driveFolderName' and mimeType = 'application/vnd.google-apps.folder' and trashed = false";
    final r = await _http.get(
      Uri.parse('$_api/files')
          .replace(queryParameters: {'q': q, 'fields': 'files(id)'}),
      headers: await _auth(),
    );
    _check(r, 'Mencari folder');
    final files = ((_json(r)['files'] as List?) ?? []).cast<Map>();
    String id;
    if (files.isNotEmpty) {
      id = files.first['id'] as String;
    } else {
      final c = await _http.post(
        Uri.parse('$_api/files?fields=id'),
        headers: await _auth({'Content-Type': 'application/json'}),
        body: jsonEncode({
          'name': driveFolderName,
          'mimeType': 'application/vnd.google-apps.folder',
        }),
      );
      _check(c, 'Membuat folder');
      id = _json(c)['id'] as String;
    }
    settings.extra['gd_folder'] = id;
    _folderOk = true;
    return id;
  }

  Future<List<DriveFile>> list() async {
    final folder = await _folder();
    final r = await _http.get(
      Uri.parse('$_api/files').replace(
        queryParameters: {
          'q': "'$folder' in parents and trashed = false",
          'orderBy': 'createdTime desc',
          'pageSize': '100',
          'fields': 'files(id,name,createdTime,size)',
        },
      ),
      headers: await _auth(),
    );
    _check(r, 'Membaca daftar cadangan');
    return [
      for (final f in (_json(r)['files'] as List? ?? []).cast<Map>())
        DriveFile(
          f['id'] as String,
          f['name'] as String,
          DateTime.tryParse(f['createdTime'] as String? ?? '')?.toLocal() ??
              DateTime(2000),
          int.tryParse('${f['size'] ?? 0}') ?? 0,
        ),
    ];
  }

  /// Mengunggah cadangan JSON (dikompres gzip) lalu merapikan yang lama.
  Future<DriveFile> upload(String json, {DateTime? now}) async {
    final folder = await _folder();
    final t = now ?? DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final name =
        'catatku-${t.year}${two(t.month)}${two(t.day)}-${two(t.hour)}${two(t.minute)}.json.gz';
    final data = const GZipEncoder().encodeBytes(utf8.encode(json));
    const boundary = 'catatku-batas-unggah';
    final meta = jsonEncode({
      'name': name,
      'parents': [folder],
      'mimeType': 'application/gzip',
    });
    final body = <int>[
      ...utf8.encode(
        '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$meta\r\n'
        '--$boundary\r\nContent-Type: application/gzip\r\n\r\n',
      ),
      ...data,
      ...utf8.encode('\r\n--$boundary--'),
    ];
    final r = await _http.post(
      Uri.parse(
        '$_upload/files?uploadType=multipart&fields=id,name,createdTime,size',
      ),
      headers: await _auth({
        'Content-Type': 'multipart/related; boundary=$boundary',
      }),
      body: body,
    );
    _check(r, 'Mengunggah cadangan');
    final j = _json(r);
    try {
      await _prune();
    } catch (e) {
      // Cadangannya sudah tersimpan; yang lama dirapikan lain kali.
      debugPrint('Merapikan cadangan Drive gagal: $e');
    }
    return DriveFile(j['id'] as String, name, t, data.length);
  }

  Future<void> _prune() async {
    final all = await list();
    for (final f in all.skip(driveKeep)) {
      await delete(f.id);
    }
  }

  /// Menghapus satu cadangan dari Drive (permanen).
  Future<void> delete(String id) async {
    final r = await _http.delete(
      Uri.parse('$_api/files/$id'),
      headers: await _auth(),
    );
    if (r.statusCode != 404) _check(r, 'Menghapus cadangan');
  }

  /// Mengunduh satu cadangan dan mengembalikan teks JSON-nya.
  Future<String> download(String id) async {
    final r = await _http.get(
      Uri.parse('$_api/files/$id?alt=media'),
      headers: await _auth(),
    );
    _check(r, 'Mengunduh cadangan');
    return decodeBackup(r.bodyBytes);
  }
}
