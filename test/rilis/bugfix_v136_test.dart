// Regresi perburuan bug v1.36: cadangan, hapus data, dan sinkron.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/db_factory_io.dart' show holdDbLock;
import 'package:catatku/data/db_status.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/platform/files_io.dart';
import 'package:catatku/ui/screens/locked_db.dart';
import 'package:catatku/platform/backup.dart';
import 'package:catatku/ui/sheets/restore_sheet.dart';
import 'package:catatku/ui/sheets/kas_sheet.dart';
import 'package:catatku/ui/sheets/debt_sheets.dart';
import 'package:catatku/ui/sheets/privacy_sheet.dart';
import 'package:catatku/ui/widgets/fx.dart' show holdCelebrations;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

import '../fixtures/surfaces.dart' show loadAppFonts;

Future<(Repository, DatabaseFactory)> _open([DatabaseFactory? f]) async {
  final factory = f ?? newDatabaseFactoryMemory();
  final r = await Repository.open(() => factory.openDatabase('t.db'));
  return (r, factory);
}

Future<Repository> _repo() async {
  final (r, _) = await _open();
  await r.removeSamples();
  return r;
}

Txn _txn(Repository r, String id, {int amount = 5000, DateTime? at}) => Txn(
  id: id,
  bookId: r.defaultBookId,
  kind: TxKind.expense,
  amount: amount,
  accountId: r.accounts.first.id,
  occurredAt: at ?? DateTime(2026, 12, 1),
);

