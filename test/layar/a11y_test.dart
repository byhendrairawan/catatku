import 'dart:io';

import 'package:catatku/core/theme.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/screens/history_screen.dart';
import 'package:catatku/ui/sheets/txn_editor.dart';
import 'package:catatku/ui/shell.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' hide Finder;

import '../fixtures/surfaces.dart';
import '../fixtures/worst_case.dart';

Future<Repository> _repo() =>
    Repository.open(() => newDatabaseFactoryMemory().openDatabase('t.db'));

/// Aksesibilitas: label untuk pembaca layar, kontras teks, dan huruf besar.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    Future<void> load(String family, List<String> files) async {
      final l = FontLoader(family);
      for (final f in files) {
        final b = File('assets/fonts/$f').readAsBytesSync();
        l.addFont(Future.value(ByteData.sublistView(b)));
      }
      await l.load();
    }

    await load('Figtree', [
      for (final w in [400, 500, 600, 700]) 'Figtree-$w.ttf',
    ]);
    for (final f in ['Regular', 'Bold', 'Fill']) {
      await load('Phosphor$f', ['Phosphor$f.ttf']);
    }
  });

  Future<Repository> open(
    WidgetTester t, {
    double scale = 1,
    String theme = 'light',
  }) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final r = (await t.runAsync(_repo))!;
    r.settings.extra['onboarded'] = true;
    r.settings.theme = theme;
    await t.pumpWidget(CatatkuApp(repo: r));
    await t.pump(const Duration(seconds: 2));
    return r;
  }

  for (final theme in ['light', 'dark']) {
    testWidgets('semua tombol berlabel ($theme)', (t) async {
      final h = t.ensureSemantics();
      await open(t, theme: theme);
      for (final tab in [0, 1, 2, 3, 4]) {
        t.state<ShellState>(find.byType(Shell)).go(tab);
        await t.pump(const Duration(seconds: 2));
        await expectLater(
          t,
          meetsGuideline(labeledTapTargetGuideline),
          reason: 'tab $tab',
        );
        await expectLater(
          t,
          meetsGuideline(androidTapTargetGuideline),
          reason: 'tab $tab',
        );
      }
      await t.pump(const Duration(seconds: 5));
      h.dispose();
    });
  }

  for (final scale in [1.3, 1.6, 2.0]) {
    testWidgets('huruf sistem ${(scale * 100).round()}%', (t) async {
      final errors = <String>[];
      final old = FlutterError.onError;
      FlutterError.onError = (d) {
        final w = RegExp(r'lib/[\w/]+\.dart:\d+').firstMatch('$d')?[0];
        errors.add('${d.exceptionAsString().split('\n').first} $w');
        if (Platform.environment['A11Y_DEBUG'] != null) debugPrint('$d');
      };
      addTearDown(() => FlutterError.onError = old);
      await open(t, scale: scale);
      for (final tab in [0, 1, 2, 3, 4]) {
        t.state<ShellState>(find.byType(Shell)).go(tab);
        await t.pump(const Duration(seconds: 2));
        await t.pump(const Duration(seconds: 2));
      }
      FlutterError.onError = old;
      expect(errors.toSet().toList(), isEmpty);
    });
  }

  testWidgets('semua lembar berlabel dan mudah disentuh', (t) async {
    final h = t.ensureSemantics();
    final r = await open(t);
    await t.runAsync(() => applyFixture(r, FixtureState.demo));
    await t.pump(const Duration(seconds: 2));
    final shell = find.byType(Shell, skipOffstage: false);
    final bad = <String>[];
    for (final e in surfaces.entries) {
      if (!surfaceReady(e.key, r)) continue;
      e.value(t.element(shell), r).ignore();
      await t.pump(const Duration(milliseconds: 700));
      await t.pump(const Duration(milliseconds: 700));
      for (final g in [labeledTapTargetGuideline, androidTapTargetGuideline]) {
        final x = await g.evaluate(t);
        if (!x.passed) bad.add('${e.key}: ${x.reason}');
      }
      Navigator.of(
        t.element(shell),
        rootNavigator: true,
      ).popUntil((r) => r.isFirst);
      await t.pump(const Duration(milliseconds: 700));
      await t.pump(const Duration(milliseconds: 700));
    }
    await t.pump(const Duration(seconds: 6));
    expect(bad, isEmpty);
    h.dispose();
  });

  testWidgets('pintasan keyboard membuka yang dijanjikan', (t) async {
    await open(t);
    Future<void> press(
      LogicalKeyboardKey k,
      Finder want, {
      bool ctrl = false,
    }) async {
      if (ctrl) await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await t.sendKeyEvent(k);
      if (ctrl) await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      expect(want, findsOneWidget, reason: k.keyLabel);
      Navigator.of(
        t.element(find.byType(Shell, skipOffstage: false)),
        rootNavigator: true,
      ).popUntil((r) => r.isFirst);
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
    }

    await press(LogicalKeyboardKey.f1, find.text('Pintasan keyboard'));
    await press(LogicalKeyboardKey.slash, find.byType(HistoryScreen));
    await press(
      LogicalKeyboardKey.keyF,
      find.byType(HistoryScreen),
      ctrl: true,
    );
    await press(LogicalKeyboardKey.keyN, find.byType(TxnEditor), ctrl: true);
    await t.pump(const Duration(seconds: 6));
  });

  test('warna teks tiap tema terbaca di semua alasnya', () {
    double ratio(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
    }

    final bad = <String>[];
    for (final p in palettes) {
      for (final c in [p.light, p.dark]) {
        for (final (name, text) in [
          ('ink', c.ink),
          ('mute', c.mute),
          ('faint', c.faint),
          ('brand', c.brand),
          ('expense', c.expense),
          ('spend', c.spend),
          ('income', c.income),
          ('gold', c.gold),
        ]) {
          for (final back in [c.bg, c.surface, c.soft]) {
            final v = ratio(text, back);
            if (v < 4.5) {
              bad.add('${p.key} ${c.dark ? 'gelap' : 'terang'} $name: $v');
            }
          }
        }
      }
    }
    expect(bad, isEmpty);
  });
}
