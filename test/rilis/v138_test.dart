// v1.38: foto struk ikut cadangan, utang di kekayaan bersih, draf layar Catat,
// dan catatan galat.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/net_worth.dart';
import 'package:catatku/domain/health.dart';
import 'package:catatku/domain/txn_draft.dart';
import 'package:catatku/main.dart';
import 'package:catatku/platform/attach.dart';
import 'package:catatku/platform/backup.dart';
import 'package:catatku/platform/error_log.dart';
import 'package:catatku/platform/gdrive.dart';
import 'package:catatku/platform/services.dart';
import 'package:catatku/ui/sheets/error_sheet.dart';
import 'package:catatku/ui/sheets/txn_editor.dart';
import 'package:catatku/ui/shell.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

import '../fixtures/surfaces.dart';
import '../layar/gdrive_test.dart' show FakeGoogle;

Txn _txn(String id, {String? photo, int amount = 5000}) => Txn(
  id: id,
  bookId: '',
  kind: TxKind.expense,
  amount: amount,
  occurredAt: DateTime(2026, 12, 1),
)..attachment = photo;

Future<Repository> _open([DatabaseFactory? f]) =>
    Repository.open(() => (f ?? newDatabaseFactoryMemory()).openDatabase('d'));

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final base = Directory.systemTemp.createTempSync('catatku');
  final folder = Directory('${base.path}/struk');

  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => base.path,
    );
  });
  setUp(() {
    if (folder.existsSync()) folder.deleteSync(recursive: true);
    folder.createSync();
  });
  tearDownAll(() => base.deleteSync(recursive: true));

  void photo(String name, List<int> b) =>
      File('${folder.path}/$name').writeAsBytesSync(b);

  group('foto struk', () {
    test('rujukan lama berupa alamat lengkap tetap dikenali', () async {
      photo('a-1.jpg', [1]);
      for (final ref in [
        'a-1.jpg',
        '/var/mobile/Containers/Data/LAMA/struk/a-1.jpg',
        r'C:\Users\a\AppData\struk\a-1.jpg',
      ]) {
        expect(receiptName(ref), 'a-1.jpg', reason: ref);
        expect(await readReceipt(ref), [1], reason: ref);
      }
      for (final ref in [
        '/etc/passwd',
        '//server/struk/a-1.jpg',
        r'\\server\struk\a-1.jpg',
        '../a-1.jpg',
        'data:image/png;base64,AA==',
      ]) {
        expect(receiptName(ref), isNull, reason: ref);
      }
    });

    test('foto baru disimpan sebagai nama, bukan alamat', () async {
      final ref = await storeReceiptBytes([7], 'image/png', 'x');
      expect(ref, isNot(contains('/')));
      expect(await readReceipt(ref), [7]);
      await deleteReceipt(ref);
      expect(await readReceipt(ref), isNull);
    });

    test('cadangan zip dipulihkan di perangkat baru', () async {
      final r = Repository(null);
      photo('a-1.jpg', [1, 2, 3]);
      await r.upsertAll([
        _txn('a', photo: '/lama/struk/a-1.jpg'),
        _txn('b', photo: 'b-1.jpg'), // berkasnya sudah hilang
        _txn('c'),
      ]);
      final b = await makeBackup(r, withPhotos: true);
      expect((b.ext, b.photos, b.skipped), ('zip', 1, false));

      folder.deleteSync(recursive: true);
      final fresh = Repository(null);
      final done = await restoreData(fresh, readBackup(b.bytes));
      expect((done.rows, done.bad, done.lostPhotos), (3, 0, 1));
      expect(await readReceipt(fresh.txn('a')!.attachment!), [1, 2, 3]);
      expect(restoredMessage(done), contains('1 foto struk tidak ditemukan'));
    });

    test('tanpa foto, dimatikan, atau terlalu besar: tetap .json', () async {
      final r = Repository(null);
      await r.upsert(_txn('a', photo: 'a-1.jpg'));
      expect((await makeBackup(r, withPhotos: true)).ext, 'json');
      photo('a-1.jpg', List.filled(50, 1));
      final off = await makeBackup(r, withPhotos: false);
      expect((off.ext, off.skipped), ('json', false));
      final big = await makeBackup(r, withPhotos: true, limit: 10);
      expect((big.ext, big.skipped), ('json', true));
      expect(readBackup(big.bytes).text, contains('"catatku"'));
    });

    test('isi zip tidak bisa menulis ke luar folder foto', () async {
      final r = Repository(null);
      await r.upsert(_txn('a', photo: 'a-1.jpg'));
      final zip = Archive()
        ..addFile(ArchiveFile.string('catatku.json', exportJson(r)))
        ..addFile(ArchiveFile.bytes('struk/../../jahat.jpg', [6]))
        ..addFile(ArchiveFile.bytes('struk/a-1.jpg', [1]));
      final data = readBackup(ZipEncoder().encodeBytes(zip));
      expect(data.photos.keys, ['a-1.jpg']);
      expect(await importReceipt('../jahat.jpg', [6]), isNull);
      expect(
        () => readBackup(ZipEncoder().encodeBytes(Archive())),
        throwsFormatException,
      );
    });

    test('Drive: foto diunggah sekali, dipulihkan, dan bisa dihapus', () async {
      final g = FakeGoogle();
      final r = Repository(null);
      r.settings.extra
        ..['gd_client_id'] = 'k'
        ..['gd_refresh'] = 'x';
      final c = DriveClient(r.settings, client: MockClient(g.handle));
      for (final n in ['a', 'b', 'c']) {
        photo('$n-1.jpg', [n.codeUnitAt(0)]);
        await r.upsert(_txn(n, photo: '$n-1.jpg'));
      }
      await runDriveBackup(r, client: c, force: true);
      expect(r.settings.driveError, isNull);
      expect(g.photos.length, 3);
      await runDriveBackup(r, client: c, force: true);
      expect(g.photos.length, 3, reason: 'tidak diunggah ulang');
      // Daftar cadangan tidak tercampur foto, jadi foto tidak ikut dirapikan.
      expect((await c.list()).length, 2);

      folder.deleteSync(recursive: true);
      final fresh = Repository(null);
      final text = await c.download((await c.list()).first.id);
      final done = await restoreData(
        fresh,
        BackupData(text),
        fetch: photoFetcher(c),
      );
      expect(done.lostPhotos, 0);
      expect(await readReceipt('c-1.jpg'), ['c'.codeUnitAt(0)]);

      expect(await c.deletePhotos(), 3);
      expect(g.photos, isEmpty);
      r.settings.backupPhotos = false;
      await runDriveBackup(r, client: c, force: true);
      expect(g.photos, isEmpty);

      r.settings.backupPhotos = true;
      g.photoFails = true;
      expect(await runDriveBackup(r, client: c, force: true), isNotNull);
      expect(r.settings.driveError, contains('foto struk belum'));
    });
  });

  group('kekayaan bersih', () {
    final now = DateTime(2026, 12, 24);
    Debt debt(String id, DebtKind k, int amount, {int paid = 0}) => Debt(
      id: id,
      person: id,
      kind: k,
      amount: amount,
      paid: paid,
      startDate: DateTime(2026, 11, 10),
    );

    test('utang dan piutang yang belum lunas ikut dihitung', () {
      final t = openDebtTotals([
        debt('a', DebtKind.owe, 1000, paid: 300),
        debt('b', DebtKind.owe, 500, paid: 500),
        debt('c', DebtKind.lend, 200),
      ]);
      expect(t, (owe: 700, lent: 200));
    });

    test('riwayat turun sejak bulan utang dimulai', () {
      final h = netWorthHistory(
        [Account(id: 'x', name: 'x', initialBalance: 5000)],
        [],
        now,
        months: 3,
        debts: [debt('a', DebtKind.owe, 1000), debt('c', DebtKind.lend, 200)],
      );
      expect([for (final x in h) x.$2], [5000, 4200, 4200]);
    });

    testWidgets('Dompet dan cek kesehatan memakai utang yang sama', (t) async {
      t.view.physicalSize = const Size(390, 3000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = (await t.runAsync(_open))!;
      r.settings.onboarded = true;
      final (:owe, :lent) = openDebtTotals(r.debts);
      expect(owe, greaterThan(0));
      await t.pumpWidget(CatatkuApp(repo: r));
      t.state<ShellState>(find.byType(Shell)).go(3);
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 700));
      }
      expect(find.text('Utang & piutang'), findsOneWidget);
      final liab = -r.accounts
          .map(r.balanceOf)
          .where((v) => v < 0)
          .fold(0, (a, b) => a + b);
      final assets = r.accounts
          .map(r.balanceOf)
          .where((v) => v > 0)
          .fold(0, (a, b) => a + b);
      final solvency = financeHealth(
        r,
        DateTime.now(),
      ).items.firstWhere((x) => x.key == 'solvency').value;
      expect(solvency, closeTo((liab + owe) / (assets + lent), 1e-9));
      await t.pump(const Duration(seconds: 6));
    });
  });

  group('draf layar Catat', () {
    late Repository r;
    Future<void> start(WidgetTester t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      r = (await t.runAsync(_open))!;
      r.settings.onboarded = true;
      await t.pumpWidget(CatatkuApp(repo: r));
      await t.pump(const Duration(seconds: 1));
    }

    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 400));
      }
    }

    Future<void> open(WidgetTester t, {Txn? existing}) async {
      openTxnEditor(t.element(find.byType(Shell)), existing: existing).ignore();
      await settle(t);
    }

    Future<void> close(WidgetTester t) async {
      Navigator.of(t.element(find.byType(TxnEditor))).pop();
      await settle(t);
    }

    testWidgets('ditutup tanpa simpan lalu dilanjutkan', (t) async {
      await start(t);
      await open(t);
      for (final k in ['2', '5', '000']) {
        await t.tap(find.text(k).last);
      }
      await t.pump();
      await close(t);
      expect(r.settings.txnDraft?.txn.amount, 25000);
      expect(find.textContaining('disimpan sebagai draf'), findsOneWidget);

      await t.pump(const Duration(seconds: 6));
      await open(t);
      expect(find.textContaining('Belum disimpan'), findsOneWidget);
      await t.tap(find.text('Lanjutkan'));
      await t.pump();
      final n = r.allTxns.length;
      await t.tap(find.text('Simpan'));
      await settle(t);
      expect(r.allTxns.length, n + 1);
      expect(r.allTxns.where((x) => x.amount == 25000), isNotEmpty);
      expect(r.settings.txnDraft, isNull);
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('lembar kosong tidak meninggalkan draf, draf bisa dibuang', (
      t,
    ) async {
      await start(t);
      await open(t);
      await close(t);
      expect(r.settings.txnDraft, isNull);

      await open(t);
      await t.tap(find.text('7').last);
      await t.pump();
      await close(t);
      await open(t);
      await t.tap(find.text('Buang'));
      await t.pump();
      await close(t);
      expect(r.settings.txnDraft, isNull);
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('perubahan catatan lama hanya ditawarkan di catatan itu', (
      t,
    ) async {
      await start(t);
      final x = r.allTxns.firstWhere((x) => x.kind == TxKind.expense);
      await open(t, existing: x);
      await close(t);
      expect(r.settings.txnDraft, isNull, reason: 'tidak ada yang diubah');

      await open(t, existing: x);
      await t.tap(find.text('9').last);
      await t.pump();
      await close(t);
      final draft = r.settings.txnDraft!;
      expect(draft.fits(x), isTrue);
      expect(draft.fits(null), isFalse);
      await open(t);
      expect(find.textContaining('Belum disimpan'), findsNothing);
      await close(t);
      expect(r.settings.txnDraft, isNotNull);

      // Berubah dari perangkat lain: draf lama tidak boleh menimpanya.
      await t.runAsync(() => r.upsert(x..amount = 1));
      expect(draft.fits(x), isFalse);
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('aplikasi ditinggal saat mengisi: draf tersimpan', (t) async {
      await start(t);
      await open(t);
      await t.tap(find.text('8').last);
      await t.pump();
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
        binding.handleAppLifecycleStateChanged(s);
      }
      await t.pump();
      expect(r.settings.txnDraft?.txn.amount, 8);
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        binding.handleAppLifecycleStateChanged(s);
      }
      await settle(t);
      await close(t);
      await t.pump(const Duration(seconds: 6));
    });
  });

  group('catatan galat', () {
    test('tidak memuat isi catatan, digabung, dan dibatasi', () async {
      final r = Repository(null);
      final log = ErrorLog(r);
      final trace = StackTrace.fromString('#0 a\n#1 b');
      log
        ..add(const FormatException('gaji 8500000 rahasia'), trace)
        ..add(const FormatException('lain'), trace)
        ..add(
          FlutterError('Kotak "Sewa kos" meluap 12.5 piksel\nrinci'),
          trace,
        );
      final text = ErrorLog.export(r);
      expect(r.errors.length, 2);
      expect(r.errors.last['n'], 2);
      for (final s in ['8500000', 'rahasia', 'Sewa kos', '12.5', 'rinci']) {
        expect(text, isNot(contains(s)));
      }
      for (var i = 0; i < 50; i++) {
        log.add(StateError('x'), StackTrace.fromString('#0 f$i'));
      }
      expect(r.errors.length, ErrorLog.keep);
    });

    test('tersimpan setelah dibuka ulang, hilang saat data dihapus', () async {
      final f = newDatabaseFactoryMemory();
      final r = await _open(f);
      ErrorLog(r).add(StateError('x'), StackTrace.current);
      await r.saveErrors();
      final again = await _open(f);
      expect(again.errors.single['what'], 'StateError');
      await again.wipeLocal();
      expect((await _open(f)).errors, isEmpty);
      expect(jsonDecode(exportJson(r)), isNot(contains('errors')));
    });

    testWidgets('lembarnya bisa dihapus isinya', (t) async {
      final r = (await t.runAsync(_open))!;
      r.settings.onboarded = true;
      ErrorLog(r).add(StateError('x'), StackTrace.current);
      await t.pumpWidget(CatatkuApp(repo: r));
      await t.pump(const Duration(seconds: 1));
      openErrorLog(t.element(find.byType(Shell))).ignore();
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('StateError'), findsOneWidget);
      await t.tap(find.text('Hapus catatan galat'));
      await t.pump();
      expect(find.text('Tidak ada masalah'), findsOneWidget);
      await t.pump(const Duration(seconds: 6));
    });
  });
}
