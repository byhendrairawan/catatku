// v1.77: pembaruan diunduh dan dipasang dari dalam aplikasi.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/core/version.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/update.dart';
import 'package:catatku/platform/update_check.dart';
import 'package:catatku/platform/update_install.dart';
import 'package:catatku/platform/update_install_io.dart';
import 'package:catatku/ui/sheets/update_sheet.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

const _base = '$releasesPage/download/v99.0.0';
final _body = List.generate(200000, (i) => i % 251);
final _sha = sha256.convert(_body).toString();

ReleaseAsset _asset({String name = 'celengin_99.0.0_amd64.deb', String? sha}) =>
    ReleaseAsset(name, '$_base/$name', _body.length, sha256: sha ?? _sha);

http.Client _api({String? digest, String host = _base}) => MockClient(
  (_) async => http.Response(
    jsonEncode({
      'tag_name': 'v99.0.0',
      'html_url': '$releasesPage/tag/v99.0.0',
      'body': 'Catatan rilis',
      'assets': [
        {
          'name': 'celengin_99.0.0_amd64.deb',
          'browser_download_url': '$host/catatku_99.0.0_amd64.deb',
          'size': 13 * 1048576,
          'digest': digest ?? 'sha256:$_sha',
        },
      ],
    }),
    200,
  ),
);

class FakeInstaller extends UpdateInstaller {
  final calls = <String>[];
  bool permitted = true;
  Completer<String>? pending;
  UpdateFailure? downloadError, installError;

  @override
  bool supports(InstallKind kind) => kind != InstallKind.other;

  @override
  Future<String> download(
    ReleaseAsset asset, {
    required void Function(double progress) onProgress,
    required bool Function() cancelled,
  }) async {
    calls.add('unduh');
    onProgress(.42);
    if (downloadError != null) throw downloadError!;
    return pending?.future ?? '/tmp/x.deb';
  }

  @override
  Future<bool> allowed() async => permitted;
  @override
  Future<void> openAccess() async => calls.add('izin');
  @override
  Future<void> install(InstallKind kind, String path) async {
    calls.add('pasang');
    if (installError != null) throw installError!;
  }

  @override
  Future<void> restart(InstallKind kind) async => calls.add('buka ulang');
  @override
  Future<void> cleanUp(String installedVersion) async => calls.add('bersih');
}

