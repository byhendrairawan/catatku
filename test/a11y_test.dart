import 'dart:io';

import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/shell.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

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

    await load('PlusJakartaSans', [
      for (final w in [400, 500, 600, 700, 800]) 'PlusJakartaSans-$w.ttf',
    ]);
    for (final f in ['Regular', 'Bold', 'Fill', 'Duotone']) {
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

  for (final scale in [1.3, 1.6]) {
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
}
