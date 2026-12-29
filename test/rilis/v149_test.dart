// Versi 1.49: hapus permanen dari Tempat sampah.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:catatku/data/invest_ops.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/txn_links.dart';
import 'package:catatku/main.dart';
import 'package:catatku/platform/attach.dart';
import 'package:catatku/platform/backup.dart';
import 'package:catatku/platform/services.dart';
import 'package:catatku/ui/sheets/trash_sheet.dart';
import 'package:catatku/ui/sheets/update_sheet.dart';
import 'package:catatku/ui/shell.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

import '../fixtures/surfaces.dart';

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  r.settings.onboarded = true;
  await r.removeSamples();
  return r;
}

Txn _txn(Repository r, String id, {String memo = 'rahasia', String? rule}) =>
    Txn(
      id: id,
      bookId: r.defaultBookId,
      kind: TxKind.expense,
      amount: 12345,
      occurredAt: DateTime.now(),
      memo: memo,
      accountId: r.accounts.first.id,
      recurringId: rule,
    );

/// Beranda punya animasi yang tidak pernah diam, jadi pumpAndSettle tidak selesai.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Baris seperti yang diterima perangkat lain lewat sinkron.
Json _sent(Entity e) =>
    (jsonDecode(jsonEncode(e.toJson())) as Json)..remove('attachment');

