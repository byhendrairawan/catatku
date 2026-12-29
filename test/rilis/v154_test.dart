import 'dart:async';

import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/screens/home_mosaic.dart';
import 'package:catatku/ui/sheets/home_layout.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:catatku/ui/widgets/txn_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' hide Finder;

import '../fixtures/surfaces.dart';

/// v1.54: mozaik di atas Beranda.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  late Repository r;
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
  }

  Future<void> open(
    WidgetTester t, {
    Size size = const Size(390, 844),
    double text = 1,
    void Function(Settings s)? set,
    bool debts = true,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    r = (await t.runAsync(
      () => Repository.open(
        () => newDatabaseFactoryMemory().openDatabase('t.db'),
      ),
    ))!;
    r.settings.onboarded = true;
    set?.call(r.settings);
    if (!debts) {
      await t.runAsync(() => r.removeSamples());
    } else {
      // Dua yang pasti sudah lewat, tidak bergantung tanggal tes dijalankan.
      final now = DateTime.now();
      await t.runAsync(
        () => r.upsertAll([
          for (final x in ['Budi', 'Sari'])
            Debt(id: x, person: x, amount: 250000)
              ..due = DateTime(now.year, now.month, now.day - 3),
        ]),
      );
    }
    await t.pumpWidget(CatatkuApp(repo: r));
    await settle(t);
  }

  Rect at(WidgetTester t, Finder f) => t.getRect(f);
  final pay = find.descendant(
    of: find.byType(HomeMosaic),
    matching: find.widgetWithText(FilledButton, 'Bayar'),
  );
  final more = find.textContaining(RegExp(r'^\d+ lainnya$'));
  // Tanpa tagihan yang disisihkan, kotak kedua berisi pengeluaran.
  final second = find.textContaining(RegExp(r'^(Untuk tagihan|Pengeluaran)$'));
  Finder tile(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(AppCard)).first;

  testWidgets('HP: yang mendesak di kiri, angka di kanan, sama tinggi', (
    t,
  ) async {
    await open(t);
    final due = at(
      t,
      find.ancestor(of: pay, matching: find.byType(AppCard)).first,
    );
    final left = at(t, tile('Sisa bulan ini'));
    expect(due.right, lessThan(left.left));
    expect(due.top, left.top);
    expect(due.top, greaterThan(at(t, find.byType(HeroCard)).bottom));
    expect(
      due.bottom,
      closeTo(
        at(
          t,
          find.ancestor(of: more, matching: find.byType(AppCard)).first,
        ).bottom,
        .5,
      ),
    );
    // Transaksi terbaru tetap mulai terlihat di layar pertama.
    expect(at(t, find.byType(TxnList)).top, lessThan(844));
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('layar lebar: sampul, mendesak, dan angka sebaris', (t) async {
    await open(t, size: const Size(1280, 900));
    final hero = at(t, find.byType(HeroCard));
    final due = at(
      t,
      find.ancestor(of: pay, matching: find.byType(AppCard)).first,
    );
    expect(due.left, greaterThan(hero.right));
    expect(due.top, hero.top + 8);
    expect(due.bottom, hero.bottom);
    expect(find.byType(WeekCard), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('daftar lengkap dibuka lalu diringkas lagi', (t) async {
    await open(t, size: const Size(390, 2000));
    await t.tap(more);
    await t.pump();
    expect(find.text('Perlu diurus'), findsOneWidget);
    expect(more, findsNothing);
    await t.tap(find.text('Ringkas'));
    await t.pump();
    expect(more, findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('"Perlu diurus" dimatikan: dua angka berdampingan', (t) async {
    await open(t, set: (s) => s.homeHidden = {'due'});
    expect(pay, findsNothing);
    expect(find.textContaining('lainnya'), findsNothing);
    final a = at(t, tile('Sisa bulan ini'));
    final b = at(
      t,
      find.ancestor(of: second, matching: find.byType(AppCard)).first,
    );
    expect(a.top, b.top);
    expect(a.width, closeTo(b.width, .5));
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('tanpa catatan: pemasukan dan pengeluaran saja', (t) async {
    await open(t, debts: false);
    expect(pay, findsNothing);
    expect(find.text('Pemasukan'), findsOneWidget);
    expect(find.text('Pengeluaran'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('huruf besar: kotak bertumpuk selebar layar', (t) async {
    await open(t, size: const Size(360, 2400), text: 1.6);
    final a = at(t, tile('Sisa bulan ini'));
    final b = at(
      t,
      find.ancestor(of: second, matching: find.byType(AppCard)).first,
    );
    expect(b.top, greaterThan(a.bottom));
    expect(a.width, 360 - 32);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Atur Beranda: "Perlu diurus" dimatikan, tidak diurutkan', (
    t,
  ) async {
    await open(t, size: const Size(390, 1600));
    unawaited(openHomeLayout(t.element(find.byType(Shell))));
    await settle(t);
    final row = find.widgetWithText(SwitchListTile, 'Perlu diurus');
    expect(row, findsOneWidget);
    expect(
      find.ancestor(of: row, matching: find.byType(ReorderableListView)),
      findsNothing,
    );
    await t.tap(row);
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await settle(t);
    expect(r.settings.homeHidden, contains('due'));
    expect(pay, findsNothing);
    await t.pump(const Duration(seconds: 6));
  });
}
