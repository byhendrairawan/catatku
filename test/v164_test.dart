import 'dart:io';
import 'dart:ui' show SemanticsAction;

import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/shell.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' hide Finder;

/// Navigasi kapsul: bawah di HP, tegak di kiri pada layar lebar.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    final font = FontLoader('PlusJakartaSans');
    for (final w in [400, 500, 600, 700, 800]) {
      final b = File('assets/fonts/PlusJakartaSans-$w.ttf').readAsBytesSync();
      font.addFont(Future.value(ByteData.sublistView(b)));
    }
    await font.load();
  });

  Future<Repository> open(WidgetTester t, Size size) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final r = (await t.runAsync(
      () => Repository.open(
        () => newDatabaseFactoryMemory().openDatabase('v164.db'),
      ),
    ))!;
    r.settings.onboarded = true;
    await t.pumpWidget(CatatkuApp(repo: r));
    await t.pump(const Duration(seconds: 1));
    return r;
  }

  Finder tab(String name) => find.byWidgetPredicate(
    (w) =>
        w is Semantics &&
        w.properties.label == name &&
        w.properties.selected != null,
  );
  bool selected(WidgetTester t, String name) =>
      t.widget<Semantics>(tab(name)).properties.selected!;

  for (final width in [320.0, 390.0, 600.0]) {
    testWidgets('kapsul dan menu catat muat di lebar $width', (t) async {
      await open(t, Size(width, 760));
      final screen = Offset.zero & Size(width, 760);
      for (final name in ['Statistik', 'Rencana', 'Dompet', 'Beranda']) {
        await t.tap(tab(name));
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        expect(selected(t, name), isTrue);
        // Hanya tab yang dibuka yang menampilkan namanya.
        expect(
          find.descendant(of: tab(name), matching: find.byType(Text)),
          findsOneWidget,
        );
        for (final other in ['Beranda', 'Statistik', 'Rencana', 'Dompet']) {
          final r = t.getRect(tab(other));
          expect(r.width, greaterThanOrEqualTo(48));
          expect(r.height, greaterThanOrEqualTo(48));
          expect(screen.contains(r.topLeft), isTrue);
          expect(screen.contains(r.bottomRight), isTrue);
          if (other == name) continue;
          expect(
            find.descendant(of: tab(other), matching: find.byType(Text)),
            findsNothing,
          );
        }
      }
      await t.tap(find.bySemanticsLabel('Catat transaksi'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      for (final kind in ['pengeluaran', 'pemasukan', 'transfer']) {
        final r = t.getRect(find.bySemanticsLabel('Catat $kind'));
        expect(screen.contains(r.topLeft), isTrue, reason: kind);
        expect(screen.contains(r.bottomRight), isTrue, reason: kind);
      }
      final tip = t.getRect(find.textContaining('tahan tombol +'));
      expect(screen.contains(tip.topLeft), isTrue);
      expect(screen.contains(tip.bottomRight), isTrue);
      await t.tapAt(const Offset(20, 100));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.bySemanticsLabel('Catat transfer'), findsNothing);
      await t.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('di Pengaturan tidak ada tab yang terpilih', (t) async {
    await open(t, const Size(390, 760));
    t.state<ShellState>(find.byType(Shell)).go(4);
    await t.pump(const Duration(seconds: 1));
    for (final name in ['Beranda', 'Statistik', 'Rencana', 'Dompet']) {
      expect(selected(t, name), isFalse, reason: name);
    }
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('pembaca layar bisa membuka tab dan menu catat', (t) async {
    final h = t.ensureSemantics();
    await open(t, const Size(390, 760));
    for (final label in ['Rencana', 'Catat transaksi']) {
      expect(
        t
            .getSemantics(find.bySemanticsLabel(label).last)
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue,
        reason: label,
      );
    }
    await t.pump(const Duration(seconds: 5));
    h.dispose();
  });

  for (final size in const [Size(800, 1100), Size(1280, 800), Size(900, 420)]) {
    testWidgets('kapsul tegak di layar $size', (t) async {
      await open(t, size);
      for (final name in [
        'Statistik',
        'Rencana',
        'Dompet',
        'Pengaturan',
        'Beranda',
      ]) {
        await t.ensureVisible(tab(name));
        await t.pump();
        await t.tap(tab(name));
        await t.pump(const Duration(seconds: 1));
        expect(selected(t, name), isTrue, reason: name);
        expect(t.getRect(tab(name)).right, lessThan(112));
      }
      // Pintasan angka tetap bekerja, dan + langsung membuka catatan baru.
      await t.sendKeyEvent(LogicalKeyboardKey.digit3);
      await t.pump(const Duration(seconds: 1));
      expect(selected(t, 'Rencana'), isTrue);
      final add = find.bySemanticsLabel('Catat transaksi');
      await t.ensureVisible(add);
      await t.pump();
      await t.tap(add);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      // Simpan terlihat utuh, juga saat HP dimiringkan.
      final save = find.widgetWithText(FilledButton, 'Simpan');
      expect(t.getRect(save).bottom, lessThanOrEqualTo(size.height));
      expect(save.hitTestable(), findsOneWidget);
      if (size.height < 500) {
        // Papan ketik terbuka: ruangnya sempit, tapi tidak ada yang meluap.
        t.view.viewInsets = const FakeViewPadding(bottom: 220);
        await t.pump(const Duration(seconds: 1));
        await t.ensureVisible(save);
        await t.pump(const Duration(seconds: 1));
        expect(save.hitTestable(), findsOneWidget);
      }
      await t.pump(const Duration(seconds: 5));
    });
  }
}
