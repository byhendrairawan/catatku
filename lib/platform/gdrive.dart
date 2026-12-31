import 'dart:async';
import 'dart:convert';
import 'dart:typed_data' show BytesBuilder;

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show compute, debugPrint;
import 'package:http/http.dart' as http;

import '../data/models.dart';
import 'backup.dart' show decodeBackup;

/// Klien OAuth Google bawaan (jenis "TV dan perangkat input terbatas").
/// Untuk aplikasi terpasang, "client secret" Google memang bukan rahasia
/// (lihat dokumentasi OAuth Google untuk aplikasi terpasang), jadi boleh
/// ikut di build. Bila kosong, pengguna menempelkan miliknya sendiri di
/// Pengaturan › Cadangan Google Drive › Pengaturan lanjutan.
const builtInDriveClientId = String.fromEnvironment('GDRIVE_CLIENT_ID');
const builtInDriveClientSecret = String.fromEnvironment('GDRIVE_CLIENT_SECRET');

/// Cakupan paling sempit: aplikasi hanya melihat berkas yang dibuatnya sendiri.
const driveScope = 'https://www.googleapis.com/auth/drive.file';

/// Nama folder selama aplikasi ini masih bernama Catatku. Folder lama tetap
/// dipakai (hanya namanya yang diganti) supaya cadangannya tidak terpisah.
const _oldFolderNames = {
  driveFolderName: 'Catatku Cadangan',
  drivePhotoFolderName: 'Catatku Foto Struk',
};
const driveFolderName = 'Celengin Cadangan';

/// Foto struk ditaruh di folder terpisah: versi lama merapikan isi folder
/// cadangan dan akan ikut menghapus apa pun yang ada di dalamnya.
const drivePhotoFolderName = 'Celengin Foto Struk';

/// Jumlah cadangan terbaru yang selalu disimpan di Drive. Dari yang lebih lama
/// disisakan satu per hari dan satu per bulan (lihat [expiredBackups]).
const driveKeep = 14, driveKeepDays = 14, driveKeepMonths = 6;

/// Cadangan yang boleh dihapus dari [files] (terbaru di atas). Menghitung
/// jumlahnya saja tidak cukup: beberapa kali "Cadangkan sekarang", atau dua
/// perangkat yang memakai Drive yang sama, akan menggeser semua salinan dari
/// sebelum data rusak atau terhapus.
List<DriveFile> expiredBackups(List<DriveFile> files) {
  final days = <String>{}, months = <String>{};
  final out = <DriveFile>[];
  for (final (i, f) in files.indexed) {
    final day = ymd(f.createdAt);
    final firstOfDay = days.length < driveKeepDays && days.add(day);
    final firstOfMonth =
        months.length < driveKeepMonths && months.add(day.substring(0, 7));
    if (i >= driveKeep && !firstOfDay && !firstOfMonth) out.add(f);
  }
  return out;
}

