// v1.88: Catatku menjadi Celengin tanpa memutus data dan pembaruan lama.
import 'dart:io';

import 'package:catatku/platform/files_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('celengin'));
  tearDown(() => tmp.deleteSync(recursive: true));
  File put(String path, String body) => File('${tmp.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(body);

  test('folder cadangan lama pindah bersama isinya', () {
    put('Catatku/cadangan/catatku-20261229.json', 'otomatis');
    put('Catatku/cadangan/punyaku.json', 'manual');
    final old = Directory('${tmp.path}/Catatku/cadangan');
    final now = Directory('${tmp.path}/Celengin/cadangan');
    adoptOldFolder(old, now);
    adoptOldNames(now.path);
    expect(Directory('${tmp.path}/Catatku').existsSync(), isFalse);
    expect(autoBackupsIn(now.path).single.readAsStringSync(), 'otomatis');
    expect(File('${now.path}/punyaku.json').readAsStringSync(), 'manual');
  });

  test('berkas lain di folder Catatku tidak disentuh', () {
    put('Catatku/cadangan/catatku-20261229.json', 'x');
    put('Catatku/laporan.pdf', 'pdf');
    adoptOldFolder(
      Directory('${tmp.path}/Catatku/cadangan'),
      Directory('${tmp.path}/Celengin/cadangan'),
    );
    expect(File('${tmp.path}/Catatku/laporan.pdf').existsSync(), isTrue);
  });

  test('nama cadangan lama diganti, yang terbaru menang', () {
    put('catatku-20261228.json', 'lama');
    put('catatku-sebelum-pulihkan.json', 'undo');
    put(
      'catatku-20261229.json',
      'usang',
    ).setLastModifiedSync(DateTime(2026, 12, 29, 8));
    put(
      'celengin-20261229.json',
      'baru',
    ).setLastModifiedSync(DateTime(2026, 12, 29, 9));
    put('catatku-cadangan-20261229.json', 'manual');
    adoptOldNames(tmp.path);
    adoptOldNames(tmp.path);
    expect(
      [for (final f in localBackupsIn(tmp.path)) f.readAsStringSync()],
      ['baru', 'lama', 'undo'],
    );
    expect(
      File('${tmp.path}/catatku-cadangan-20261229.json').existsSync(),
      isTrue,
    );
  });

  // Mengubah salah satunya membuat data pengguna lama tidak ditemukan, atau
  // pembaruan dari versi lama gagal dipasang (lihat docs/rilis.md).
  test('nama teknis lama tetap', () {
    for (final (file, text) in [
      ('android/app/build.gradle.kts', 'applicationId = "id.catatku.catatku"'),
      ('linux/CMakeLists.txt', 'set(APPLICATION_ID "id.catatku.catatku")'),
      ('linux/CMakeLists.txt', 'set(BINARY_NAME "catatku")'),
      ('windows/CMakeLists.txt', 'set(BINARY_NAME "catatku")'),
      ('windows/runner/Runner.rc', '"CompanyName", "Catatku"'),
      ('windows/runner/Runner.rc', '"ProductName", "Catatku"'),
      ('tool/celengin.iss', '{{6F1C2B7E-4A0D-4C3B-9E57-CA7A7C0B1D21}'),
      ('tool/package_linux.sh', 'Package: catatku'),
      ('lib/main.dart', "openAppDatabase('catatku.db')"),
    ]) {
      expect(File(file).readAsStringSync(), contains(text), reason: file);
    }
  });
}
