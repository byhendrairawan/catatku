import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitType;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/update.dart';
import 'update_install.dart';

UpdateInstaller createInstaller() => IoUpdateInstaller();

class IoUpdateInstaller extends UpdateInstaller {
  IoUpdateInstaller({
    http.Client? client,
    Future<Directory> Function()? cacheDir,
    this.run = Process.run,
    String? executable,
  }) : _http = client ?? http.Client(),
       _cacheDir = cacheDir ?? getApplicationCacheDirectory,
       // Dicatat sekarang: setelah berkasnya diganti, Linux menyebut letaknya
       // dengan akhiran " (deleted)".
       _exe = executable ?? Platform.resolvedExecutable;

  final http.Client _http;
  final Future<Directory> Function() _cacheDir;
  final String _exe;

  /// Menjalankan perintah sistem (diganti di tes).
  final Future<ProcessResult> Function(String exe, List<String> args) run;

  static const _android = MethodChannel('catatku/update');

  static bool _isAndroid(InstallKind k) => switch (k) {
    InstallKind.androidArm64 ||
    InstallKind.androidArm ||
    InstallKind.androidX64 ||
    InstallKind.android => true,
    _ => false,
  };

  @override
  bool supports(InstallKind kind) => switch (kind) {
    InstallKind.windowsZip || InstallKind.other => false,
    _ => true,
  };

  Future<Directory> _dir() async =>
      Directory(p.join((await _cacheDir()).path, 'pembaruan'));

  @override
  Future<String> download(
    ReleaseAsset asset, {
    required void Function(double progress) onProgress,
    required bool Function() cancelled,
  }) async {
    // Nama dari internet tidak boleh menunjuk ke luar folder unduhan.
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$').hasMatch(asset.name) ||
        asset.sha256.isEmpty) {
      throw const UpdateFailure('Berkas pembaruan ini tidak bisa diperiksa.');
    }
    final dir = await _dir();
    final done = File(p.join(dir.path, asset.name));
    if (done.existsSync()) {
      if (await _sha256Of(done) == asset.sha256) return done.path;
    }
    // Hanya satu unduhan yang disimpan.
    if (dir.existsSync()) await dir.delete(recursive: true);
    await dir.create(recursive: true);

