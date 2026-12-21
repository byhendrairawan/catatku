import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/shell.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    Future<void> load(String family, List<String> files) async {
      final l = FontLoader(family);
      for (final f in files) {
        l.addFont(
          Future.value(
            ByteData.sublistView(File('assets/fonts/$f').readAsBytesSync()),
          ),
        );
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
  final scales = (Platform.environment['SCALES'] ?? '1.0')
      .split(',')
      .map(double.parse);
  final tabs = (Platform.environment['TABS'] ?? '0').split(',').map(int.parse);
  for (final scale in scales) {
    for (final tab in tabs) {
      testWidgets('shot $scale $tab', (t) async {
        t.view.physicalSize = const Size(390, 844);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.view.reset);
        final r = (await t.runAsync(
          () => Repository.open(
            () => newDatabaseFactoryMemory().openDatabase('t.db'),
          ),
        ))!;
        r.settings.extra['onboarded'] = true;
        r.settings.theme = Platform.environment['THEME'] ?? 'light';
        await t.pumpWidget(CatatkuApp(repo: r));
        await t.pump(const Duration(seconds: 2));
        t.state<ShellState>(find.byType(Shell)).go(tab);
        await t.pump(const Duration(seconds: 2));
        await t.pump(const Duration(seconds: 2));
        final ro = t.renderObject<RenderRepaintBoundary>(
          find.byType(RepaintBoundary).first,
        );
        await t.runAsync(() async {
          final img = await ro.toImage(pixelRatio: 1);
          final png = await img.toByteData(format: ui.ImageByteFormat.png);
          File('/tmp/shots/s${scale}_t$tab.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        });
        t.takeException();
      });
    }
  }
}
