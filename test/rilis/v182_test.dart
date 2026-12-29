// Layar kunci mengikuti tema: lukisan, jam, Cipi, dan ketikan keyboard.
// SHOT_DIR=... menyimpan gambar layarnya.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/core/theme.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/outfit.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/screens/lock_screen.dart';
import 'package:catatku/ui/widgets/live_cover.dart';
import 'package:catatku/ui/widgets/lock_gate.dart';
import 'package:catatku/ui/widgets/mascot.dart';
import 'package:catatku/ui/widgets/pin_pad.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../fixtures/surfaces.dart' show loadAppFonts;

final _box = GlobalKey();
final _dir = Platform.environment['SHOT_DIR'];

Future<Repository> _repo([String palette = 'lukisan']) async {
  final r = Repository(null);
  await seedDefaults(r);
  r.settings
    ..onboarded = true
    ..palette = palette
    ..pin = '1234';
  return r;
}

Future<void> _pump(
  WidgetTester t,
  Repository r, [
  Size size = const Size(400, 900),
]) async {
  t.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(
    RepaintBoundary(
      key: _box,
      child: CatatkuApp(repo: r),
    ),
  );
  await t.pump(const Duration(seconds: 1));
}

Future<void> _type(WidgetTester t, List<LogicalKeyboardKey> keys) async {
  for (final k in keys) {
    await t.sendKeyEvent(k);
    await t.pump();
  }
}

Future<void> _shot(WidgetTester t, String name) async {
  if (_dir == null) return;
  for (final e in find.byType(Image).evaluate().toList()) {
    await t.runAsync(() => precacheImage((e.widget as Image).image, e));
  }
  await t.pump(const Duration(milliseconds: 50));
  await t.runAsync(() async {
    final b = _box.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final i = await b.toImage(pixelRatio: 1.5);
    final d = await i.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

Future<void> _done(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 5));
}

const _one = LogicalKeyboardKey.digit1, _two = LogicalKeyboardKey.digit2;
const _three = LogicalKeyboardKey.numpad3, _four = LogicalKeyboardKey.numpad4;

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });
  setUp(() => LiveCover.clock = () => DateTime(2026, 12, 29, 12, 5));
  tearDown(() => LiveCover.clock = DateTime.now);

  Mood mood(WidgetTester t) => t
      .widget<Mascot>(
        find.descendant(
          of: find.byType(LockScreen),
          matching: find.byType(Mascot),
        ),
      )
      .mood;

  testWidgets('PIN bisa diketik dari keyboard, juga setelah dikunci ulang', (
    t,
  ) async {
    await _pump(t, await _repo());
    await _type(t, [_one, _one, LogicalKeyboardKey.backspace, _two, _three]);
    expect(find.byType(LockScreen), findsOneWidget);
    await _type(t, [_four]);
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byType(LockScreen), findsNothing);

    // Dikunci saat pengguna sedang mengetik di sebuah isian.
    final field = TextEditingController();
    addTearDown(field.dispose);
    appNavigator.currentState!
        .push(
          MaterialPageRoute<void>(
            builder: (_) =>
                Scaffold(body: TextField(controller: field, autofocus: true)),
          ),
        )
        .ignore();
    await t.pump(const Duration(seconds: 1));
    t.state<LockGateState>(find.byType(LockGate)).lock();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(LockScreen), findsOneWidget);
    await _type(t, [_one, _two, _three, _four]);
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byType(LockScreen), findsNothing);
    expect(field.text, isEmpty);
    // Setelah terbuka, angka tidak lagi ditelan layar kunci.
    expect(await t.sendKeyEvent(_one), isFalse);
    await _done(t);
  });

  testWidgets('Cipi menanggapi PIN salah, jeda, dan PIN benar', (t) async {
    final r = await _repo();
    await _pump(t, r);
    expect(mood(t), Mood.wave);
    await _type(t, [_one]);
    expect(mood(t), Mood.happy);
    await _type(t, [_one, _one, _one]);
    await t.pump(const Duration(milliseconds: 500));
    expect(mood(t), Mood.think);
    expect(find.textContaining('PIN salah. Sisa 4 kali'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await _type(t, [_one, _one, _one, _one]);
    }
    expect(mood(t), Mood.sleep);
    expect(find.textContaining('Coba lagi dalam'), findsOneWidget);
    // Selama jeda, PIN benar dari keyboard pun tidak diterima.
    await _type(t, [_one, _two, _three, _four]);
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byType(LockScreen), findsOneWidget);
    expect(t.widget<PinPad>(find.byType(PinPad)).value, isEmpty);

    r.settings.extra
      ..remove('pinFails')
      ..remove('pinWait');
    await _type(t, [_one, _two, _three, _four]);
    expect(mood(t), Mood.celebrate);
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byType(LockScreen), findsNothing);
    await _done(t);
  });

  testWidgets('jam berjalan dan ulang tahun tidak terlihat', (t) async {
    final r = await _repo();
    r.settings.extra['cipi'] = null;
    await _pump(t, r);
    expect(find.text('12:05'), findsOneWidget);
    expect(find.text('Selamat siang'), findsOneWidget);
    LiveCover.clock = () => DateTime(2026, 12, 29, 18, 7);
    await t.pump(const Duration(seconds: 1));
    expect(find.text('18:07'), findsOneWidget);
    expect(find.text('Selamat sore'), findsOneWidget);
    final cover = find.descendant(
      of: find.byType(LockScreen),
      matching: find.byType(LiveCover),
    );
    expect(t.widget<LiveCover>(cover).birthday, isFalse);
    expect(
      t.widget<Mascot>(find.byType(Mascot).last).wear,
      isNot(contains(Wear.party)),
    );
    await _done(t);
  });

  for (final p in palettes) {
    testWidgets('semua angka terlihat tanpa menggulir: ${p.key}', (t) async {
      final r = await _repo(p.key);
      for (final (name, size) in const [
        ('desktop', Size(1920, 1017)),
        ('laptop', Size(1280, 680)),
        ('hp', Size(390, 844)),
        ('hp-kecil', Size(320, 568)),
        ('hp-miring', Size(844, 390)),
      ]) {
        if (!name.startsWith('hp')) {
          debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        }
        for (final theme in ['light', 'dark']) {
          r.settings.theme = theme;
          await _pump(t, r, size);
          expect(t.takeException(), isNull, reason: '$name $theme');
          final pad = t.getRect(find.byType(PinPad));
          expect(pad.top, greaterThanOrEqualTo(0), reason: name);
          expect(pad.bottom, lessThanOrEqualTo(size.height), reason: name);
          await _type(t, [_one, _two]);
          await t.pump(const Duration(milliseconds: 400));
          await _shot(t, '${p.key}-$name-$theme');
        }
        debugDefaultTargetPlatformOverride = null;
      }
      // Huruf besar: tidak ada yang meluap.
      t.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(t, r, const Size(360, 740));
      expect(t.takeException(), isNull);
      await _shot(t, '${p.key}-huruf-besar');
      await _done(t);
    });
  }
}
