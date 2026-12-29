// v1.41: sinkron hemat data, cadangan yang bisa dipulihkan dari aplikasi, dan
// pemulihan yang bisa dibatalkan. Sisi servernya di test/integration.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/vault.dart';
import 'package:catatku/domain/errors.dart';
import 'package:catatku/platform/backup.dart';
import 'package:catatku/platform/files_io.dart';
import 'package:catatku/platform/gdrive.dart';
import 'package:catatku/platform/services.dart';
import 'package:catatku/ui/sheets/restore_sheet.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' hide Finder;

import '../fixtures/surfaces.dart';
import '../layar/gdrive_test.dart' show FakeGoogle;

Txn _txn(Repository r, String id, {int amount = 5000}) => Txn(
  id: id,
  bookId: r.books.first.id,
  kind: TxKind.expense,
  amount: amount,
  occurredAt: DateTime(2026, 12, 1),
);

Future<Repository> _repo() =>
    Repository.open(() => newDatabaseFactoryMemory().openDatabase('d'));

final _shot = GlobalKey();

Widget _app(Repository r, Widget body, [Brightness b = Brightness.light]) =>
    RepaintBoundary(
      key: _shot,
      child: AppScope(
        repo: r,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(b),
          home: Scaffold(body: body),
        ),
      ),
    );

