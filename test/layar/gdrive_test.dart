import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/platform/gdrive.dart';
import 'package:catatku/platform/services.dart';
import 'package:catatku/platform/backup.dart';
import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/ui/sheets/assistant_sheet.dart' show AiSettingsSheet;
import 'package:catatku/ui/sheets/drive_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Server Google palsu: OAuth + Drive v3 secukupnya.
class FakeGoogle {
  final files = <String, Map<String, Object>>{}; // id -> meta + data
  var pending = 2; // berapa kali polling dijawab authorization_pending
  var revoked = false;
  var seq = 0;
  String? folderId;
  var folderName = driveFolderName;
  var trashed = false; // foldernya dibuang pengguna dari Drive
  var pruneFails = false;
  final photos = <String, (String, List<int>)>{}; // id -> nama, isi
  var hasPhotoFolder = false, photoFails = false;

  http.Response _j(Object o, [int code = 200]) => http.Response(
    jsonEncode(o),
    code,
    headers: {'content-type': 'application/json'},
  );

  Future<http.Response> handle(http.Request q) async {
    final u = q.url;
    if (u.host == 'oauth2.googleapis.com') {
      final b = Uri.splitQueryString(q.body);
      if (u.path == '/device/code') {
        expect(b['scope'], contains('drive.file'));
        return _j({
          'device_code': 'dev',
          'user_code': 'ABCD-EFGH',
          'verification_url': 'https://www.google.com/device',
          'interval': 5,
          'expires_in': 1800,
        });
      }
      if (u.path == '/revoke') {
        revoked = true;
        return _j({});
      }
      if (b['grant_type'] == 'refresh_token') {
        if (revoked) return _j({'error': 'invalid_grant'}, 400);
        return _j({'access_token': 'akses2', 'expires_in': 3600});
      }
      if (pending-- > 0) return _j({'error': 'authorization_pending'}, 428);
      final payload = base64Url
          .encode(utf8.encode(jsonEncode({'email': 'saya@contoh.id'})))
          .replaceAll('=', '');
      return _j({
        'access_token': 'akses',
        'refresh_token': 'segar',
        'expires_in': 3600,
        'id_token': 'x.$payload.y',
      });
    }
    expect(q.headers['Authorization'], startsWith('Bearer '));
    if (q.method == 'GET' && u.path == '/drive/v3/files') {
      final qq = u.queryParameters['q']!;
      if (qq.contains(drivePhotoFolderName)) {
        return _j({
          'files': [
            if (hasPhotoFolder) {'id': 'foto'},
          ],
        });
      }
      if (qq.startsWith("'foto' in")) {
        // Dua per halaman, supaya halaman berikutnya ikut teruji.
        final at = int.parse(u.queryParameters['pageToken'] ?? '0');
        final all = photos.entries.toList();
        return _j({
          'files': [
            for (final e in all.skip(at).take(2))
              {'id': e.key, 'name': e.value.$1},
          ],
          if (at + 2 < all.length) 'nextPageToken': '${at + 2}',
        });
      }
      if (qq.contains('mimeType')) {
        return _j({
          'files': [
            if (folderId != null && !trashed)
              {'id': folderId, 'name': folderName},
          ],
        });
      }
      final list =
          files.entries
              .map(
                (e) => {
                  'id': e.key,
                  'name': e.value['name'],
                  'createdTime': e.value['createdTime'],
                  'size': '${(e.value['data'] as List).length}',
                },
              )
              .toList()
            ..sort(
              (a, b) => (b['createdTime'] as String).compareTo(
                a['createdTime'] as String,
              ),
            );
      return _j({'files': list});
    }
    if (q.method == 'GET' && u.queryParameters['fields'] == 'id,name,trashed') {
      final id = u.pathSegments.last;
      return id == folderId
          ? _j({'id': id, 'name': folderName, 'trashed': trashed})
          : _j({
              'error': {'message': 'File not found'},
            }, 404);
    }
    if (q.method == 'POST' && u.path == '/drive/v3/files') {
      if (q.body.contains(drivePhotoFolderName)) {
        hasPhotoFolder = true;
        return _j({'id': 'foto'});
      }
      folderId = trashed ? 'folder2' : 'folder1';
      trashed = false;
      return _j({'id': folderId});
    }
    if (q.method == 'POST' && u.path == '/upload/drive/v3/files') {
      final bytes = q.bodyBytes;
      final text = latin1.decode(bytes);
      final metaStart = text.indexOf('{');
      final meta = jsonDecode(
        text.substring(metaStart, text.indexOf('\r\n', metaStart)),
      );
      if ((meta['parents'] as List).single == 'foto') {
        if (photoFails) return _j({'error': 'sibuk'}, 503);
        const mark = 'Content-Type: image/jpeg\r\n\r\n';
        final id = 'p${seq++}';
        photos[id] = (
          meta['name'] as String,
          bytes.sublist(
            text.indexOf(mark) + mark.length,
            text.lastIndexOf('\r\n--'),
          ),
        );
        return _j({'id': id});
      }
      expect(meta['parents'], [folderId]);
      const marker = 'Content-Type: application/gzip\r\n\r\n';
      final start = text.indexOf(marker) + marker.length;
      final end = text.lastIndexOf('\r\n--');
      final id = 'f${seq++}';
      files[id] = {
        'name': meta['name'],
        'createdTime': DateTime.utc(
          2026,
          1,
          1,
        ).add(Duration(minutes: seq)).toIso8601String(),
        'data': bytes.sublist(start, end),
      };
      return _j({'id': id});
    }
    if (q.method == 'PATCH' && u.pathSegments.last == folderId) {
      folderName = (jsonDecode(q.body) as Map)['name'] as String;
      return _j({'id': folderId});
    }
    if (q.method == 'DELETE') {
      if (pruneFails) return _j({'error': 'sibuk'}, 503);
      if (photos.remove(u.pathSegments.last) != null) {
        return http.Response('', 204);
      }
      if (!files.containsKey(u.pathSegments.last)) {
        return _j({'error': 'tidak ada'}, 404);
      }
      files.remove(u.pathSegments.last);
      return http.Response('', 204);
    }
    if (q.method == 'GET' && u.queryParameters['alt'] == 'media') {
      final photo = photos[u.pathSegments.last];
      if (photo != null) return http.Response.bytes(photo.$2, 200);
      return http.Response.bytes(
        files[u.pathSegments.last]!['data'] as List<int>,
        200,
      );
    }
    return _j({'error': 'tidak dikenal ${q.method} $u'}, 500);
  }
}