    final part = File('${done.path}.part');
    final out = part.openWrite();
    final digest = _DigestSink();
    final hash = sha256.startChunkedConversion(digest);
    var ok = false;
    try {
      final res = await _http
          .send(http.Request('GET', Uri.parse(asset.url)))
          .timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) {
        throw HttpException('GitHub menjawab ${res.statusCode}');
      }
      final total = asset.size > 0 ? asset.size : (res.contentLength ?? 0);
      var got = 0;
      // Berhenti bila sambungan diam terlalu lama.
      final stream = res.stream.timeout(const Duration(seconds: 45));
      await for (final chunk in stream) {
        if (cancelled()) {
          throw const UpdateFailure('Unduhan dibatalkan.', cancelled: true);
        }
        hash.add(chunk);
        out.add(chunk);
        got += chunk.length;
        if (total > 0) onProgress((got / total).clamp(0, 1).toDouble());
        // Memberi waktu ke penyimpanan yang lebih lambat dari internet.
        await out.flush();
      }
      hash.close();
      await out.close();
      if (digest.value.toString() != asset.sha256) {
        throw const UpdateFailure(
          'Berkas yang diunduh rusak. Coba unduh sekali lagi.',
        );
      }
      await part.rename(done.path);
      ok = true;
      return done.path;
    } on FileSystemException catch (e) {
      debugPrint('Simpan pembaruan: $e');
      throw const UpdateFailure(
        'Pembaruan tidak bisa disimpan. Periksa sisa ruang penyimpanan.',
      );
    } on UpdateFailure {
      rethrow;
    } catch (e) {
      debugPrint('Unduh pembaruan: $e');
      throw const UpdateFailure(
        'Unduhan terputus. Periksa koneksi internet lalu coba lagi.',
      );
    } finally {
      if (!ok) {
        try {
          await out.close();
        } catch (_) {}
        if (part.existsSync()) await part.delete();
      }
    }
  }

  static Future<String> _sha256Of(File f) async =>
      (await sha256.bind(f.openRead()).first).toString();

  @override
  Future<bool> allowed() async =>
      !Platform.isAndroid ||
      (await _android.invokeMethod<bool>('allowed') ?? false);

  @override
  Future<void> openAccess() async {
    if (Platform.isAndroid) await _android.invokeMethod<bool>('openAccess');
  }

  @override
  Future<void> install(InstallKind kind, String path) async {
    if (_isAndroid(kind)) return _installApk(path);
    switch (kind) {
      case InstallKind.deb:
        await _installDeb(path);
      case InstallKind.tarball:
        await _installTarball(path);
      case InstallKind.windows:
        // Pemasangnya baru bisa mengganti berkas setelah Celengin ditutup, jadi
        // dijalankan di [restart].
        _setup = path;
      default:
        throw const UpdateFailure('Perangkat ini belum didukung.');
    }
  }

  String? _setup;

  Future<void> _installApk(String path) async {
    final result = Completer<void>();
    _android.setMethodCallHandler((call) async {
      final a = call.arguments;
      if (call.method != 'status' || a is! Map || result.isCompleted) return;
      switch (a['status']) {
        case 'cancelled':
          result.completeError(
            const UpdateFailure('Pemasangan dibatalkan.', cancelled: true),
          );
        case 'failed':
          debugPrint('Pasang pembaruan: ${a['message']}');
          result.completeError(
            const UpdateFailure('Android menolak memasang pembaruan ini.'),
          );
      }
    });
    try {
      await _android.invokeMethod<void>('install', path);
    } on PlatformException catch (e) {
      debugPrint('Pasang pembaruan: $e');
      throw const UpdateFailure(
        'Pembaruan tidak bisa dipasang. Periksa sisa ruang penyimpanan.',
      );
    }
    await result.future;
  }

  Future<void> _installDeb(String path) async {
    final ProcessResult res;
    try {
      // pkexec menampilkan jendela kata sandi milik sistem; Celengin tidak
      // pernah melihat kata sandinya.
      res = await run('pkexec', [
        '/usr/bin/apt-get',
        'install',
        '-y',
        '-o',
        'DPkg::Lock::Timeout=60',
        path,
      ]);
    } on ProcessException catch (e) {
      debugPrint('Pasang pembaruan: $e');
      throw const UpdateFailure(
        'Komputer ini tidak punya pkexec untuk memasang pembaruan.',
      );
    }
    if (res.exitCode == 0) return;
    debugPrint('Pasang pembaruan (${res.exitCode}): ${res.stderr}');
    // 126: jendela kata sandi ditutup. 127: tidak diizinkan.
    throw res.exitCode == 126
        ? const UpdateFailure('Pemasangan dibatalkan.', cancelled: true)
        : UpdateFailure(
            res.exitCode == 127
                ? 'Sistem tidak mengizinkan pemasangan.'
                : 'Pemasangan gagal. Tutup pengelola pembaruan lain lalu '
                      'coba lagi.',
          );
  }

  Future<void> _installTarball(String path) async {
    final home = Directory(p.dirname(_exe));
    final looksRight =
        p.basename(_exe) == 'catatku' &&
        File(p.join(home.path, 'lib', 'libapp.so')).existsSync();
    if (!looksRight) {
      throw const UpdateFailure('Folder Celengin tidak dikenali.');
    }
    Directory? stage;
    try {
      // Di dalam folder yang sama supaya penggantian berkas cukup rename.
      stage = await home.createTemp('.pembaruan-');
      final res = await run('tar', ['-xzf', path, '-C', stage.path]);
      final fresh = Directory(p.join(stage.path, 'catatku'));
      if (res.exitCode != 0 ||
          !File(p.join(fresh.path, 'catatku')).existsSync()) {
        debugPrint('Ekstrak pembaruan (${res.exitCode}): ${res.stderr}');
        throw const UpdateFailure('Berkas pembaruan tidak bisa dibuka.');
      }
      // Satu per satu, supaya berkas lain milik pengguna di folder itu utuh.
      final files = fresh.listSync(recursive: true, followLinks: false);
      for (final f in files) {
        if (f is Directory) continue;
        final to = p.join(home.path, p.relative(f.path, from: fresh.path));
        Directory(p.dirname(to)).createSync(recursive: true);
        f.renameSync(to);
      }
    } on FileSystemException catch (e) {
      debugPrint('Pasang pembaruan: $e');
      throw const UpdateFailure(
        'Folder Celengin tidak bisa ditulis. Pindahkan ke folder milik Anda '
        'atau pasang lewat berkas .deb.',
      );
    } finally {
      if (stage != null && stage.existsSync()) {
        await stage.delete(recursive: true);
      }
    }
  }

  @override
  Future<void> restart(InstallKind kind) async {
    if (_isAndroid(kind)) return;
    final setup = _setup;
    try {
      if (kind == InstallKind.windows && setup != null) {
        await Process.start(setup, const [
          '/SP-',
          '/SILENT',
          '/SUPPRESSMSGBOXES',
          '/NORESTART',
          '/CLOSEAPPLICATIONS',
          '/BUKALAGI=1',
        ], mode: ProcessStartMode.detached);
      } else {
        // Versi baru dibuka setelah yang lama tertutup, karena datanya hanya
        // boleh dipegang satu aplikasi.
        await Process.start('/bin/sh', [
          '-c',
          relaunchScript,
          'catatku',
          '$pid',
          _exe,
        ], mode: ProcessStartMode.detached);
      }
    } on ProcessException catch (e) {
      debugPrint('Buka ulang: $e');
      throw const UpdateFailure(
        'Celengin tidak bisa dibuka ulang sendiri. Tutup lalu buka lagi.',
      );
    }
    // Tutup baik-baik, dan paksa bila ada yang menahan.
    unawaited(
      WidgetsBinding.instance
          .exitApplication(AppExitType.required)
          .then((_) {}),
    );
    await Future<void>.delayed(const Duration(seconds: 3));
    exit(0);
  }

  /// Menunggu proses $1 selesai (paling lama 15 detik), lalu membuka $2.
  @visibleForTesting
  static const relaunchScript =
      r'n=0; while kill -0 "$1" 2>/dev/null && [ $n -lt 150 ]; do '
      r'n=$((n+1)); sleep 0.1; done; cd / && exec "$2"';

  @override
  Future<void> cleanUp(String installedVersion) async {
    try {
      final dir = await _dir();
      if (!dir.existsSync()) return;
      for (final f in dir.listSync()) {
        final v = versionInName(p.basename(f.path));
        if (f.path.endsWith('.part') ||
            v == null ||
            compareVersions(v, installedVersion) <= 0) {
          await f.delete(recursive: true);
        }
      }
    } catch (e) {
      debugPrint('Bersihkan unduhan pembaruan: $e');
    }
  }
}

class _DigestSink implements Sink<Digest> {
  late Digest value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}