List<int> _gzip(List<int> b) => const GZipEncoder().encodeBytes(b);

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
  DriveClient(
    this.settings, {
    http.Client? client,
    this.waits = const [Duration(seconds: 1), Duration(seconds: 4)],
    this.timeout = const Duration(seconds: 45),
  }) : _http = client ?? http.Client();
  final Settings settings;
  final http.Client _http;

  /// Jeda sebelum mencoba lagi saat Google sibuk (429 atau 5xx).
  final List<Duration> waits;

  /// Batas menunggu jawaban. Mengunggah dan mengunduh berkas diberi waktu
  /// [_fileFactor] kali lipat.
  final Duration timeout;
  static const _fileFactor = 6;

  /// Mengirim [send] dengan token yang berlaku. Token yang ditolak diperbarui
  /// sekali, dan gangguan sesaat di Google dicoba lagi, supaya cadangan harian
  /// tidak gagal hanya karena satu jawaban.
  Future<http.Response> _call(
    Future<http.Response> Function(Map<String, String> auth) send, {
    bool file = false,
  }) async {
    final limit = file ? timeout * _fileFactor : timeout;
    var renewed = false;
    for (var tries = 0; ;) {
      final auth = {'Authorization': 'Bearer ${await _token()}'};
      final r = await send(auth).timeout(limit);
      if (r.statusCode == 401 && !renewed) {
        renewed = true;
        _access = null;
        continue;
      }
      final busy = r.statusCode == 429 || r.statusCode >= 500;
      if (!busy || tries >= waits.length) return r;
      await Future<void>.delayed(waits[tries++]);
    }
  }

  String? _access;
  final _folderOk = <String>{};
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
    final r = await _http
        .post(
          Uri.parse('$_oauth/device/code'),
          body: {
            'client_id': settings.driveClientId,
            'scope': '$driveScope email',
          },
        )
        .timeout(timeout);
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
      final r = await _http
          .post(
            Uri.parse('$_oauth/token'),
            body: {
              'client_id': settings.driveClientId,
              'client_secret': settings.driveClientSecret,
              'device_code': code.deviceCode,
              'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
            },
          )
          .timeout(timeout);
      final j = _json(r);
      if (r.statusCode == 200) {
        settings.extra['gd_refresh'] = j['refresh_token'];
        settings.extra.remove('gd_error');
        settings.extra.remove('gd_folder');
        settings.extra.remove('gd_photos');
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
    final r = await _http
        .post(
          Uri.parse('$_oauth/token'),
          body: {
            'client_id': settings.driveClientId,
            'client_secret': settings.driveClientSecret,
            'refresh_token': refresh,
            'grant_type': 'refresh_token',
          },
        )
        .timeout(timeout);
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
        await _http
            .post(Uri.parse('$_oauth/revoke'), body: {'token': refresh})
            .timeout(timeout);
      } catch (_) {
        // Tetap putuskan di perangkat walau server tidak terjangkau.
      }
    }
    for (final k in [
      'gd_refresh',
      'gd_email',
      'gd_folder',
      'gd_photos',
      'gd_error',
      // Akun berikutnya belum punya cadangan: jangan dianggap sudah hari ini.
      'gd_last',
    ]) {
      settings.extra.remove(k);
    }
    _access = null;
    _folderOk.clear();
  }

  // ------------------------------------------------------------ berkas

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

  Future<String> _folder() => _folderNamed(driveFolderName, 'gd_folder');
  Future<String> _photoFolder() =>
      _folderNamed(drivePhotoFolderName, 'gd_photos');

  Future<String> _folderNamed(String title, String key) async {
    final cached = settings.extra[key] as String?;
    if (cached != null && _folderOk.contains(key)) return cached;
    if (cached != null) {
      // Foldernya bisa sudah dihapus dari Drive. Mengunggah ke folder di tempat
      // sampah tetap "berhasil", padahal isinya ikut terhapus 30 hari lagi.
      final r = await _call(
        (auth) => _http.get(
          Uri.parse('$_api/files/$cached?fields=id,name,trashed'),
          headers: auth,
        ),
      );
      if (r.statusCode != 404) _check(r, 'Memeriksa folder');
      if (r.statusCode != 404 && _json(r)['trashed'] != true) {
        _folderOk.add(key);
        if (_json(r)['name'] == _oldFolderNames[title]) {
          await _renameFolder(cached, title);
        }
        return cached;
      }
      settings.extra.remove(key);
    }
    final q =
        "(name = '$title' or name = '${_oldFolderNames[title]}') and mimeType = 'application/vnd.google-apps.folder' and trashed = false";
    // Yang tertua lebih dulu: bila ada dua folder bernama sama, semua perangkat
    // memilih folder yang sama.
    final r = await _call(
      (auth) => _http.get(
        Uri.parse('$_api/files').replace(
          queryParameters: {
            'q': q,
            'orderBy': 'createdTime',
            'fields': 'files(id,name)',
          },
        ),
        headers: auth,
      ),
    );
    _check(r, 'Mencari folder');
    final files = ((_json(r)['files'] as List?) ?? []).cast<Map>();
    String id;
    if (files.isNotEmpty) {
      id = files.first['id'] as String;
      if (files.first['name'] == _oldFolderNames[title]) {
        await _renameFolder(id, title);
      }
    } else {
      final c = await _call(
        (auth) => _http.post(
          Uri.parse('$_api/files?fields=id'),
          headers: {...auth, 'Content-Type': 'application/json'},
          body: jsonEncode({
            'name': title,
            'mimeType': 'application/vnd.google-apps.folder',
          }),
        ),
      );
      _check(c, 'Membuat folder');
      id = _json(c)['id'] as String;
      // Dua perangkat bisa membuat folder di saat yang sama. Semua memakai
      // yang tertua, dan folder kosong yang baru dibuat ini dibuang.
      final all = await _folderIds(title);
      if (all.isNotEmpty && all.first != id) {
        await _trash(id);
        id = all.first;
      }
    }
    settings.extra[key] = id;
    _folderOk.add(key);
    return id;
  }

  /// Semua folder bernama [title] (atau nama lamanya), yang tertua dulu.
  Future<List<String>> _folderIds(String title) async {
    final r = await _call(
      (auth) => _http.get(
        Uri.parse('$_api/files').replace(
          queryParameters: {
            'q':
                "(name = '$title' or name = '${_oldFolderNames[title]}') and mimeType = 'application/vnd.google-apps.folder' and trashed = false",
            'orderBy': 'createdTime',
            'fields': 'files(id)',
          },
        ),
        headers: auth,
      ),
    );
    _check(r, 'Mencari folder');
    return [
      for (final f in (_json(r)['files'] as List? ?? []).cast<Map>())
        f['id'] as String,
    ];
  }

  Future<void> _trash(String id) async {
    try {
      final r = await _call(
        (auth) => _http.patch(
          Uri.parse('$_api/files/$id?fields=id'),
          headers: {...auth, 'Content-Type': 'application/json'},
          body: jsonEncode({'trashed': true}),
        ),
      );
      _check(r, 'Membuang folder kosong');
    } catch (e) {
      debugPrint('Folder kosong tidak terbuang: $e');
    }
  }

  /// Gagal pun tidak apa-apa: foldernya dikenali dari id, bukan namanya.
  Future<void> _renameFolder(String id, String title) async {
    try {
      final r = await _call(
        (auth) => _http.patch(
          Uri.parse('$_api/files/$id?fields=id'),
          headers: {...auth, 'Content-Type': 'application/json'},
          body: jsonEncode({'name': title}),
        ),
      );
      _check(r, 'Mengganti nama folder');
    } catch (e) {
      debugPrint('Nama folder Drive: $e');
    }
  }

  /// Cadangan di Drive. Tanpa [mine]: juga yang ada di folder cadangan lain
  /// bernama sama, yang dibuat perangkat lain sebelum v1.93, supaya semua
  /// perangkat melihat cadangan yang sama.
  Future<List<DriveFile>> list({bool mine = false}) async {
    final folder = await _folder();
    final folders = mine
        ? [folder]
        : {folder, ...await _folderIds(driveFolderName)}.take(10).toList();
    final parents = folders.map((f) => "'$f' in parents").join(' or ');
    final r = await _call(
      (auth) => _http.get(
        Uri.parse('$_api/files').replace(
          queryParameters: {
            'q': '($parents) and trashed = false',
            'orderBy': 'createdTime desc',
            'pageSize': '100',
            'fields': 'files(id,name,createdTime,size)',
          },
        ),
        headers: auth,
      ),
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
  Future<DriveFile> upload(String json, {DateTime? now}) =>
      uploadBytes(utf8.encode(json), now: now);

  Future<DriveFile> uploadBytes(List<int> json, {DateTime? now}) async {
    final folder = await _folder();
    final t = now ?? DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final name =
        'celengin-${t.year}${two(t.month)}${two(t.day)}-${two(t.hour)}${two(t.minute)}.json.gz';
    // Cadangan besar dikompres di isolate lain supaya layar tidak tersendat.
    final data = json.length > 1 << 20
        ? await compute(_gzip, json)
        : _gzip(json);
    final id = await _send(
      folder,
      name,
      'application/gzip',
      data,
      'Mengunggah cadangan',
    );
    try {
      await _prune();
    } catch (e) {
      // Cadangannya sudah tersimpan; yang lama dirapikan lain kali.
      debugPrint('Merapikan cadangan Drive gagal: $e');
    }
    return DriveFile(id, name, t, data.length);
  }

  /// Mengunggah satu berkas ke [folder] dan mengembalikan id-nya.
  Future<String> _send(
    String folder,
    String name,
    String mime,
    List<int> data,
    String what,
  ) async {
    const boundary = 'catatku-batas-unggah';
    final meta = jsonEncode({
      'name': name,
      'parents': [folder],
      'mimeType': mime,
    });
    final body = BytesBuilder(copy: false)
      ..add(
        utf8.encode(
          '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$meta\r\n'
          '--$boundary\r\nContent-Type: $mime\r\n\r\n',
        ),
      )
      ..add(data)
      ..add(utf8.encode('\r\n--$boundary--'));
    final bytes = body.takeBytes();
    final r = await _call(
      (auth) => _http.post(
        Uri.parse(
          '$_upload/files?uploadType=multipart&fields=id,name,createdTime,size',
        ),
        headers: {
          ...auth,
          'Content-Type': 'multipart/related; boundary=$boundary',
        },
        body: bytes,
      ),
      file: true,
    );
    _check(r, what);
    return _json(r)['id'] as String;
  }

  // ------------------------------------------------------------ foto struk

  /// Foto struk di Drive: nama berkas ke id.
  Future<Map<String, String>> photos() async {
    final folder = await _photoFolder();
    final out = <String, String>{};
    String? page;
    do {
      final r = await _call(
        (auth) => _http.get(
          Uri.parse('$_api/files').replace(
            queryParameters: {
              'q': "'$folder' in parents and trashed = false",
              'pageSize': '1000',
              'fields': 'nextPageToken,files(id,name)',
              'pageToken': ?page,
            },
          ),
          headers: auth,
        ),
      );
      _check(r, 'Membaca daftar foto');
      final j = _json(r);
      for (final f in (j['files'] as List? ?? []).cast<Map>()) {
        out[f['name'] as String] = f['id'] as String;
      }
      page = j['nextPageToken'] as String?;
    } while (page != null);
    return out;
  }

  Future<http.Response> _media(String id) => _call(
    (auth) => _http.get(Uri.parse('$_api/files/$id?alt=media'), headers: auth),
    file: true,
  );

  Future<void> uploadPhoto(String name, List<int> bytes) async {
    final mime = switch (name.split('.').last.toLowerCase()) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    await _send(await _photoFolder(), name, mime, bytes, 'Mengunggah foto');
  }

  Future<List<int>> downloadPhoto(String id) async {
    final r = await _media(id);
    _check(r, 'Mengunduh foto');
    return r.bodyBytes;
  }

  /// Menghapus semua foto struk dari Drive (permanen).
  Future<int> deletePhotos() async {
    final all = await photos();
    for (final id in all.values) {
      await delete(id);
    }
    return all.length;
  }

  Future<void> _prune() async {
    // Hanya folder sendiri: cadangan perangkat lain tidak ikut dirapikan.
    for (final f in expiredBackups(await list(mine: true))) {
      await delete(f.id);
    }
  }

  /// Menghapus satu cadangan dari Drive (permanen).
  Future<void> delete(String id) async {
    final r = await _call(
      (auth) => _http.delete(Uri.parse('$_api/files/$id'), headers: auth),
    );
    if (r.statusCode != 404) _check(r, 'Menghapus cadangan');
  }

  /// Mengunduh satu cadangan dan mengembalikan teks JSON-nya.
  Future<String> download(String id) async {
    final r = await _media(id);
    _check(r, 'Mengunduh cadangan');
    return decodeBackup(r.bodyBytes);
  }
}
