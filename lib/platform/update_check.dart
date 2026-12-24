import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/models.dart' show ymd;
import '../core/version.dart';
import '../data/repository.dart';
import '../domain/update.dart';
import 'install_kind_web.dart' if (dart.library.io) 'install_kind_io.dart';

/// Alamat rilis Catatku di GitHub (repo publik, tanpa token).
const releasesApi =
    'https://api.github.com/repos/byhendrairawan/catatku/releases/latest';
const releasesPage = 'https://github.com/byhendrairawan/catatku/releases';

/// Alamat unduhan yang boleh dibuka: hanya halaman rilis Catatku.
String safeDownloadUrl(String url) =>
    url == releasesPage || url.startsWith('$releasesPage/')
    ? url
    : releasesPage;

/// Cek pembaruan dari GitHub Releases, paling sering sehari sekali bila
/// otomatis. Hanya mengambil data rilis; tidak mengirim data apa pun dan
/// tidak memasang sendiri (pengguna yang mengunduh dan memasang).
class Updater extends ChangeNotifier {
  Updater({http.Client? client, this.forcedKind})
    : _http = client ?? http.Client();
  final http.Client _http;

  /// Untuk tes: jenis pemasangan tetap.
  final InstallKind? forcedKind;

  static final instance = Updater();

  ReleaseInfo? latest;
  bool checking = false;
  String? error;

  /// Web selalu versi terbaru, jadi tidak perlu dicek.
  static bool get supported => !kIsWeb;

  static bool autoOn(Repository r) => r.settings.extra['upd_auto'] != false;

  bool get available =>
      latest != null && compareVersions(latest!.version, appVersion) > 0;

  InstallKind get kind => forcedKind ?? _detect();

  static InstallKind _detect() => detectInstallKind();

  /// Berkas unduhan untuk perangkat ini, atau halaman rilis.
  String get downloadUrl {
    final l = latest;
    if (l == null) return releasesPage;
    return assetFor(l, kind)?.url ?? l.pageUrl;
  }

  /// Memeriksa rilis terbaru. Tanpa [force]: hanya bila otomatis aktif dan
  /// belum dicek hari ini. Mengembalikan rilis yang lebih baru, bila ada.
  Future<ReleaseInfo?> check(Repository r, {bool force = false}) async {
    if (!supported || checking) return null;
    final today = ymd(DateTime.now());
    if (!force) {
      if (!autoOn(r) || r.settings.extra['upd_checked'] == today) {
        return null;
      }
    }
    checking = true;
    error = null;
    notifyListeners();
    try {
      final res = await _http
          .get(
            Uri.parse(releasesApi),
            headers: {
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'Catatku-app',
            },
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        throw Exception('GitHub menjawab ${res.statusCode}');
      }
      latest = parseRelease(jsonDecode(res.body));
      r.settings.extra['upd_checked'] = today;
      await r.saveSettings();
    } catch (e) {
      error = 'Gagal memeriksa pembaruan. Periksa koneksi internet.';
      debugPrint('Cek pembaruan: $e');
    } finally {
      checking = false;
      notifyListeners();
    }
    return available ? latest : null;
  }

  /// Versi yang tidak ingin diingatkan lagi.
  static bool skipped(Repository r, String version) =>
      r.settings.extra['upd_skip'] == version;

  static Future<void> skip(Repository r, String version) async {
    r.settings.extra['upd_skip'] = version;
    await r.saveSettings();
  }
}