void main() {
  test('masuk lewat kode perangkat, unggah, rapikan, unduh', () async {
    final g = FakeGoogle();
    final s = Settings()..extra['gd_client_id'] = 'klien';
    final c = DriveClient(s, client: MockClient(g.handle));

    final code = await c.startDeviceFlow();
    expect(code.userCode, 'ABCD-EFGH');
    expect(await c.waitForApproval(code, delay: (_) => Duration.zero), isTrue);
    expect(s.driveConnected, isTrue);
    expect(s.driveEmail, 'saya@contoh.id');

    for (var i = 0; i < driveKeep + 3; i++) {
      await c.upload('{"app":"catatku","n":$i}');
    }
    final list = await c.list();
    expect(list.length, driveKeep);
    // yang tersisa adalah yang terbaru
    final newest = jsonDecode(await c.download(list.first.id));
    expect(newest['n'], driveKeep + 2);
    // berkas di Drive memang gzip
    final raw = g.files[list.first.id]!['data'] as List<int>;
    expect(raw.take(2), [0x1f, 0x8b]);
    expect(
      utf8.decode(const GZipDecoder().decodeBytes(raw)),
      contains('catatku'),
    );

    await c.disconnect();
    expect(s.driveConnected, isFalse);
    expect(g.revoked, isTrue);
  });

  test('folder dari masa Catatku tetap dipakai dan diganti namanya', () async {
    // [cached]: perangkat lama yang ingat id foldernya, dan perangkat baru yang
    // mencarinya menurut nama.
    for (final cached in [true, false]) {
      final g = FakeGoogle()
        ..folderId = 'lama'
        ..folderName = 'Catatku Cadangan';
      final s = Settings()
        ..extra['gd_client_id'] = 'klien'
        ..extra['gd_refresh'] = 'segar';
      if (cached) s.extra['gd_folder'] = 'lama';
      final asked = <String>[];
      final c = DriveClient(
        s,
        client: MockClient((q) {
          asked.add(q.url.queryParameters['q'] ?? '');
          return g.handle(q);
        }),
      );
      await c.upload('{"n":1}');
      expect(s.extra['gd_folder'], 'lama');
      expect(g.folderName, 'Celengin Cadangan');
      expect(g.files, hasLength(1));
      if (!cached) {
        expect(asked.join(), contains("name = 'Catatku Cadangan'"));
      }
    }
  });

  test(
    'cadangan dari folder kembar terlihat, tetapi tidak dirapikan',
    () async {
      final g = FakeGoogle()..folderId = 'baru';
      final s = Settings()
        ..extra['gd_client_id'] = 'klien'
        ..extra['gd_refresh'] = 'segar'
        ..extra['gd_folder'] = 'baru';
      final asked = <String>[];
      final c = DriveClient(
        s,
        client: MockClient((q) async {
          final qq = q.url.queryParameters['q'] ?? '';
          asked.add(qq);
          // Perangkat lain lebih dulu membuat folder bernama sama.
          if (q.method == 'GET' && qq.contains('mimeType')) {
            return http.Response(
              jsonEncode({
                'files': [
                  {'id': 'lama'},
                  {'id': 'baru'},
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return g.handle(q);
        }),
      );
      await c.list();
      expect(asked.last, contains("'baru' in parents"));
      expect(asked.last, contains("'lama' in parents"));
      asked.clear();
      await c.list(mine: true);
      expect(asked.last, isNot(contains("'lama' in parents")));
    },
  );

  test('folder di tempat sampah tidak dipakai lagi', () async {
    final g = FakeGoogle()..pending = 0;
    final s = Settings()
      ..extra['gd_client_id'] = 'klien'
      ..extra['gd_refresh'] = 'segar';
    await DriveClient(s, client: MockClient(g.handle)).upload('{"n":1}');
    expect(s.extra['gd_folder'], 'folder1');

    g.trashed = true;
    await DriveClient(s, client: MockClient(g.handle)).upload('{"n":2}');
    expect(s.extra['gd_folder'], 'folder2');
  });

  test(
    'hapus satu cadangan, dan gagal merapikan bukan gagal cadangan',
    () async {
      final g = FakeGoogle();
      final s = Settings()
        ..extra['gd_client_id'] = 'klien'
        ..extra['gd_refresh'] = 'segar';
      final c = DriveClient(s, client: MockClient(g.handle));
      final f = await c.upload('{"n":0}');
      await c.delete(f.id);
      expect(g.files, isEmpty);
      await c.delete(f.id); // sudah dihapus dari HP lain: bukan galat

      g.pruneFails = true;
      for (var i = 0; i < driveKeep + 1; i++) {
        await c.upload('{"n":$i}');
      }
      expect(g.files.length, driveKeep + 1);
      await expectLater(c.delete('f1'), throwsA(isA<DriveException>()));
    },
  );

  test('izin dicabut: galat authLost', () async {
    final g = FakeGoogle()..revoked = true;
    final s = Settings()
      ..extra['gd_client_id'] = 'klien'
      ..extra['gd_refresh'] = 'lama';
    final c = DriveClient(s, client: MockClient(g.handle));
    await expectLater(
      c.list(),
      throwsA(
        isA<DriveException>().having((e) => e.authLost, 'authLost', true),
      ),
    );
  });

  test('cadangan harian ke Drive sekali sehari dan bisa dipulihkan', () async {
    final g = FakeGoogle();
    final r = Repository(null);
    r.settings.extra
      ..['gd_client_id'] = 'klien'
      ..['gd_refresh'] = 'segar';
    await r.upsert(Account(id: 'a1', name: 'Uang tunai'));
    final c = DriveClient(r.settings, client: MockClient(g.handle));

    // HP baru tanpa catatan (dompet bawaan saja): jangan menggeser cadangan
    // yang berisi.
    expect(await runDriveBackup(r, client: c), isNull);
    expect(g.files, isEmpty);

    await r.upsert(
      Txn(
        id: 't1',
        bookId: '',
        kind: TxKind.expense,
        amount: 5000,
        occurredAt: DateTime(2026, 12),
      ),
    );
    expect(await runDriveBackup(r, client: c), isNotNull);
    expect(r.settings.driveLast, isNotNull);
    expect(await runDriveBackup(r, client: c), isNull); // sudah hari ini
    expect(g.files.length, 1);

    final text = await c.download(g.files.keys.first);
    final restored = parseBackup(text);
    expect(
      restored.whereType<Account>().map((a) => a.name),
      contains('Uang tunai'),
    );
    // token tidak ikut cadangan
    expect(text, isNot(contains('segar')));

    r.settings.driveAuto = false;
    r.settings.extra.remove('gd_last');
    expect(await runDriveBackup(r, client: c), isNull);
    expect(await runDriveBackup(r, client: c, force: true), isNotNull);

    g.revoked = true;
    final c2 = DriveClient(r.settings, client: MockClient(g.handle));
    expect(await runDriveBackup(r, client: c2, force: true), isNull);
    expect(r.settings.driveError, contains('Hubungkan ulang'));
  });

  testWidgets('layar Drive terhubung dirender', (t) async {
    final r = Repository(null);
    r.settings.extra
      ..['gd_client_id'] = 'k'
      ..['gd_refresh'] = 'x'
      ..['gd_email'] = 'saya@contoh.id'
      ..['gd_last'] = '2026-12-08';
    await t.pumpWidget(
      AppScope(
        repo: r,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: const Scaffold(
            body: Column(children: [Expanded(child: DriveSheet())]),
          ),
        ),
      ),
    );
    // Jaringan diblokir di tes: daftar gagal dimuat dengan pesan, tanpa crash.
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await t.pump();
    expect(find.text('saya@contoh.id'), findsOneWidget);
    expect(find.text('Cadangkan sekarang'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final connected in [false, true]) {
    testWidgets('layar Drive dirender (terhubung: $connected)', (t) async {
      final r = Repository(null);
      if (connected) {
        r.settings.extra
          ..['gd_client_id'] = 'k'
          ..['gd_email'] = 'saya@contoh.id'
          ..['gd_last'] = '2026-12-08'
          ..['gd_error'] = 'contoh galat';
      }
      // Tanpa token: tidak ada panggilan jaringan saat dirender.
      await t.pumpWidget(
        AppScope(
          repo: r,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(
              body: Column(
                children: [
                  Expanded(
                    child: connected
                        ? const AiSettingsSheet()
                        : const DriveSheet(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await t.pump();
      expect(
        find.text(connected ? 'Asisten AI' : 'Hubungkan Google Drive'),
        findsOneWidget,
      );
      if (!connected) {
        await t.tap(find.text('Pengaturan lanjutan'));
        await t.pump();
        expect(find.byType(TextField), findsNWidgets(2));
      } else {
        await t.tap(find.text('Google Gemini'));
        await t.pump();
        expect(find.text('Kunci API'), findsOneWidget);
      }
      expect(t.takeException(), isNull);
    });
  }
}
