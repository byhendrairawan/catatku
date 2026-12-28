import '../domain/update.dart';
import 'update_install.dart';

UpdateInstaller createInstaller() => const _NoInstaller();

/// Web selalu memuat versi terbaru sendiri.
class _NoInstaller extends UpdateInstaller {
  const _NoInstaller();
  @override
  bool supports(InstallKind kind) => false;
}
