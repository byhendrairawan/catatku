import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/screens/accounts_screen.dart';
import 'package:catatku/ui/screens/settings_screen.dart';
import 'package:catatku/ui/screens/stats_screen.dart';
import 'package:catatku/ui/shell.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' hide Finder;

import '../fixtures/surfaces.dart';

/// Menu samping aplikasi Windows dan Linux, dan tab yang tetap hidup.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  const desktop = TargetPlatformVariant({
    TargetPlatform.windows,
    TargetPlatform.linux,
  });
  const linux = TargetPlatformVariant({TargetPlatform.linux});

  Future<Repository> open(
    WidgetTester t,
    Size size, {
    double text = 1,
    String? name,
  }) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final r = (await t.runAsync(() async {
      final r = await Repository.open(
        () => newDatabaseFactoryMemory().openDatabase('v167.db'),
      );
      if (name != null) await r.upsert(UserProfile(name: name));
      return r;
    }))!;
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
  Future<void> settle(WidgetTester t) => t.pump(const Duration(seconds: 5));

  const names = ['Beranda', 'Statistik', 'Rencana', 'Dompet', 'Pengaturan'];

  testWidgets('menu penuh: semua nama tab terlihat dan bisa dibuka', (t) async {
    await open(t, const Size(1280, 720), name: 'Hendra');
    expect(find.text('Hendra'), findsOneWidget);
    for (final name in [...names.skip(1), names.first]) {
      await t.tap(tab(name));
      await t.pump(const Duration(seconds: 1));
      for (final n in names) {
        expect(selected(t, n), n == name, reason: '$n saat $name dibuka');
        expect(
          find.descendant(of: tab(n), matching: find.text(n)),
          findsOneWidget,
        );
        expect(t.getRect(tab(n)).right, lessThanOrEqualTo(212));
      }
    }
    await t.tap(find.bySemanticsLabel('Catat transaksi'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.widgetWithText(FilledButton, 'Simpan'), findsOneWidget);
    await settle(t);
  }, variant: desktop);

  // Jendela sempit, pendek, huruf besar, dan nama yang sangat panjang.
  for (final (size, text) in const [
    (Size(1180, 500), 1.6),
    (Size(900, 640), 1.0),
    (Size(720, 380), 1.6),
    (Size(600, 700), 1.0),
  ]) {
    testWidgets('muat di jendela $size, huruf $text', (t) async {
      await open(t, size, text: text, name: 'Raden Mas ${'Panjang ' * 12}');
      for (final name in names) {
        if (tab(name).evaluate().isEmpty) continue; // kapsul bawah: 4 tab
        await t.ensureVisible(tab(name));
        await t.pump();
        await t.tap(tab(name));
        await t.pump(const Duration(seconds: 1));
        expect(selected(t, name), isTrue, reason: name);
      }
      expect(t.takeException(), isNull);
      await settle(t);
    }, variant: linux);
  }

  testWidgets('tab yang ditinggalkan tetap hidup, diam, dan tanpa fokus', (
    t,
  ) async {
    await open(t, const Size(1280, 720));
    await t.tap(tab('Pengaturan'));
    await t.pump(const Duration(seconds: 1));
    final search = find.byType(TextField);
    await t.enterText(search, 'tema');
    await t.pump();
    final before = t.state(find.byType(SettingsScreen));

    await t.tap(tab('Statistik'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(find.byType(SettingsScreen), findsNothing);
    final hidden = find.byType(SettingsScreen, skipOffstage: false);
    expect(t.state(hidden), same(before));
    expect(TickerMode.valuesOf(t.element(hidden)).enabled, isFalse);

    // Kolom cari yang tersembunyi tidak menelan pintasan keyboard.
    await t.sendKeyEvent(LogicalKeyboardKey.digit4);
    await t.pump(const Duration(seconds: 1));
    expect(selected(t, 'Dompet'), isTrue);
    await t.sendKeyEvent(LogicalKeyboardKey.digit5);
    await t.pump(const Duration(seconds: 1));
    expect(t.widget<TextField>(search).controller?.text ?? 'tema', 'tema');
    expect(t.state(find.byType(SettingsScreen)), same(before));
    await settle(t);
  }, variant: desktop);

  testWidgets('perubahan data disusul saat tab dibuka lagi', (t) async {
    final r = await open(t, const Size(1280, 720));
    await t.tap(tab('Dompet'));
    await t.pump(const Duration(seconds: 1));
    await t.tap(tab('Beranda'));
    await t.pump(const Duration(seconds: 1));
    await t.runAsync(
      () => r.upsert(Account(id: 'baru', name: 'Celengan Ayam')),
    );
    await t.pump(const Duration(seconds: 1));
    final hidden = find.byType(AccountsScreen, skipOffstage: false);
    expect(
      find.descendant(
        of: hidden,
        matching: find.text('Celengan Ayam', skipOffstage: false),
      ),
      findsNothing,
    );
    await t.tap(tab('Dompet'));
    await t.pump(const Duration(seconds: 1));
    expect(
      find.descendant(
        of: find.byType(AccountsScreen),
        matching: find.text('Celengan Ayam', skipOffstage: false),
      ),
      findsWidgets,
    );
    await settle(t);
  }, variant: linux);

  testWidgets('jendela diubah ukurannya saat tab tersembunyi', (t) async {
    await open(t, const Size(1280, 720));
    await t.tap(tab('Statistik'));
    await t.pump(const Duration(seconds: 1));
    await t.tap(tab('Beranda'));
    await t.pump(const Duration(seconds: 1));
    t.view.physicalSize = const Size(900, 700);
    await t.pump(const Duration(seconds: 1));
    await t.tap(tab('Statistik'));
    await t.pump(const Duration(seconds: 1));
    expect(t.getSize(find.byType(StatsScreen)), const Size(900 - 84, 700));
    await settle(t);
  }, variant: linux);

  testWidgets('tanpa animasi: pindah tab langsung selesai', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(t, const Size(1280, 720));
    await t.tap(tab('Rencana'));
    await t.pump();
    await t.pump();
    final fade = t.widget<FadeTransition>(
      find
          .ancestor(
            of: find.byType(AppScope).last,
            matching: find.byType(FadeTransition),
          )
          .first,
    );
    expect(fade.opacity.value, 1);
    await settle(t);
  }, variant: linux);

  testWidgets('nama tab terbaca sepanjang lubang bergeser', (t) async {
    await open(t, const Size(1280, 720));
    Color ink(String name) => t
        .widget<Text>(find.descendant(of: tab(name), matching: find.text(name)))
        .style!
        .color!;
    final closed = ink('Pengaturan'), picked = ink('Beranda');
    await t.tap(tab('Pengaturan'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 130));
    // Lubang sudah lewat: Beranda kembali berwarna terang.
    expect(ink('Beranda'), closed);
    await t.pump(const Duration(seconds: 1));
    expect(ink('Pengaturan'), picked);
    await settle(t);
  }, variant: linux);

  testWidgets('tablet tetap memakai kapsul tegak', (t) async {
    await open(t, const Size(1280, 800));
    expect(t.getRect(tab('Beranda')).right, lessThan(112));
    expect(find.bySemanticsLabel('Profil saya'), findsNothing);
    await settle(t);
  });

  test('tulisan menu terbaca di semua tema', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return (x > y ? x + .05 : y + .05) / (x > y ? y + .05 : x + .05);
    }

    for (final p in palettes) {
      for (final (b, amoled) in [
        (Brightness.light, false),
        (Brightness.dark, false),
        (Brightness.dark, true),
      ]) {
        final menu = sideMenuColors(p.key, b, amoled: amoled);
        final why = '${p.key} $b $amoled';
        expect(
          contrast(sideMenuInk(menu), menu.surface),
          greaterThan(4.5),
          reason: why,
        );
        expect(
          contrast(menu.onBrand, menu.brand),
          greaterThan(4.5),
          reason: why,
        );
      }
    }
  });
}