/// Gambar layar untuk diperiksa mata, hanya bila SHOT_DIR diisi.
Future<void> _save(WidgetTester t, String name) async {
  final dir = Platform.environment['SHOT_DIR'];
  if (dir == null) return;
  await t.runAsync(() async {
    final box =
        _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final png = await (await box.toImage(pixelRatio: 2))
        .toByteData(format: ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final base = Directory.systemTemp.createTempSync('catatku');
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => base.path,
    );
  });
  setUp(() {
    for (final f in base.listSync()) {
      f.deleteSync(recursive: true);
    }
  });
  tearDownAll(() => base.deleteSync(recursive: true));

  group('brankas', () {
    test('enkripsi cepat tetap terbaca versi lama, dan sebaliknya', () async {
      final key = List.generate(32, (i) => i * 7 % 256);
      final v = Vault.fromKey(base64Encode(key));
      final old = AesGcm.with256bits();
      const plain = '{"memo":"kopi susu ☕ gula aren"}';

      final box = SecretBox.fromConcatenation(
        base64Decode(await v.encrypt(plain)),
        nonceLength: 12,
        macLength: 16,
      );
      final clear = await old.decrypt(box, secretKey: SecretKey(key));
      expect(utf8.decode(clear), plain);

      final from = await old.encrypt(
        utf8.encode(plain),
        secretKey: SecretKey(key),
      );
      expect(await v.decrypt(base64Encode(from.concatenation())), plain);
      final broken = from.concatenation()..[15] ^= 1;
      await expectLater(v.decrypt(base64Encode(broken)), throwsA(anything));
    });

    test('kuota server penuh dijelaskan', () {
      expect(
        friendlyError(
          Exception('Kuota sinkron penuh (maks. 200.000 data per akun)'),
        ),
        contains('sudah penuh'),
      );
    });
  });

  group('isi cadangan', () {
    test('ditulis bertahap, isinya sama', () async {
      final r = await _repo();
      await r.upsertAll([for (var i = 0; i < 1100; i++) _txn(r, 't$i')]);
      Object? strip(String s) => (jsonDecode(s) as Map)..remove('made_at');
      expect(strip(utf8.decode(await exportBytes(r))), strip(exportJson(r)));
    });

    test('pengaturan ikut pindah ke HP baru, rahasia tidak', () async {
      final src = await _repo();
      await src.upsert(_txn(src, 'x'));
      src.settings
        ..monthStart = 25
        ..palette = 'jepang'
        ..pin = '1234'
        ..extra['ai_key'] = 'sangat-rahasia'
        ..extra['vault_key'] = 'kunci-brankas';
      final text = exportJson(src);
      // Tanda kutip di kedua sisi: id acak bisa saja berakhiran 1234.
      for (final s in ['sangat-rahasia', 'kunci-brankas', '"1234"']) {
        expect(text, isNot(contains(s)));
      }

      final baru = await _repo();
      await restoreData(baru, BackupData(text));
      expect(baru.settings.monthStart, 25);
      expect(baru.settings.palette, 'jepang');
      expect(baru.settings.pin, '');

      // Perangkat yang sudah dipakai: pengaturannya sendiri dipertahankan.
      final lama = await _repo();
      await lama.upsert(_txn(lama, 'y'));
      lama.settings.monthStart = 10;
      await restoreData(lama, BackupData(text));
      expect(lama.settings.monthStart, 10);
    });

    test('pengaturan yang isinya ngawur dilewati', () {
      final s = Settings()..extra['ai_key'] = 'punyaku';
      applyPortableSettings(s, {
        'monthStart': 99,
        'theme': 5,
        'home_order': [1, 2],
        'ai_key': 'diganti',
        'pin': '0000',
        'weekStart': 7,
      });
      expect(s.monthStart, 1);
      expect(s.theme, 'system');
      expect(s.pin, '');
      expect(s.extra['ai_key'], 'punyaku');
      expect(s.weekStart, 7);
    });
  });

  group('pemulihan', () {
    test(
      'bisa dibatalkan persis, tanpa menghapus catatan sesudahnya',
      () async {
        final src = await _repo();
        await src.upsertAll([_txn(src, 'x', amount: 1), _txn(src, 'baru')]);
        final text = exportJson(src);

        final r = await _repo();
        await r.upsert(_txn(r, 'x', amount: 999));
        await r.upsert(_txn(r, 'hapus'));
        await r.remove(r.txn('hapus')!);
        final books = r.books.map((b) => b.id).toSet();
        final done = await restoreData(r, BackupData(text));
        expect(done.canUndo, isTrue);
        expect(r.txn('x')!.amount, 1);
        expect(r.txn('baru')!.deleted, isFalse);
        await r.upsert(_txn(r, 'sesudah'));

        expect(await undoRestore(r), isTrue);
        expect(r.txn('x')!.amount, 999);
        expect(r.txn('baru')!.deleted, isTrue);
        expect(r.txn('hapus')!.deleted, isTrue);
        expect(r.txn('sesudah')!.deleted, isFalse);
        expect(r.books.map((b) => b.id).toSet(), books);
      },
    );

    test('HP kosong tidak menyimpan salinan pembatalan', () async {
      final src = await _repo();
      await src.upsert(_txn(src, 'x'));
      final r = await _repo();
      final done = await restoreData(r, BackupData(exportJson(src)));
      expect(done.canUndo, isFalse);
      expect(await listLocalBackups(), isEmpty);
    });

    test('cadangan harian tampil di daftar dan bisa dipulihkan', () async {
      final r = await _repo();
      await r.upsert(_txn(r, 'x', amount: 7000));
      await runAutoBackup(r);
      expect(r.settings.lastBackup, isNotNull);
      final list = await listLocalBackups();
      expect(list, hasLength(1));
      final data = readBackup(await readLocalBackup(list.first));
      final info = inspectBackup(data);
      expect(info.txns, greaterThan(0));
      expect(info.undo, isFalse);

      final baru = await _repo();
      await restoreData(baru, data);
      expect(baru.txn('x')!.amount, 7000);
    });

    test('hapus cadangan juga menghapus salinan pembatalan', () async {
      await saveUndoBackup(Uint8List.fromList([1]));
      expect(await countAutoBackups(), 1);
      await deleteAutoBackups();
      expect(await countAutoBackups(), 0);
    });

    test('foto: jaringan putus tidak ditunggu satu per satu', () async {
      final src = await _repo();
      await src.upsertAll([
        for (var i = 0; i < 40; i++) _txn(src, 't$i')..attachment = 'f$i.jpg',
      ]);
      final r = await _repo();
      var calls = 0;
      final done = await restoreData(
        r,
        BackupData(exportJson(src)),
        fetch: (_) async {
          calls++;
          throw const SocketException('putus');
        },
      );
      expect(done.lostPhotos, 40);
      expect(calls, lessThan(10));
    });

    testWidgets('lembar pulihkan: daftar, pratinjau, pulihkan', (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = (await t.runAsync(_repo))!;
      await t.runAsync(() async {
        await r.upsert(_txn(r, 'x', amount: 7000));
        await runAutoBackup(r);
        await r.upsert(_txn(r, 'x', amount: 1));
        await saveUndoBackup(await exportBytes(r, added: const []));
      });
      await t.pumpWidget(
        _app(
          r,
          Builder(
            builder: (c) => Center(
              child: TextButton(
                onPressed: () => openRestore(c),
                child: const Text('buka'),
              ),
            ),
          ),
        ),
      );
      Future<void> settle([Finder? tap]) async {
        await t.runAsync(() async {
          if (tap != null) await t.tap(tap);
          await Future<void>.delayed(const Duration(milliseconds: 200));
        });
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
      }

      // Berkas dibaca di waktu nyata, dan mesin CI bisa lambat: tunggu
      // hasilnya (paling lama 10 detik), bukan sejumlah milidetik tetap.
      Future<void> until(bool Function() done) async {
        for (var i = 0; i < 50 && !done(); i++) {
          await settle();
        }
      }

      bool shown(Finder f) => f.evaluate().isNotEmpty;

      await t.tap(find.text('buka'));
      await t.pumpAndSettle();
      await until(() => shown(find.text('Sebelum pemulihan terakhir')));
      expect(find.text('Tersimpan di perangkat ini'), findsOneWidget);
      expect(find.text('Sebelum pemulihan terakhir'), findsOneWidget);
      await _save(t, 'pulihkan-daftar');
      await settle(find.textContaining('Hari ini'));
      await until(() => shown(find.textContaining('transaksi dan')));
      expect(find.textContaining('transaksi dan'), findsOneWidget);
      await _save(t, 'pulihkan-pratinjau');
      await settle(find.text('Pulihkan'));
      await until(
        () => !shown(find.byType(RestoreSheet)) && shown(find.text('Batalkan')),
      );
      expect(r.txn('x')!.amount, 7000);
      expect(find.byType(RestoreSheet), findsNothing);
      await _save(t, 'pulihkan-selesai');
      // Bilahnya beranimasi di waktu semu, jadi ketukannya juga di sana.
      await t.tap(find.text('Batalkan'));
      await until(() => r.txn('x')!.amount == 1);
      await settle();
      expect(r.txn('x')!.amount, 1);
      expect(t.takeException(), isNull);
      await t.pumpAndSettle(const Duration(seconds: 5));
    });
  });

  group('Google Drive', () {
    DriveClient client(FakeGoogle g, http.Client c) => DriveClient(
      Settings()
        ..extra['gd_client_id'] = 'klien'
        ..extra['gd_refresh'] = 'segar',
      client: c,
      waits: const [Duration.zero, Duration.zero],
    );

    test('gangguan sesaat dan token ditolak dicoba lagi sendiri', () async {
      final g = FakeGoogle();
      var n = 0;
      final c = client(
        g,
        MockClient((q) async {
          if (q.url.host == 'oauth2.googleapis.com') return g.handle(q);
          n++;
          if (n == 1) return http.Response('{}', 401);
          if (n == 2 || n == 4) return http.Response('{}', 503);
          return g.handle(q);
        }),
      );
      await c.upload('{"n":1}');
      expect(g.files, hasLength(1));
    });

    test('Google yang tidak menjawab tidak membuat cadangan macet', () async {
      final r = await _repo();
      await r.upsert(_txn(r, 'x'));
      r.settings.extra
        ..['gd_client_id'] = 'klien'
        ..['gd_refresh'] = 'segar';
      final hang = DriveClient(
        r.settings,
        client: MockClient(
          (_) => Future.delayed(
            const Duration(seconds: 2),
            () => http.Response('{}', 200),
          ),
        ),
        timeout: const Duration(milliseconds: 50),
      );
      expect(await runDriveBackup(r, client: hang), isNull);
      expect(r.settings.driveError, contains('terlalu lama'));
      final g = FakeGoogle();
      final ok = DriveClient(r.settings, client: MockClient(g.handle));
      expect(await runDriveBackup(r, client: ok), isNotNull);
      expect(r.settings.driveError, isNull);
    });

    test('dua permintaan bersamaan tidak bertabrakan', () async {
      final r = await _repo();
      await r.upsert(_txn(r, 'x'));
      r.settings.extra
        ..['gd_client_id'] = 'klien'
        ..['gd_refresh'] = 'segar';
      final g = FakeGoogle();
      var folders = 0;
      final c = MockClient((q) async {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        if (q.method == 'POST' && q.url.path == '/drive/v3/files') folders++;
        return g.handle(q);
      });
      final all = await Future.wait([
        runDriveBackup(r, client: DriveClient(r.settings, client: c)),
        runDriveBackup(
          r,
          force: true,
          client: DriveClient(r.settings, client: c),
        ),
      ]);
      expect(all.last, isNotNull);
      expect(folders, 1);
    });

    test('merapikan menyisakan salinan harian dan bulanan', () {
      DriveFile f(String id, DateTime at) => DriveFile(id, id, at, 1);
      final now = DateTime(2026, 12, 25, 20);
      final files = [
        // 20 kali "Cadangkan sekarang" hari ini.
        for (var i = 0; i < 20; i++)
          f('hari-ini-$i', now.subtract(Duration(minutes: i))),
        for (var d = 1; d < 40; d++) f('h$d', DateTime(2026, 12, 25 - d)),
        f('okt', DateTime(2026, 10, 5)),
        f('juni', DateTime(2026, 6, 5)),
        f('mei', DateTime(2026, 5, 5)),
        f('april', DateTime(2026, 4, 5)),
      ];
      final gone = expiredBackups(files).map((x) => x.id).toSet();
      final kept = files.map((x) => x.id).toSet()..removeAll(gone);
      expect(kept.where((x) => x.startsWith('hari-ini')), hasLength(driveKeep));
      expect(kept, containsAll(['h1', 'h13', 'okt', 'juni', 'mei', 'april']));
      expect(kept, isNot(contains('h20')));
      expect(expiredBackups(files.take(driveKeep).toList()), isEmpty);
    });
  });
}
