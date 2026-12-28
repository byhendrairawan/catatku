// Transisi v1.69: tab tetap hidup di HP, penanda bergeser, isi yang melipat,
// grafik yang mengalir, dan baris daftar yang pergi dan datang pelan.
import 'dart:io';

import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/screens/history_screen.dart';
import 'package:catatku/ui/screens/settings_screen.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:catatku/ui/widgets/painting.dart';
import 'package:catatku/ui/widgets/txn_list.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' hide Finder;

import 'fixtures/worst_case.dart';

Txn _txn(String id, int day) => Txn(
  id: id,
  bookId: 'b',
  kind: TxKind.expense,
  amount: 1000,
  occurredAt: DateTime(2026, 12, day),
);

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

  Future<Repository> open(WidgetTester t, {bool calm = false}) async {
    t.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    if (calm) {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    }
    final r = (await t.runAsync(() async {
      final r = await Repository.open(
        () => newDatabaseFactoryMemory().openDatabase('v169.db'),
      );
      await applyFixture(r, FixtureState.demo);
      return r;
    }))!;
    r.settings.onboarded = true;
    await t.pumpWidget(CatatkuApp(repo: r));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    return r;
  }

  Future<void> settle(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  Finder tab(String name) => find.byWidgetPredicate(
    (w) =>
        w is Semantics &&
        w.properties.label == name &&
        w.properties.selected != null,
  );
  ShellState shell(WidgetTester t) => t.state(find.byType(Shell));

  test('grafik mengalir dari deret lama ke deret baru', () {
    expect(lerpSeries([0, 100], [100, 0], 0), [0, 100]);
    expect(lerpSeries([0, 100], [100, 0], .5), [50, 50]);
    expect(lerpSeries([0, 100], [100, 0], 1), [100, 0]);
    // Panjangnya boleh berbeda; hasilnya selalu sepanjang deret baru.
    expect(lerpSeries([0, 100], [0, 0, 0], 0), [0, 50, 100]);
    expect(lerpSeries([], [4, 8], .5), [2, 4]);
  });

  test('warna tema mengalir, bukan melompat di tengah', () {
    const a = AppColors.light, b = AppColors.darkColors;
    final mid = a.lerp(b, .5);
    expect(mid.bg, Color.lerp(a.bg, b.bg, .5));
    expect(mid.hero, hasLength(3));
    expect(a.lerp(b, 0), same(a));
    expect(a.lerp(b, 1), same(b));
    expect(a.lerp(null, .5), same(a));
  });

  test('baris yang dihapus tetap di tempatnya sampai selesai melipat', () {
    final a = _txn('a', 9), b = _txn('b', 8), c = _txn('c', 7);
    final m = RowMoves();
    List<String> ids(List<Txn> l) => [
      for (final t in m.track(l, still: false)) t.id,
    ];
    expect(ids([a, b, c]), ['a', 'b', 'c']);
    expect(ids([a, c]), ['a', 'b', 'c']);
    expect(m.gone, {'b'});
    // Digambar ulang di tengah jalan: masih di tempat yang sama.
    expect(ids([a, c]), ['a', 'b', 'c']);
    // Dibatalkan sebelum selesai.
    expect(ids([a, b, c]), ['a', 'b', 'c']);
    expect(m.gone, isEmpty);
    expect(ids([a, c]), hasLength(3));
    m.done('b');
    expect(ids([a, c]), ['a', 'c']);
    // Perubahan besar langsung ditampilkan.
    expect(ids([for (var i = 1; i < 9; i++) _txn('n$i', i)]), hasLength(8));
    expect(m.gone, isEmpty);
    // Gerakan dikurangi: tidak ada yang ditahan.
    expect(m.track([a], still: true), [a]);
    expect(m.gone, isEmpty);
  });

  testWidgets('isi lipatan dilepas setelah tertutup', (t) async {
    Widget app(bool open) => MaterialApp(
      home: Scaffold(
        body: Column(
          children: [Reveal(open: open, child: const Text('isi'))],
        ),
      ),
    );
    await t.pumpWidget(app(false));
    expect(find.text('isi'), findsNothing);
    await t.pumpWidget(app(true));
    await t.pump(const Duration(milliseconds: 60));
    final half = t.getSize(find.byType(Reveal)).height;
    await t.pump(const Duration(seconds: 1));
    final full = t.getSize(find.byType(Reveal)).height;
    expect(half, lessThan(full));
    await t.pumpWidget(app(false));
    expect(find.text('isi'), findsOneWidget);
    await settle(t);
    expect(find.text('isi'), findsNothing);
  });

  testWidgets('menutup sebelum sempat membuka tetap dikabarkan sekali', (
    t,
  ) async {
    var open = true, closed = 0;
    late StateSetter set;
    await t.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (_, s) {
            set = s;
            return Reveal(
              open: open,
              appear: true,
              onClosed: () => set(() => closed++),
              child: const Text('isi'),
            );
          },
        ),
      ),
    );
    set(() => open = false);
    await t.pump();
    await settle(t);
    expect(closed, 1);
    expect(find.text('isi'), findsNothing);
  });

  testWidgets('tab di HP tetap hidup dan isian pencariannya bertahan', (
    t,
  ) async {
    await open(t);
    shell(t).go(4);
    await settle(t);
    await t.enterText(find.byType(TextField), 'tema');
    await t.pump();
    final before = t.state(find.byType(SettingsScreen));
    await t.tap(tab('Statistik'));
    await settle(t);
    expect(find.byType(SettingsScreen), findsNothing);
    shell(t).go(4);
    await settle(t);
    expect(t.state(find.byType(SettingsScreen)), same(before));
    expect(find.text('tema'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('nama tab lama melipat selagi nama tab baru membuka', (t) async {
    await open(t);
    double width(String name) => t.getSize(tab(name)).width;
    final small = width('Rencana'), wide = width('Beranda');
    await t.tap(tab('Rencana'));
    await t.pump();
    expect(width('Rencana'), small);
    await t.pump(const Duration(milliseconds: 60));
    expect(width('Rencana'), inExclusiveRange(small, wide));
    expect(width('Beranda'), inExclusiveRange(small, wide));
    // Berubah pikiran di tengah jalan: lanjut dari posisi sekarang.
    final now = width('Rencana');
    await t.tap(tab('Dompet'));
    await t.pump();
    expect(width('Rencana'), moreOrLessEquals(now, epsilon: .5));
    await settle(t);
    expect(width('Dompet'), moreOrLessEquals(wide, epsilon: .5));
    expect(width('Rencana'), moreOrLessEquals(small, epsilon: .5));
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('mengetuk tab yang terbuka menggulung ke atas', (t) async {
    await open(t);
    await t.drag(find.byType(ListView).first, const Offset(0, -500));
    await settle(t);
    ScrollPosition at() =>
        t.state<ScrollableState>(find.byType(Scrollable).first).position;
    expect(at().pixels, greaterThan(100));
    await t.tap(tab('Beranda'));
    await settle(t);
    expect(at().pixels, 0);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('catatan yang dihapus melipat, lalu hilang', (t) async {
    final r = await open(t);
    openHistory(t.element(find.byType(Shell))).ignore();
    await settle(t);
    // Layar penuh ikut memakai latar tema.
    expect(find.byType(PaintedScreen), findsOneWidget);
    final x = r.txns.first;
    final row = find.byKey(ValueKey('baris:${x.id}'));
    final tall = t.getSize(row).height;
    x.deleted = true;
    await t.runAsync(() => r.upsert(x));
    await t.pump();
    await t.pump(const Duration(milliseconds: 90));
    expect(t.getSize(row).height, inExclusiveRange(0, tall));
    await settle(t);
    await t.pump();
    expect(row, findsNothing);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('gerakan dikurangi: semuanya langsung di tempat', (t) async {
    final r = await open(t, calm: true);
    await t.tap(tab('Rencana'));
    await t.pump();
    await t.pump();
    expect(t.getSize(tab('Rencana')).width, greaterThan(100));
    expect(find.text('Jadwal uang'), findsOneWidget);
    shell(t).go(0);
    await t.pump();
    final x = r.txns.first;
    x.deleted = true;
    await t.runAsync(() => r.upsert(x));
    await t.pump();
    expect(find.byKey(ValueKey(x.id)), findsNothing);
    await t.pump(const Duration(seconds: 5));
  });
}
