// Fitur v1.78 paket 3: lukisan ikut jam dan tumbuh, suasana hari raya, dan
// baju Cipi.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/core/look.dart';
import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/game.dart';
import 'package:catatku/domain/outfit.dart';
import 'package:catatku/domain/season.dart';
import 'package:catatku/ui/sheets/cipi_sheet.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:catatku/ui/widgets/live_cover.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  r.settings.onboarded = true;
  await r.removeSamples();
  return r;
}

final _box = GlobalKey();

/// Menyimpan gambar layar bila SHOT_DIR diisi.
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
    await initializeDateFormatting('id');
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

  test('waktu dalam sehari', () {
    DayPart at(int h) => DayPart.of(DateTime(2026, 12, 28, h));
    expect([4, 5, 8, 9, 15, 16, 18, 19].map(at), [
      DayPart.night,
      DayPart.dawn,
      DayPart.dawn,
      DayPart.day,
      DayPart.day,
      DayPart.dusk,
      DayPart.dusk,
      DayPart.night,
    ]);
  });

  test('semua berkas lukisan ada', () {
    for (final b in Brightness.values) {
      for (final p in DayPart.values) {
        final f = colorsFor('lukisan', b).coverArtAt(p)!;
        expect(File(f).existsSync(), isTrue, reason: f);
      }
    }
    expect(
      colorsFor('emerald', Brightness.light).coverArtAt(DayPart.day),
      isNull,
    );
  });

  test('suasana hari raya', () {
    Season? on(int y, int m, int d, [DateTime? birth]) =>
        seasonOf(DateTime(y, m, d, 20), birth: birth);
    expect(on(2027, 2, 7), isNull);
    expect(on(2027, 2, 8), Season.ramadan);
    // Ucapan Lebaran tidak pernah mendahului penetapan.
    expect(on(2027, 3, 9), Season.ramadan);
    expect(on(2027, 3, 10), Season.lebaran);
    expect(on(2027, 3, 16), Season.lebaran);
    expect(on(2027, 3, 17), isNull);
    // Dua Ramadan di tahun yang sama.
    expect(on(2030, 1, 5), Season.ramadan);
    expect(on(2030, 12, 26), Season.ramadan);
    expect(on(2031, 1, 25), Season.lebaran);
    expect(on(2027, 8, 1), Season.agustus);
    final leap = DateTime(2000, 2, 29);
    expect(on(2028, 2, 29, leap), Season.birthday);
    expect(on(2029, 3, 1, leap), Season.birthday);
    expect(on(2027, 8, 5, DateTime(1990, 8, 5)), Season.birthday);
    // Tanggal lahir di masa depan atau tahun ini tidak dirayakan.
    expect(on(2027, 5, 5, DateTime(2027, 5, 5)), isNull);
  });

  test('lukisan hanya bertambah', () {
    expect(gardenStage(0), 0);
    expect(gardenStage(1), 1);
    expect(gardenStage(29), 4);
    expect(gardenStage(30), 5);
    expect(gardenStage(5000), gardenStages.length);
    Txn t(int day) => Txn(
      id: newId(),
      bookId: 'b',
      kind: TxKind.expense,
      amount: 1,
      accountId: 'a',
      occurredAt: DateTime(2026, 1, day, 9),
    );
    // Hari yang sama dihitung sekali, jeda panjang tidak mengurangi.
    expect(recordedDays([t(1), t(1), t(20)], free: [DateTime(2026, 1, 21)]), 3);
  });

  test('baju: satu per tempat, topi musiman tidak menimpa pilihan', () {
    final saved = {'head': 'caping', 'eyes': 'shades', 'neck': 'party'};
    expect(chosenWear(saved), {Wear.caping, Wear.shades});
    expect(chosenWear('rusak'), isEmpty);
    expect(wearToday(saved, Season.agustus), {Wear.caping, Wear.shades});
    expect(wearToday(null, Season.agustus), {Wear.headband});
    expect(wearToday(saved, Season.birthday), {Wear.shades, Wear.party});
    for (final w in Wear.values) {
      if (w.badge != null) {
        expect(badges.any((b) => b.id == w.badge), isTrue, reason: w.name);
      }
    }
  });

  testWidgets('lemari: yang terkunci tidak bisa dipakai', (t) async {
    final r = (await t.runAsync(_repo))!;
    r.settings.extra['badges'] = {'streak7': '2026-01-01'};
    t.view.physicalSize = const Size(400, 1000) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      RepaintBoundary(
        key: _box,
        child: AppScope(
          repo: r,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light),
            home: const Scaffold(
              body: SingleChildScrollView(child: WardrobeSheet()),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Syal'));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Mahkota'));
    await t.pump(const Duration(seconds: 1));
    expect(chosenWear(r.settings.extra['cipi']), {Wear.scarf});
    expect(find.textContaining('Terbuka dengan lencana'), findsOneWidget);
    await t.pump(const Duration(seconds: 10));
    await _shot(t, 'lemari');
    await t.tap(find.text('Syal'));
    await t.pump(const Duration(seconds: 10));
    expect(chosenWear(r.settings.extra['cipi']), isEmpty);
  });

  testWidgets('sampul Beranda di semua waktu dan musim', (t) async {
    final r = (await t.runAsync(_repo))!;
    addTearDown(() => LiveCover.clock = DateTime.now);
    addTearDown(t.view.reset);
    t.view.physicalSize = const Size(372, 900) * 2;
    t.view.devicePixelRatio = 2;
    var n = 0;
    Future<void> grow(int days) async {
      while (n < days) {
        await r.upsert(
          Txn(
            id: newId(),
            bookId: r.books.first.id,
            kind: TxKind.expense,
            amount: 1,
            accountId: r.accounts.first.id,
            occurredAt: DateTime(2024, 1, 1 + n++, 9),
          ),
        );
      }
    }

    for (final (i, (b, cases)) in [
      (
        Brightness.light,
        [
          (1, DateTime(2026, 12, 28, 6)),
          (7, DateTime(2026, 12, 28, 12)),
          (30, DateTime(2027, 2, 20, 17)),
          (400, DateTime(2027, 3, 12, 21)),
        ],
      ),
      (
        Brightness.dark,
        [
          (400, DateTime(2026, 12, 28, 6)),
          (400, DateTime(2027, 8, 17, 12)),
          (400, DateTime(2027, 2, 20, 17)),
          (400, DateTime(2027, 3, 12, 21)),
        ],
      ),
      (Brightness.light, [(400, DateTime(2027, 8, 17, 12))]),
    ].indexed) {
      for (final (j, (days, at)) in cases.indexed) {
        await t.runAsync(() => grow(days));
        LiveCover.clock = () => at;
        await t.pumpWidget(
          RepaintBoundary(
            key: _box,
            child: AppScope(
              repo: r,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                themeAnimationDuration: Duration.zero,
                theme: buildTheme(b, palette: 'lukisan'),
                home: Scaffold(
                  body: SingleChildScrollView(
                    child: HeroCard(
                      key: ValueKey('$i$j'),
                      compact: true,
                      large: true,
                      label: 'Boleh belanja hari ini',
                      amount: 125000,
                      progress: .4,
                      progressLabel: 'Terpakai Rp 50.000 dari jatah Rp 175.000',
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final img = _cover(t);
        await t.runAsync(
          () => precacheImage(img.image, t.element(find.byWidget(img))),
        );
        await t.pump(const Duration(seconds: 2));
        expect(t.takeException(), isNull);
        await _shot(t, 'sampul$i$j');
      }
    }
  });
}

Image _cover(WidgetTester t) => t.widget<Image>(find.byType(Image).first);