Future<void> _show(WidgetTester t, Repository r, Widget sheet) async {
  await t.pumpWidget(
    AppScope(
      repo: r,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(body: SingleChildScrollView(child: sheet)),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });
  setUp(() => holdCelebrations++);
  tearDown(() => holdCelebrations--);

  group('penyimpanan', () {
    test('satu baris rusak tidak membuat aplikasi gagal dibuka', () async {
      final (r, f) = await _open();
      await r.upsert(_txn(r, 'baik'));
      final db = await f.openDatabase('t.db');
      await stringMapStoreFactory.store(tTxns).record('rusak').put(db, {
        'id': 'rusak',
        'kind': 'jenis-baru',
      });
      final (again, _) = await _open(f);
      expect(again.byId(tTxns, 'baik'), isNotNull);
      expect(again.byId(tTxns, 'rusak'), isNull);
    });

    test('jam yang tertinggal: ubahan di sini tetap lebih baru', () async {
      final r = await _repo();
      final ahead = DateTime.now().toUtc().add(const Duration(hours: 3));
      final remote = _txn(r, 'x')..updatedAt = ahead;
      await r.applyRemoteAll([(tTxns, remote.toJson())]);
      final mine = r.byId(tTxns, 'x')! as Txn;
      expect(mine.updatedAt, ahead);
      await r.upsert(mine..amount = 9000);
      expect(mine.updatedAt.isAfter(ahead), isTrue);
    });

    test('versi lama dari server dibalas dengan kirim ulang', () async {
      final r = await _repo();
      final mine = _txn(r, 'x', amount: 9000);
      await r.upsert(mine);
      mine.dirty = false;
      final old = _txn(r, 'x')
        ..updatedAt = mine.updatedAt.subtract(const Duration(minutes: 1));
      await r.applyRemoteAll([(tTxns, old.toJson())]);
      final now = r.byId(tTxns, 'x')! as Txn;
      expect(now.amount, 9000);
      expect(now.dirty, isTrue);
    });

    test('dua perangkat menghapus buku berbeda: tetap ada satu', () async {
      final r = await _repo();
      for (final b in [...r.books]) {
        await r.remove(b);
      }
      expect(r.books, isEmpty);
      await r.ensureBook();
      expect(r.books, hasLength(1));
      expect(r.defaultBookId, r.books.single.id);
    });

    test('kategori ganda digabung juga di keinginan dan acara', () async {
      final r = await _repo();
      final c = r.rootsOf(TxKind.expense).first;
      final twin = Category.fromJson(c.toJson()..['id'] = 'kembar');
      await r.upsertAll([
        twin,
        Wish(id: 'w', name: 'Sepatu', price: 1)..categoryId = 'kembar',
        EventPlan(id: 'e', name: 'Hajatan', categoryId: 'kembar'),
      ]);
      await mergeDuplicateCategories(r);
      final keep = r
          .rootsOf(TxKind.expense)
          .singleWhere((x) => x.name == c.name)
          .id;
      expect((r.byId(tWishes, 'w')! as Wish).categoryId, keep);
      expect((r.byId(tEvents, 'e')! as EventPlan).categoryId, keep);
    });
  });

  group('cadangan', () {
    test('data bawaan tidak layak dicadangkan, isian sendiri layak', () async {
      final r = await _repo();
      expect(r.worthBackup, isFalse);
      await r.upsert(_txn(r, 'x'));
      expect(r.worthBackup, isTrue);
    });

    test('pulihkan di HP baru: selesai utuh dan tersimpan', () async {
      final src = await _repo();
      await src.upsert(_txn(src, 'x', amount: 7000));
      final text = exportJson(src);

      final (dst, f) = await _open();
      final n = await dst.restoreBackup(parseBackup(text));
      expect(n, greaterThan(0));
      expect((dst.byId(tTxns, 'x')! as Txn).amount, 7000);
      expect(dst.books.map((b) => b.id), src.books.map((b) => b.id));
      final (again, _) = await _open(f);
      expect((again.byId(tTxns, 'x')! as Txn).amount, 7000);
      expect(again.books, hasLength(src.books.length));
    });

    test('data yang sudah dihapus kembali dari cadangan', () async {
      final r = await _repo();
      await r.upsert(_txn(r, 'x'));
      final text = exportJson(r);
      await r.remove(r.byId(tTxns, 'x')!);
      await r.restoreBackup(parseBackup(text));
      expect(r.byId(tTxns, 'x')!.deleted, isFalse);
    });

    test('baris rusak dilewati dan dilaporkan', () async {
      final r = await _repo();
      await r.upsert(_txn(r, 'x'));
      final j = jsonDecode(exportJson(r)) as Map<String, dynamic>;
      (j[tTxns] as List).addAll([
        {'id': 'rusak'},
        5,
      ]);
      j['tabel_masa_depan'] = [<String, Object>{}];
      var bad = 0;
      final list = parseBackup(jsonEncode(j), onSkipped: (n) => bad = n);
      expect(list.whereType<Txn>().map((t) => t.id), contains('x'));
      expect(bad, 3);
      expect(() => parseBackup('[]'), throwsFormatException);
      expect(() => parseBackup('{"app":"lain"}'), throwsFormatException);
    });

    test('berkas .json.gz dari Drive bisa dibaca', () {
      final plain = utf8.encode('{"app":"catatku"}');
      expect(decodeBackup(plain), '{"app":"catatku"}');
      expect(
        decodeBackup(const GZipEncoder().encodeBytes(plain)),
        '{"app":"catatku"}',
      );
    });

    test('merapikan hanya menyentuh cadangan otomatis', () async {
      final dir = Directory.systemTemp.createTempSync('catatku');
      addTearDown(() => dir.deleteSync(recursive: true));
      const manual = ['celengin-penting.json', 'celengin-20200101-0800.json'];
      for (final n in manual) {
        File('${dir.path}/$n').writeAsStringSync('punyaku');
      }
      for (var d = 1; d <= 7; d++) {
        File('${dir.path}/celengin-2020010$d.json').writeAsStringSync('$d');
      }
      final path = await writeAutoBackup(dir.path, utf8.encode('baru'));
      expect(File(path).readAsStringSync(), 'baru');
      expect(autoBackupsIn(dir.path), hasLength(5));
      expect(autoBackupsIn(dir.path).first.path, path);
      for (final n in manual) {
        expect(File('${dir.path}/$n').existsSync(), isTrue, reason: n);
      }
      expect(dir.listSync().where((f) => f.path.endsWith('.tmp')), isEmpty);
    });
  });

  group('hapus data', () {
    test('sisa data pribadi di pengaturan ikut terhapus', () async {
      final (r, f) = await _open();
      await r.upsert(_txn(r, 'x'));
      r.settings.extra
        ..['vault_key'] = 'rahasia'
        ..['sync_cursor'] = '2026'
        ..['pos_held'] = [<String, Object>{}]
        ..['profile'] = {'name': 'Budi'}
        ..['warna'] = 'hijau';
      await r.saveSettings();
      await r.wipeLocal();
      for (final x in [r, (await _open(f)).$1]) {
        expect(x.byId(tTxns, 'x'), isNull);
        expect(x.books, isNotEmpty);
        expect(x.settings.extra['warna'], 'hijau');
        for (final k in ['vault_key', 'sync_cursor', 'pos_held', 'profile']) {
          expect(x.settings.extra.containsKey(k), isFalse, reason: k);
        }
      }
    });

    testWidgets('lembar hapus data dan pulihkan tampil', (t) async {
      final r = (await t.runAsync(_repo))!;
      await _show(t, r, const WipeLocalSheet());
      expect(t.takeException(), isNull);
      await _show(t, r, const RestoreSheet());
      expect(find.text('Pilih berkas cadangan'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'bukan cadangan');
      await t.pump();
      await t.runAsync(() async {
        await t.tap(find.text('Pulihkan'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await t.pump();
      expect(find.byType(RestoreSheet), findsOneWidget);
      expect(find.text('Memulihkan…'), findsNothing);
      expect(t.takeException(), isNull);
    });
  });

  group('dua jendela', () {
    test('jendela kedua ditolak selama yang pertama terbuka', () async {
      final dir = Directory.systemTemp.createTempSync('catatku');
      addTearDown(() => dir.deleteSync(recursive: true));
      // Kunci berkas berlaku antarproses, jadi pemegangnya proses lain.
      final other = await Process.start('python3', [
        '-c',
        'import fcntl,sys\n'
            'f=open(sys.argv[1],"w")\n'
            'fcntl.lockf(f,fcntl.LOCK_EX)\n'
            'print("siap",flush=True)\n'
            'sys.stdin.read()',
        '${dir.path}/catatku.lock',
      ]);
      await other.stdout.transform(utf8.decoder).first;
      await expectLater(holdDbLock(dir.path), throwsA(isA<DbInUse>()));
      await other.stdin.close();
      await other.exitCode;
      await holdDbLock(dir.path);
    }, testOn: 'linux');

    testWidgets('layar sudah terbuka punya tombol coba lagi', (t) async {
      var n = 0;
      await t.pumpWidget(AlreadyOpenApp(onRetry: () async => n++));
      await t.pump();
      await t.tap(find.byType(FilledButton));
      await t.pump();
      expect(n, 1);
      expect(t.takeException(), isNull);
    });
  });

  group('fitur lain', () {
    testWidgets('utang yang jadi cicilan tetap ingat yang sudah dibayar', (
      t,
    ) async {
      final r = (await t.runAsync(_repo))!;
      final d = Debt(id: 'd', person: 'Budi', amount: 1200000)..paid = 300000;
      await t.runAsync(() => r.upsert(d));
      await _show(t, r, DebtEditor(existing: d));
      await t.tap(find.text('Cicilan bertenor'));
      await t.pump(const Duration(milliseconds: 400));
      await t.enterText(find.widgetWithText(TextField, 'Tenor'), '12');
      await t.enterText(
        find.widgetWithText(TextField, 'Cicilan per bulan'),
        '100000',
      );
      await t.pump();
      await t.ensureVisible(find.text('Simpan'));
      await t.runAsync(() async {
        await t.tap(find.text('Simpan'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      final now = r.byId(tDebts, 'd')! as Debt;
      expect(now.isInstallment, isTrue);
      expect(now.paid, 300000);
      await t.pump(const Duration(seconds: 1));
    });

    testWidgets('catatan kas tidak dobel bila sinkron datang saat diubah', (
      t,
    ) async {
      final r = (await t.runAsync(_repo))!;
      final at = DateTime(2026, 12, 2);
      final k = Kas(id: 'k', name: 'RT')
        ..members = [KasMember(0, 'Budi')]
        ..entries = [KasEntry(at, -5000, 'Konsumsi')];
      await t.runAsync(() => r.upsert(k));
      await _show(t, r, KasEntryEditor('k', existing: k.entries.single));
      final remote = Kas.fromJson(k.toJson())
        ..updatedAt = k.updatedAt.add(const Duration(minutes: 1));
      await t.runAsync(() => r.applyRemoteAll([(tKas, remote.toJson())]));
      await t.pump();
      await t.enterText(find.widgetWithText(TextField, 'Jumlah'), '8000');
      await t.runAsync(() async {
        await t.tap(find.text('Simpan'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      final now = r.byId(tKas, 'k')! as Kas;
      expect(now.entries.map((e) => e.amount), [-8000]);
      await t.pump(const Duration(seconds: 1));
    });
  });
}
