import '../domain/update.dart';

export 'update_install_web.dart'
    if (dart.library.io) 'update_install_io.dart'
    show createInstaller;

/// Alasan pembaruan tidak terpasang, dengan kalimat untuk pengguna.
class UpdateFailure implements Exception {
  const UpdateFailure(this.message, {this.cancelled = false});
  final String message;

  /// true bila pengguna sendiri yang membatalkan.
  final bool cancelled;

  @override
  String toString() => message;
}

/// Mengunduh dan memasang rilis Celengin di perangkat ini.
abstract class UpdateInstaller {
  const UpdateInstaller();

  /// true bila [kind] bisa diperbarui dari dalam aplikasi.
  bool supports(InstallKind kind);

  /// Mengunduh [asset] dan memeriksa sidiknya. Berkas yang sudah lengkap dari
  /// percobaan sebelumnya dipakai lagi. Mengembalikan letak berkasnya.
  Future<String> download(
    ReleaseAsset asset, {
    required void Function(double progress) onProgress,
    required bool Function() cancelled,
  }) => throw UnsupportedError('download');

  /// Android: izin "pasang aplikasi dari sumber ini". Perangkat lain: selalu.
  Future<bool> allowed() async => true;

  /// Membuka layar izin Android.
  Future<void> openAccess() async {}

  /// Memasang [path]. Di Android aplikasi ditutup sistem bila berhasil; bila
  /// tidak, [UpdateFailure] dilempar. Di komputer selesai setelah terpasang.
  Future<void> install(InstallKind kind, String path) =>
      throw UnsupportedError('install');

  /// Menutup Celengin lalu membukanya lagi (komputer).
  Future<void> restart(InstallKind kind) async {}

  /// Menghapus unduhan yang versinya sudah terpasang.
  Future<void> cleanUp(String installedVersion) async {}
}