Future<Repository> _repo() async {
  final r = Repository(null);
  await r.upsertAll([Book(id: 'b', name: 'Pribadi')]);
  return r;
}

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('catatku-upd'));
  tearDown(() => tmp.deleteSync(recursive: true));

  IoUpdateInstaller io({
    http.Client? client,
    Future<ProcessResult> Function(String, List<String>)? run,
    String executable = '/opt/catatku/catatku',
  }) => IoUpdateInstaller(
    client: client ?? MockClient((_) async => http.Response.bytes(_body, 200)),
    cacheDir: () async => tmp,
    run: run ?? Process.run,
    executable: executable,
  );

  Future<String> get(IoUpdateInstaller i, ReleaseAsset a) =>
      i.download(a, onProgress: (_) {}, cancelled: () => false);

  Matcher fails(String text, {bool cancelled = false}) => throwsA(
    isA<UpdateFailure>()
        .having((e) => e.message, 'pesan', contains(text))
        .having((e) => e.cancelled, 'dibatalkan', cancelled),
  );

  List<String> left() => [
    for (final f in tmp.listSync(recursive: true))
      if (f is File) p.basename(f.path),
  ];

  group('mengunduh', () {
    test('disimpan utuh dan dipakai lagi tanpa mengunduh ulang', () async {
      var hits = 0;
      final i = io(
        client: MockClient((_) async {
          hits++;
          return http.Response.bytes(_body, 200);
        }),
      );
      final seen = <double>[];
      final path = await i.download(
        _asset(),
        onProgress: seen.add,
        cancelled: () => false,
      );
      expect(File(path).readAsBytesSync(), _body);
      expect(seen.last, 1);
      expect(await get(i, _asset()), path);
      expect(hits, 1);
      // Berkas tersimpan yang berubah tidak dipercaya.
      File(path).writeAsStringSync('rusak');
      await get(i, _asset());
      expect(hits, 2);
      expect(File(path).readAsBytesSync(), _body);
    });

    test('berkas rusak, putus, atau batal tidak meninggalkan sisa', () async {
      await expectLater(get(io(), _asset(sha: 'a' * 64)), fails('rusak'));
      expect(left(), isEmpty);
      await expectLater(
        get(
          io(client: MockClient((_) async => http.Response('x', 503))),
          _asset(),
        ),
        fails('terputus'),
      );
      expect(left(), isEmpty);
      await expectLater(
        io().download(_asset(), onProgress: (_) {}, cancelled: () => true),
        fails('dibatalkan', cancelled: true),
      );
      expect(left(), isEmpty);
    });

    test('nama mencurigakan atau tanpa sidik ditolak', () async {
      await expectLater(
        get(io(), _asset(name: '../jahat.deb')),
        fails('tidak bisa diperiksa'),
      );
      await expectLater(
        get(io(), _asset(sha: '')),
        fails('tidak bisa diperiksa'),
      );
    });

    test(
      'unduhan versi terpasang dibersihkan, yang lebih baru tidak',
      () async {
        final d = Directory(p.join(tmp.path, 'pembaruan'))..createSync();
        for (final n in [
          'Celengin-v1.0.0.apk',
          'Celengin-v$appVersion.apk',
          'Celengin-v99.0.0.apk',
          'Celengin-v99.0.0.apk.part',
        ]) {
          File(p.join(d.path, n)).writeAsStringSync('x');
        }
        await io().cleanUp(appVersion);
        expect(left(), ['Celengin-v99.0.0.apk']);
      },
    );
  });

  group('memasang di Linux', () {
    test('.deb lewat pkexec, dengan alasan bila gagal', () async {
      var code = 0;
      List<String>? args;
      final i = io(
        run: (exe, a) async {
          expect(exe, 'pkexec');
          args = a;
          return ProcessResult(1, code, '', '');
        },
      );
      await i.install(InstallKind.deb, '/tmp/x.deb');
      expect(args!.first, '/usr/bin/apt-get');
      expect(args!.last, '/tmp/x.deb');
      code = 126;
      await expectLater(
        i.install(InstallKind.deb, '/tmp/x.deb'),
        fails('dibatalkan', cancelled: true),
      );
      code = 100;
      await expectLater(
        i.install(InstallKind.deb, '/tmp/x.deb'),
        fails('gagal'),
      );
    });

    test(
      '.tar.gz mengganti berkas aplikasi tanpa menyentuh yang lain',
      () async {
        final home = Directory(p.join(tmp.path, 'app'))..createSync();
        final fresh = Directory(p.join(tmp.path, 'baru', 'catatku'))
          ..createSync(recursive: true);
        for (final (d, v) in [(home, 'lama'), (fresh, 'baru')]) {
          Directory(p.join(d.path, 'lib')).createSync();
          File(p.join(d.path, 'catatku')).writeAsStringSync(v);
          File(p.join(d.path, 'lib', 'libapp.so')).writeAsStringSync(v);
        }
        File(p.join(home.path, 'foto.jpg')).writeAsStringSync('milikku');
        final tar = p.join(tmp.path, 'x.tar.gz');
        Process.runSync('tar', [
          '-czf',
          tar,
          '-C',
          fresh.parent.path,
          'catatku',
        ]);
        final i = io(executable: p.join(home.path, 'catatku'));
        await i.install(InstallKind.tarball, tar);
        String read(String n) => File(p.join(home.path, n)).readAsStringSync();
        expect(read('catatku'), 'baru');
        expect(read('lib/libapp.so'), 'baru');
        expect(read('foto.jpg'), 'milikku');
        expect(home.listSync(), hasLength(3), reason: 'tidak ada sisa');

        // Bukan folder Catatku: jangan sentuh apa pun.
        await expectLater(
          io(executable: p.join(tmp.path, 'dart'))
              .install(InstallKind.tarball, tar),
          fails('tidak dikenali'),
        );
        File(tar).writeAsStringSync('bukan arsip');
        await expectLater(
          i.install(InstallKind.tarball, tar),
          fails('tidak bisa dibuka'),
        );
        expect(home.listSync(), hasLength(3));
      },
      testOn: 'linux',
    );

    test('dibuka lagi setelah aplikasi lama tertutup', () async {
      final old = await Process.start('sleep', ['0.6']);
      final mark = p.join(tmp.path, 'tanda');
      final app = File(p.join(tmp.path, 'app baru'))
        ..writeAsStringSync('#!/bin/sh\ntouch "$mark"\n');
      Process.runSync('chmod', ['+x', app.path]);
      final run = Process.run('/bin/sh', [
        '-c',
        IoUpdateInstaller.relaunchScript,
        'catatku',
        '${old.pid}',
        app.path,
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(File(mark).existsSync(), isFalse);
      await old.exitCode;
      await run;
      expect(File(mark).existsSync(), isTrue);
    }, testOn: 'linux');
  });

  group('alur', () {
    late FakeInstaller fake;
    late Repository r;
    late Updater u;
    Future<void> start({http.Client? client}) async {
      fake = FakeInstaller();
      r = await _repo();
      u = Updater(
        client: client ?? _api(),
        forcedKind: InstallKind.deb,
        installer: fake,
      );
      await u.check(r, force: true);
    }

    test('unduh, pasang, buka ulang, lalu dikabari', () async {
      await start();
      expect(u.inApp, isTrue);
      expect(await u.download(), isTrue);
      expect(u.phase, UpdatePhase.ready);
      await u.install(r);
      expect(fake.calls, ['unduh', 'pasang', 'buka ulang']);
      expect(r.settings.extra['upd_target'], '99.0.0');
      // Dibuka lagi tetapi versinya tidak berubah: tidak ada kabar palsu.
      expect(await Updater(installer: fake).justUpdated(r), isFalse);
      expect(r.settings.extra.containsKey('upd_target'), isFalse);
      r.settings.extra['upd_target'] = appVersion;
      final next = Updater(installer: fake);
      expect(await next.justUpdated(r), isTrue);
      expect(await next.justUpdated(r), isFalse);
    });

    test('gagal: bisa diulang, dan yang batal tidak dianggap galat', () async {
      await start();
      fake.downloadError = const UpdateFailure('putus');
      expect(await u.download(), isFalse);
      expect((u.phase, u.failure), (UpdatePhase.idle, 'putus'));
      fake.downloadError = const UpdateFailure('batal', cancelled: true);
      await u.download();
      expect(u.failure, isNull);
      fake.downloadError = null;
      await u.download();
      fake.installError = const UpdateFailure('ditolak');
      await u.install(r);
      expect((u.phase, u.failure), (UpdatePhase.ready, 'ditolak'));
      fake
        ..installError = null
        ..permitted = false;
      await u.install(r);
      expect(u.phase, UpdatePhase.permission);
      fake.permitted = true;
      await u.install(r);
      expect(fake.calls.last, 'buka ulang');
    });

    test('hanya berkas bersidik dari rilis Catatku yang dipasang', () async {
      await start(client: _api(digest: 'md5:123'));
      expect(u.available, isTrue);
      expect(u.inApp, isFalse);
      await start(client: _api(host: 'https://jahat.example'));
      expect(u.inApp, isFalse);
      expect(await u.download(), isFalse);
      expect(fake.calls, isEmpty);
    });
  });

  testWidgets('lembar pembaruan: satu ketukan sampai terpasang', (t) async {
    final fake = FakeInstaller()..pending = Completer();
    final r = await _repo();
    final u = Updater(
      client: _api(),
      forcedKind: InstallKind.deb,
      installer: fake,
    );
    await t.pumpWidget(
      AppScope(
        repo: r,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(body: UpdateSheet(updater: u)),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Perbarui sekarang (13 MB)'));
    await t.pump();
    expect(find.text('Mengunduh 42% (13 MB)'), findsOneWidget);
    expect(find.text('Batal'), findsOneWidget);
    fake.pending!.complete('/tmp/x.deb');
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Membuka ulang Celengin…'), findsOneWidget);
    expect(fake.calls, ['unduh', 'pasang', 'buka ulang']);
  });
}
