// Peringatan belanja di Beranda, lembar sarannya, dan batasnya.
// SHOT_DIR=... menyimpan gambar layarnya.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/core/scope.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/shell.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

final _box = GlobalKey();

Future<void> _shot(WidgetTester t, String name) async {
  final dir = Platform.environment['SHOT_DIR'];
  if (dir == null) return;
  await t.runAsync(() async {
    final b = _box.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final i = await b.toImage(pixelRatio: 2);
    final d = await i.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    for (final family in [
      'Figtree',
      'PhosphorRegular',
      'PhosphorBold',
      'PhosphorFill',
    ]) {
      final l = FontLoader(family);
      for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
        final name = f.uri.pathSegments.last;
        if (name.startsWith(family) && name.endsWith('.ttf')) {
          l.addFont(f.readAsBytes().then((b) => ByteData.sublistView(b)));
        }
      }
      await l.load();
    }
  });

  for (final (label, size) in [
    ('hp', const Size(390, 1500)),
    ('desktop', const Size(1920, 1080)),
  ]) {
    testWidgets('kartu, saran, dan batas di $label', (t) async {
      debugDisableShadows = false;
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      late Repository r;
      await t.runAsync(() async {
        r = await Repository.open(
          () => newDatabaseFactoryMemory().openDatabase('t.db'),
        );
        for (final x in r.allTxns.toList()) {
          await r.remove(x);
        }
        r.settings.onboarded = true;
        final today = DateTime.now();
        var n = 0;
        Future<void> add(int amount, String cat, {bool income = false}) {
          final kind = income ? TxKind.income : TxKind.expense;
          return r.upsert(
            Txn(
              id: 'w${n++}',
              bookId: r.books.first.id,
              kind: kind,
              amount: amount,
              categoryId: r.byPath(kind, cat)!.id,
              occurredAt: today,
            ),
          );
        }

        await add(5000000, 'Gaji', income: true);
        await add(2000000, 'Rumah/Sewa kos/kontrakan');
        for (var i = 0; i < 18; i++) {
          await add(25000, 'Kopi/Kopi kafe');
        }
        for (var i = 0; i < 12; i++) {
          await add(25000, 'Makanan/Jajan & camilan');
        }
        await add(300000, 'Makanan/Beras');
      });
      await t.pumpWidget(
        RepaintBoundary(
          key: _box,
          child: CatatkuApp(repo: r),
        ),
      );
      await t.pump(const Duration(seconds: 2));
      expect(
        find.text('Pengeluaran ngopimu sudah sangat tinggi'),
        findsOneWidget,
      );
      await t.tap(find.text('Lihat saran dan 1 lainnya'));
      for (var i = 0; i < 3; i++) {
        await t.pump(const Duration(milliseconds: 500));
      }
      expect(find.textContaining('Sudah 18 kali'), findsOneWidget);
      expect(find.text('Kosmu terlalu mahal untuk pemasukanmu'), findsWidgets);
      await _shot(t, '$label-saran');

      await t.tap(find.text('Ubah batas').at(1));
      for (var i = 0; i < 3; i++) {
        await t.pump(const Duration(milliseconds: 500));
      }
      await _shot(t, '$label-batas');
      await t.runAsync(() async {
        await t.tap(find.text('Jangan diawasi'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await t.pump(const Duration(milliseconds: 500));
      expect(r.settings.watchLimits.values, [0]);

      // Ditutup di Beranda: tidak muncul lagi selama tidak makin parah.
      final nav = Navigator.of(t.element(find.text('Jangan diawasi')));
      nav.popUntil((x) => x.isFirst);
      for (var i = 0; i < 3; i++) {
        await t.pump(const Duration(milliseconds: 500));
      }
      await _shot(t, '$label-beranda');
      await t.runAsync(() async {
        await t.tap(find.text('Tutup'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Peringatan belanja'), findsNothing);
      expect(
        t.element(find.byType(Shell)).repo.settings.watchClosed,
        hasLength(2),
      );
      debugDisableShadows = true;
      await t.pump(const Duration(seconds: 1));
    });
  }
}
