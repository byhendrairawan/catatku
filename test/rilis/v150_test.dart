// Versi 1.50: tombol Bukti untuk pengeluaran, pemasukan, dan transfer.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/platform/attach.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/sheets/txn_detail.dart';
import 'package:catatku/ui/sheets/txn_editor.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

import '../fixtures/surfaces.dart';

/// PNG 1x1.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  late Directory base;
  String? picked;
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
    base = Directory.systemTemp.createTempSync('catatku-v150');
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => base.path,
    );
    m.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/image_picker'),
      (_) async => picked,
    );
    await initReceipts();
  });
  setUp(() {
    final src = Platform.environment['STRUK'];
    final f = File('${base.path}/asal.png')
      ..writeAsBytesSync(src == null ? _png : File(src).readAsBytesSync());
    picked = f.path;
  });
  tearDownAll(() => base.deleteSync(recursive: true));

  Future<Repository> start(WidgetTester t) async {
    t.view
      ..physicalSize = const Size(412 * 2, 915 * 2)
      ..devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final r = (await t.runAsync(() async {
      final r = await Repository.open(
        () => newDatabaseFactoryMemory().openDatabase('t.db'),
      );
      r.settings.onboarded = true;
      await r.removeSamples();
      return r;
    }))!;
    await t.pumpWidget(
      RepaintBoundary(
        key: const Key('shot'),
        child: CatatkuApp(repo: r),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    return r;
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  /// Mengetuk lalu menunggu berkasnya benar-benar tertulis.
  Future<void> tapUntil(
    WidgetTester t,
    Finder tap,
    bool Function() done,
  ) async {
    await t.runAsync(() async {
      await t.tap(tap);
      for (var i = 0; i < 200 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
        await t.pump(const Duration(milliseconds: 100));
      }
    });
    await settle(t);
    expect(done(), isTrue);
  }

  /// Simpan tangkapan layar bila SHOTS diisi.
  Future<void> shot(WidgetTester t, String name) async {
    final dir = Platform.environment['SHOTS'];
    if (dir == null) return;
    await t.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await settle(t);
    final b =
        t.renderObject(find.byKey(const Key('shot'))) as RenderRepaintBoundary;
    await t.runAsync(() async {
      final img = await b.toImage(pixelRatio: 2);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  BuildContext ctx(WidgetTester t) => t.element(find.byType(Shell));
  Finder add() => find.bySemanticsLabel('Tambah bukti transaksi');
  Finder has() => find.bySemanticsLabel('Bukti terlampir');

  for (final kind in TxKind.values) {
    testWidgets('bukti terlihat dan tersimpan: ${kind.name}', (t) async {
      final r = await start(t);
      openTxnEditor(ctx(t), kind: kind).ignore();
      await settle(t);
      expect(add(), findsOneWidget);
      await shot(t, 'catat-${kind.name}');
      await t.tap(find.text('5'));
      await t.pump();
      await tapUntil(t, add(), () => has().evaluate().isNotEmpty);
      await shot(t, 'terlampir-${kind.name}');
      if (kind == TxKind.transfer) {
        // Transfer butuh dua dompet; cukup pastikan buktinya bisa dilepas.
        await t.tap(has());
        await settle(t);
        await t.tap(find.text('Lepas bukti'));
        await settle(t);
        expect(add(), findsOneWidget);
        Navigator.of(t.element(find.byType(TxnEditor))).pop();
        await settle(t);
        return;
      }
      await tapUntil(t, find.text('Simpan'), () => r.txns.isNotEmpty);
      final x = r.txns.single;
      expect(x.kind, kind);
      expect(receiptName(x.attachment!), x.attachment);
      expect(await t.runAsync(() => readReceipt(x.attachment!)), isNotNull);
      await t.pump(const Duration(seconds: 5));
      await settle(t);
    });
  }

  testWidgets('pemilih dibatalkan: tidak ada yang berubah', (t) async {
    await start(t);
    picked = null;
    openTxnEditor(ctx(t)).ignore();
    await settle(t);
    await t.tap(add());
    await settle(t);
    expect(add(), findsOneWidget);
    expect(has(), findsNothing);
  });

  testWidgets('bukti menyusul dari detail transaksi', (t) async {
    final r = await start(t);
    await t.runAsync(
      () => r.upsert(
        Txn(
          id: 'gaji',
          bookId: r.defaultBookId,
          kind: TxKind.income,
          amount: 5000000,
          occurredAt: DateTime.now(),
          accountId: r.accounts.first.id,
        ),
      ),
    );
    openTxnDetail(ctx(t), r.txn('gaji')!).ignore();
    await settle(t);
    await shot(t, 'detail-tanpa');
    await tapUntil(
      t,
      find.text('Tambah bukti'),
      () =>
          find.bySemanticsLabel('Lihat bukti transaksi').evaluate().isNotEmpty,
    );
    expect(r.txn('gaji')!.attachment, isNotNull);
    expect(find.text('Tambah bukti'), findsNothing);
    ScaffoldMessenger.of(ctx(t)).removeCurrentSnackBar();
    await shot(t, 'detail-ada');
  });
}