void main() {
  late Directory base;
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
    base = Directory.systemTemp.createTempSync('catatku-v149');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => base.path,
        );
  });
  tearDownAll(() => base.deleteSync(recursive: true));

  test(
    'isinya hilang, hanya yang dipilih, dan bertahan dibuka ulang',
    () async {
      final f = newDatabaseFactoryMemory();
      final r = await Repository.open(() => f.openDatabase('p.db'));
      await r.upsertAll([_txn(r, 'a'), _txn(r, 'b'), _txn(r, 'c')]);
      await deleteTxnsLinked(r, [r.txn('a')!, r.txn('b')!]);
      // 'c' masih hidup: tidak boleh ikut terhapus walau diminta.
      expect(await purgeTxns(r, [r.txn('a')!, r.txn('c')!]), 1);
      expect(trashedTxns(r).map((t) => t.id), ['b']);
      expect(r.txn('c')!.deleted, isFalse);
      expect(jsonEncode(r.txn('a')!.toJson()), isNot(contains('rahasia')));
      expect(jsonEncode(r.txn('a')!.toJson()), isNot(contains('12345')));
      expect(exportJson(r), isNot(contains('"id":"a"')));

      final again = await Repository.open(() => f.openDatabase('p.db'));
      expect(again.txn('a')!.purged, isTrue);
      expect(trashedTxns(again).map((t) => t.id), ['b']);
      await restoreFromTrash(again, again.txn('a')!);
      expect(again.txn('a')!.deleted, isTrue);
    },
  );

  test('perangkat lain ikut menghapus dan tidak memunculkannya lagi', () async {
    final a = await _repo(), b = await _repo();
    await a.upsertAll([_txn(a, 'x')]);
    await b.applyRemote(tTxns, _sent(a.txn('x')!));
    await deleteTxnsLinked(a, [a.txn('x')!]);
    await b.applyRemote(tTxns, _sent(a.txn('x')!));
    expect(trashedTxns(b), hasLength(1));
    final old = _sent(b.txn('x')!);
    await purgeTxns(a, trashedTxns(a));
    expect(a.txn('x')!.dirty, isTrue); // masih harus dikirim
    await b.applyRemote(tTxns, _sent(a.txn('x')!));
    expect(trashedTxns(b), isEmpty);
    expect(b.txn('x')!.memo, '');
    await a.applyRemote(tTxns, old);
    expect(a.txn('x')!.purged, isTrue);
  });

  test('catatan berulang tidak dibuat ulang', () async {
    final r = await _repo();
    final now = DateTime.now();
    final rule = RecurringRule(
      id: 'aturan',
      bookId: r.defaultBookId,
      amount: 5000,
      nextDate: DateTime(now.year, now.month, now.day),
    );
    await r.upsert(rule);
    final start = r.recurring.single.nextDate;
    expect(r.runRecurring(), 1);
    await deleteTxnsLinked(r, r.allTxns);
    await purgeTxns(r, trashedTxns(r));
    // Aturan dari perangkat lain bisa memundurkan tanggalnya.
    await r.upsert(r.recurring.single..nextDate = start);
    expect(r.runRecurring(), 0);
    expect(r.allTxns, isEmpty);
  });

  test('pasangan reimburse dihapus bersama', () async {
    final r = await _repo();
    final e = _txn(r, 'e')..reimburse = 1;
    await r.upsert(e);
    await settleReimburse(r, e, r.accounts.first.id);
    await deleteTxnsLinked(r, [r.txn('e')!]);
    final income = trashedTxns(r).firstWhere((t) => t.reimburseOf == 'e');
    expect(await purgeTxns(r, [income]), 2);
    expect(trashedTxns(r), isEmpty);
  });

  test('pengeluaran yang sudah dihapus permanen tidak ikut hidup', () async {
    final r = await _repo();
    final income = _txn(r, 'i')..reimburseOf = 'e';
    await r.upsertAll([_txn(r, 'e'), income]);
    await deleteTxnsLinked(r, [r.txn('e')!, income]);
    await purgeTxns(r, [r.txn('e')!]);
    await restoreFromTrash(r, r.txn('i')!);
    expect(r.allTxns.map((t) => t.id), ['i']);
    expect(r.txn('e')!.purged, isTrue);
  });

  test('investasi bisa memakai dompet lagi setelahnya', () async {
    final r = await _repo();
    final acc = r.accounts.first.id;
    final inv = Investment(id: 'inv', name: 'Emas');
    final trade = InvestTrade(
      id: 't1',
      kind: TradeKind.buy,
      at: DateTime.now(),
      qty: 1,
      amount: 5000,
    );
    await saveTrade(r, inv, trade, accountId: acc);
    await saveTrade(r, inv, trade);
    expect(await purgeTxns(r, trashedTxns(r)), 1);
    await saveTrade(r, inv, trade, accountId: acc);
    final t = r.allTxns.single;
    expect((t.amount, t.purged, t.extra['sample']), (5000, false, null));
  });

  test('foto struk ikut terhapus, kecuali masih dipakai', () async {
    final r = await _repo();
    final mine = await storeReceiptBytes([1], 'image/png', 'mine');
    final shared = await storeReceiptBytes([2], 'image/png', 'shared');
    await r.upsertAll([
      _txn(r, 'a')..attachment = mine,
      _txn(r, 'b')..attachment = shared,
      _txn(r, 'c')..attachment = shared,
    ]);
    await deleteTxnsLinked(r, [r.txn('a')!, r.txn('b')!]);
    await cleanPurgedReceipts(r);
    expect(await readReceipt(mine), [1]); // baru di Tempat sampah
    // Dihapus permanen di perangkat lain.
    final other = await _repo();
    await other.applyRemote(tTxns, _sent(r.txn('a')!));
    await purgeTxns(other, trashedTxns(other));
    await r.applyRemote(tTxns, _sent(other.txn('a')!));
    await purgeTxns(r, [r.txn('b')!]);
    final at = r.txn('a')!.updatedAt;
    await cleanPurgedReceipts(r);
    expect(await readReceipt(mine), isNull);
    expect(await readReceipt(shared), [2]);
    expect(r.txn('a')!.attachment, isNull);
    expect((r.txn('a')!.updatedAt, r.txn('a')!.dirty), (at, false));
  });

  testWidgets('satu per satu dan kosongkan, dengan pertanyaan dulu', (t) async {
    t.view.physicalSize = const Size(390, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final r = (await t.runAsync(_repo))!;
    await t.runAsync(() async {
      await r.upsertAll([
        for (final x in ['Kopi', 'Bensin', 'Parkir']) _txn(r, x, memo: x),
      ]);
      await deleteTxnsLinked(r, r.allTxns);
    });
    await t.pumpWidget(CatatkuApp(repo: r));
    await t.pump(const Duration(seconds: 1));
    unawaited(openTrash(t.element(find.byType(Shell))));
    await _settle(t);
    final row = find.byKey(const ValueKey('Kopi'));
    final button = find.descendant(
      of: row,
      matching: find.text('Hapus permanen'),
    );
    await t.tap(button);
    await _settle(t);
    await t.tap(find.text('Batal'));
    await _settle(t);
    expect(row, findsOneWidget);

    Future<void> confirm(String label) async {
      await t.runAsync(() async {
        await t.tap(find.widgetWithText(FilledButton, label));
        for (var i = 0; i < 100 && trashedTxns(r).length == _count; i++) {
          await t.pump(const Duration(milliseconds: 50));
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await _settle(t);
    }

    _count = 3;
    await t.tap(button);
    await _settle(t);
    await confirm('Hapus permanen');
    expect(row, findsNothing);
    expect(trashedTxns(r), hasLength(2));

    _count = 2;
    await t.tap(find.text('Kosongkan'));
    await _settle(t);
    expect(find.textContaining('2 catatan dihapus selamanya'), findsOneWidget);
    await confirm('Kosongkan');
    expect(find.text('Tempat sampah kosong'), findsOneWidget);
    expect(find.text('Kosongkan'), findsNothing);
    appMessenger.currentState?.removeCurrentSnackBar();
    await _settle(t);
  });

  for (final (width, scale) in [(320.0, 1.6), (390.0, 1.0), (1280.0, 1.0)]) {
    testWidgets('muat di lebar $width, huruf $scale', (t) async {
      t.view.physicalSize = Size(width, 900);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      final r = (await t.runAsync(_repo))!;
      await t.runAsync(() async {
        await r.upsertAll([
          _txn(r, 'a', memo: 'Makan siang bersama tim'),
          _txn(r, 'b', memo: 'Bensin'),
        ]);
        await deleteTxnsLinked(r, r.allTxns);
      });
      await t.pumpWidget(CatatkuApp(repo: r));
      await t.pump(const Duration(seconds: 1));
      unawaited(openTrash(t.element(find.byType(Shell))));
      await _settle(t);
      expect(find.text('Hapus permanen'), findsNWidgets(2));
      expect(t.takeException(), isNull);
      if (Platform.environment['FOTO'] case final dir?) {
        await expectLater(
          find.byType(CatatkuApp),
          matchesGoldenFile('$dir/sampah-${width.toInt()}.png'),
        );
      }
    });
  }
}

var _count = 0;
