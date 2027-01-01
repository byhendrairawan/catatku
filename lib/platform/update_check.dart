import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/models.dart' show ymd;
import '../core/version.dart';
import '../data/repository.dart';
import '../domain/update.dart';
import 'backup.dart' show exportBytes;
import 'files.dart' show autoBackup;
import 'notify.dart';
import 'update_install.dart';
import 'install_kind_web.dart' if (dart.library.io) 'install_kind_io.dart';

/// Alamat rilis Celengin di GitHub (repo publik, tanpa token).
const releasesApi =
    'https://api.github.com/repos/byhendrairawan/catatku/releases/latest';
const releasesPage = 'https://github.com/byhendrairawan/catatku/releases';

/// Alamat unduhan yang boleh dibuka: hanya halaman rilis Celengin.
String safeDownloadUrl(String url) =>
    url == releasesPage || url.startsWith('$releasesPage/')
    ? url
    : releasesPage;

/// Tahap memperbarui dari dalam aplikasi.
enum UpdatePhase {
  idle,
  downloading,

  /// Sudah terunduh, menunggu dipasang.
  ready,

  /// Menunggu izin Android untuk memasang aplikasi.
  permission,
  installing,
  restarting,
}

/// Cek pembaruan dari GitHub Releases, paling sering sehari sekali bila
/// otomatis. Hanya mengambil data rilis; tidak mengirim data apa pun.
/// Mengunduh dan memasang baru dimulai setelah pengguna menekan "Perbarui".
class Updater extends ChangeNotifier {
  Updater({http.Client? client, this.forcedKind, UpdateInstaller? installer})
    : _http = client ?? http.Client(),
      installer = installer ?? createInstaller();
  final UpdateInstaller installer;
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
              'User-Agent': 'Celengin-app',
            },
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        throw Exception('GitHub menjawab ${res.statusCode}');
      }
      final before = latest?.version;
      latest = parseRelease(jsonDecode(res.body));
      // Unduhan yang menunggu dipasang milik versi sebelumnya.
      if (_file != null && !busy && latest?.version != before) {
        _file = null;
        phase = UpdatePhase.idle;
      }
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

  UpdatePhase phase = UpdatePhase.idle;

  /// Kemajuan unduhan, 0 sampai 1.
  double progress = 0;

  /// Kenapa percobaan terakhir memperbarui tidak berhasil.
  String? failure;
  String? _file;
  bool _stop = false;
  int _try = 0;

  bool get busy => switch (phase) {
    UpdatePhase.idle || UpdatePhase.ready || UpdatePhase.permission => false,
    _ => true,
  };

  /// true bila pembaruan ini bisa dipasang dari dalam aplikasi.
  bool get inApp {
    final l = latest;
    if (l == null || !installer.supports(kind)) return false;
    final a = assetFor(l, kind);
    return a != null &&
        a.sha256.isNotEmpty &&
        safeDownloadUrl(a.url) == a.url &&
        a.url != releasesPage;
  }

  void _go(UpdatePhase p, {String? failure}) {
    phase = p;
    this.failure = failure;
    notifyListeners();
  }

  /// Mengunduh pembaruan. true bila berkasnya siap dipasang.
  Future<bool> download() async {
    if (busy || !available || !inApp) return false;
    _stop = false;
    progress = 0;
    _go(UpdatePhase.downloading);
    try {
      _file = await installer.download(
        assetFor(latest!, kind)!,
        cancelled: () => _stop,
        onProgress: (v) {
          // Layar cukup digambar ulang setiap satu persen.
          if ((v * 100).floor() == (progress * 100).floor()) return;
          progress = v;
          notifyListeners();
        },
      );
      _go(UpdatePhase.ready);
      return true;
    } on UpdateFailure catch (e) {
      _go(UpdatePhase.idle, failure: e.cancelled ? null : e.message);
    } catch (e) {
      debugPrint('Unduh pembaruan: $e');
      _go(UpdatePhase.idle, failure: 'Unduhan gagal. Coba lagi.');
    }
    return false;
  }

  void cancelDownload() => _stop = true;

  /// Memasang berkas yang sudah diunduh lalu membuka ulang aplikasi. Di
  /// Android sistem yang menutup aplikasi begitu versi baru terpasang.
  Future<void> install(Repository r) async {
    final file = _file, version = latest?.version;
    if (busy || file == null || version == null) return;
    final mine = ++_try;
    _go(UpdatePhase.installing);
    try {
      if (!await installer.allowed()) {
        _go(UpdatePhase.permission);
        return;
      }
      if (defaultTargetPlatform == TargetPlatform.android && !kIsWeb) {
        // Dipakai untuk mengabari bahwa Celengin sudah selesai diperbarui.
        try {
          await Notifier.requestPermission();
        } catch (e) {
          debugPrint('Izin pemberitahuan: $e');
        }
      }
      // Cadangan dulu: bila pemasangan terhenti di tengah jalan, data tetap
      // bisa dipulihkan dari Pengaturan > Cadangan. Gagal mencadangkan tidak
      // menghalangi pembaruan.
      if (r.worthBackup) {
        try {
          await autoBackup(await exportBytes(r));
        } catch (e) {
          debugPrint('Cadangan sebelum pembaruan: $e');
        }
      }
      r.settings.extra['upd_target'] = version;
      await r.saveSettings();
      await installer.install(kind, file);
      if (mine != _try) return;
      _go(UpdatePhase.restarting);
      await installer.restart(kind);
    } on UpdateFailure catch (e) {
      if (mine != _try) return;
      _go(UpdatePhase.ready, failure: e.message);
    } catch (e) {
      debugPrint('Pasang pembaruan: $e');
      if (mine != _try) return;
      _go(UpdatePhase.ready, failure: 'Pembaruan gagal dipasang. Coba lagi.');
    }
  }

  /// Jendela pemasangan Android ditutup tanpa kabar: tombolnya kembali.
  void giveUpWaiting() {
    if (phase != UpdatePhase.installing) return;
    _try++;
    _go(UpdatePhase.ready);
  }

  /// Dipanggil saat aplikasi dibuka: true bila versi ini baru saja dipasang
  /// dari dalam aplikasi. Unduhan yang tidak dipakai lagi dihapus.
  Future<bool> justUpdated(Repository r) async {
    if (!supported) return false;
    if (!busy) await installer.cleanUp(appVersion);
    final target = r.settings.extra['upd_target'];
    if (target == null) return false;
    r.settings.extra.remove('upd_target');
    await r.saveSettings();
    return target == appVersion;
  }

  /// Versi yang tidak ingin diingatkan lagi.
  static bool skipped(Repository r, String version) =>
      r.settings.extra['upd_skip'] == version;

  static Future<void> skip(Repository r, String version) async {
    r.settings.extra['upd_skip'] = version;
    await r.saveSettings();
  }
}
