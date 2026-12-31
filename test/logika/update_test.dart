import 'dart:convert';

import 'package:catatku/core/version.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/update.dart';
import 'package:catatku/platform/update_check.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, Object> rel(String tag, {bool pre = false}) => {
  'tag_name': tag,
  'html_url': 'https://github.com/x/releases/tag/$tag',
  'body': 'Catatan rilis',
  'prerelease': pre,
  'assets': [
    for (final n in [
      'Celengin-$tag.apk',
      'Celengin-$tag-arm64-v8a.apk',
      'Celengin-$tag-armeabi-v7a.apk',
      'Celengin-$tag-x86_64.apk',
      'celengin_1.99.0_amd64.deb',
      'Celengin-$tag-linux-x64.tar.gz',
      'Celengin-$tag-windows-setup.exe',
      'Celengin-$tag-windows-x64.zip',
    ])
      {
        'name': n,
        'browser_download_url': 'https://dl/$n',
        'size': 1048576 * 30,
      },
  ],
};

void main() {
  test('membandingkan versi', () {
    expect(compareVersions('1.20.0', '1.19.0'), greaterThan(0));
    expect(compareVersions('v1.19.0', '1.19.0'), 0);
    expect(compareVersions('1.9.0', '1.19.0'), lessThan(0));
    expect(compareVersions('2.0', '1.99.9'), greaterThan(0));
    expect(compareVersions('1.20.0+22', '1.20.0'), 0);
  });

  test('memilih unduhan sesuai perangkat', () {
    final r = parseRelease(rel('v1.99.0'))!;
    expect(r.version, '1.99.0');
    String? n(InstallKind k) => assetFor(r, k)?.name;
    expect(n(InstallKind.androidArm64), 'Celengin-v1.99.0-arm64-v8a.apk');
    expect(n(InstallKind.androidArm), 'Celengin-v1.99.0-armeabi-v7a.apk');
    expect(n(InstallKind.androidX64), 'Celengin-v1.99.0-x86_64.apk');
    expect(n(InstallKind.android), 'Celengin-v1.99.0.apk');
    expect(n(InstallKind.deb), 'celengin_1.99.0_amd64.deb');
    expect(n(InstallKind.tarball), 'Celengin-v1.99.0-linux-x64.tar.gz');
    expect(n(InstallKind.windows), 'Celengin-v1.99.0-windows-setup.exe');
    expect(n(InstallKind.other), isNull);
    // Rilis lama tanpa APK per arsitektur: jatuh ke APK universal.
    const old = ReleaseInfo(
      version: '1.19.0',
      pageUrl: 'p',
      assets: [ReleaseAsset('Catatku-v1.19.0.apk', 'u', 0)],
    );
    expect(
      assetFor(old, InstallKind.androidArm64)!.name,
      'Catatku-v1.19.0.apk',
    );
    expect(parseRelease(rel('v2.0.0', pre: true)), isNull);
  });

  test('cek otomatis sehari sekali, bisa dimatikan', () async {
    var calls = 0;
    final client = MockClient((req) async {
      calls++;
      expect(req.url.toString(), releasesApi);
      return http.Response(jsonEncode(rel('v99.0.0')), 200);
    });
    final r = Repository(null);
    await r.upsertAll([Book(id: 'b', name: 'Pribadi')]);
    final u = Updater(client: client, forcedKind: InstallKind.androidArm64);
    final found = await u.check(r);
    expect(found?.version, '99.0.0');
    expect(u.available, isTrue);
    expect(u.downloadUrl, 'https://dl/Celengin-v99.0.0-arm64-v8a.apk');
    // Hari yang sama: tidak memanggil lagi kecuali dipaksa.
    await u.check(r);
    expect(calls, 1);
    await u.check(r, force: true);
    expect(calls, 2);
    // Dimatikan.
    r.settings.extra
      ..remove('upd_checked')
      ..['upd_auto'] = false;
    await u.check(r);
    expect(calls, 2);
    // Versi yang sama dengan terpasang: tidak ada pembaruan.
    final same = Updater(
      client: MockClient(
        (_) async => http.Response(jsonEncode(rel('v$appVersion')), 200),
      ),
    );
    expect(await same.check(r, force: true), isNull);
    expect(same.available, isFalse);
    // Gagal jaringan: pesan ramah, tanpa melempar.
    final down = Updater(
      client: MockClient((_) async => http.Response('x', 503)),
    );
    expect(await down.check(r, force: true), isNull);
    expect(down.error, isNotNull);
  });

  test('yang baru dari keterangan rilis, tanpa cara memasang', () {
    const notes =
        '**Yang baru**\n\n- **Bot Telegram**: lebih cepat.\n- Struk lebih tepat.'
        '\n\n**Android:** unduh `Celengin.apk`.';
    expect(
      whatsNew(notes),
      '• Bot Telegram: lebih cepat.\n• Struk lebih tepat.',
    );
    expect(whatsNew('**Android:** unduh saja.'), '');
  });
}
