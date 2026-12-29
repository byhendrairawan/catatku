// Fitur v1.78: hari tidak belanja, pengingat pintar, foto impian, 52 minggu.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/game.dart';
import 'package:catatku/domain/reminders.dart';
import 'package:catatku/domain/week_save.dart';
import 'package:catatku/platform/notify.dart';
import 'package:catatku/platform/profile_photo.dart';
import 'package:catatku/ui/sheets/game.dart';
import 'package:catatku/ui/sheets/goal_extras.dart';
import 'package:catatku/ui/sheets/goal_sheets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

Txn _t(DateTime at) => Txn(
  id: newId(),
  bookId: 'b',
  kind: TxKind.expense,
  amount: 1000,
  accountId: 'a',
  occurredAt: at,
);

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  r.settings.onboarded = true;
  await r.removeSamples();
  return r;
}

/// Foto contoh: langit, gunung, dan matahari.
Uint8List _picture(int w, int h) {
  final p = img.Image(width: w, height: h);
  for (final x in p) {
    final hill = h * .55 + (x.x - w * .4).abs() * .6;
    final sun =
        (x.x - w * .75) * (x.x - w * .75) + (x.y - h * .25) * (x.y - h * .25) <
        h * h * .012;
    sun
        ? x.setRgb(255, 214, 90)
        : x.y > hill
        ? x.setRgb(34, 110 - (x.y - hill) ~/ 12, 84)
        : x.setRgb(120, 180, 230);
  }
  return img.encodeJpg(p);
}

final _box = GlobalKey();
Future<void> _show(WidgetTester t, Repository r, Widget child) async {
  t.view.physicalSize = const Size(400, 860) * 2;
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
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
  await t.pump(const Duration(seconds: 2));
}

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

  group('rangkaian', () {
    final now = DateTime(2026, 12, 20, 15);
    DateTime d(int day) => DateTime(2026, 12, day, 9);

    test('hari tidak belanja menjaga rangkaian', () {
      final t = [_t(d(17)), _t(d(18)), _t(d(20))];
      expect(recordStreak(t, now).current, 1);
      final s = recordStreak(t, now, free: [d(19)]);
      expect(s.current, 4);
      expect(s.today, isTrue);
    });

    test('jatah libur didapat tiap 7 hari dan habis dipakai', () {
      // Tanggal 5 sampai 11 mencatat (7 hari), 12 terlewat, lanjut 13.
      final t = [
        for (var i = 5; i <= 11; i++) _t(d(i)),
        for (var i = 13; i <= 20; i++) _t(d(i)),
      ];
      final s = recordStreak(t, now);
      expect(s.current, 15);
      // Satu terpakai, satu didapat lagi di hari ke-14.
      expect(s.rest, 1);
      // Dua hari terlewat dengan satu jatah: mulai lagi.
      final two = [
        for (var i = 5; i <= 11; i++) _t(d(i)),
        for (var i = 14; i <= 20; i++) _t(d(i)),
      ];
      expect(recordStreak(two, now).current, 7);
      expect(recordStreak(two, now).best, 7);
    });

    test('jatah tersimpan paling banyak dua', () {
      final t = [
        for (var i = 0; i < 40; i++) _t(DateTime(2026, 12, 20 - i, 9)),
      ];
      expect(recordStreak(t, now).rest, maxRest);
    });

    test('hari terlewat sampai kemarin memakai jatah, hari ini belum', () {
      final t = [for (var i = 12; i <= 18; i++) _t(d(i))];
      final s = recordStreak(t, now);
      expect((s.current, s.today, s.rest), (7, false, 0));
    });

    test('tanda hari depan tidak dihitung', () {
      expect(recordStreak(const [], now, free: [d(25)]).current, 0);
    });
  });

  group('pengingat', () {
    List<PlannedReminder> plan({
      bool done = false,
      int streak = 0,
      List<Goal> goals = const [],
      bool daily = true,
    }) => planReminders(
      settings: Settings()..remindDaily = daily,
      rules: const [],
      debts: const [],
      goals: goals,
      recordedToday: done,
      streak: streak,
      money: (v) => 'Rp$v',
      now: DateTime(2026, 12, 28, 10),
    );

    test('hari yang sudah dicatat dilewati', () {
      expect(plan().first.at, DateTime(2026, 12, 28, 20));
      expect(plan(done: true).first.at, DateTime(2026, 12, 29, 20));
      expect(plan(done: true), hasLength(remindDays));
    });

    test('rangkaian hanya disebut di pengingat terdekat', () {
      final p = plan(streak: 12);
      expect(p.first.title, 'Rangkaianmu sudah 12 hari');
      expect(p.skip(1).every((x) => !x.title.contains('12')), isTrue);
    });

    test('tombol Tidak belanja membawa tanggalnya', () {
      final p = plan().first;
      final tag = NoticeAction.free.tag(p.key);
      final (a, key) = NoticeAction.read(tag);
      expect(a, NoticeAction.free);
      expect(keyDay(key), DateTime(2026, 12, 28));
      final acts = Notifier.detailsOf(p).android!.actions!;
      expect(acts.single.title, 'Tidak belanja');
    });

    test('nabung 52 minggu diingatkan di minggu berikutnya', () {
      final g = Goal(id: 'g', name: 'Mudik', target: 13780000);
      WeekPlan(step: 10000, start: DateTime(2026, 12, 23), done: {0}).saveTo(g);
      final p = plan(daily: false, goals: [g]).single;
      expect(p.at, DateTime(2026, 12, 30, 9));
      expect(p.title, 'Mudik: minggu ke-2');
      expect(p.body, contains('Rp20000'));
    });
  });

  group('52 minggu', () {
    WeekPlan w(WeekShape s) =>
        WeekPlan(step: 10000, start: DateTime(2027, 1, 4), shape: s);

    test('jumlah dan totalnya', () {
      expect(w(WeekShape.up).total, 13780000);
      expect(w(WeekShape.down).total, 13780000);
      expect(w(WeekShape.down).amountOf(0), 520000);
      expect(w(WeekShape.flat).total, 520000);
      expect(w(WeekShape.up).weekAt(DateTime(2027, 1, 3)), -1);
      expect(w(WeekShape.up).weekAt(DateTime(2027, 1, 11)), 1);
    });

    test('mengisi dan mengosongkan kotak mengikuti setorannya', () {
      final g = Goal(id: 'g', name: 'x', target: 13780000);
      w(WeekShape.up).saveTo(g);
      expect(toggleWeek(g, 2, DateTime(2027, 1, 20), accountId: 'a'), isTrue);
      expect((g.saved, g.deposits.single.accountId), (30000, 'a'));
      final back = Goal.fromJson(g.toJson());
      expect(WeekPlan.of(back)!.done, {2});
      expect(toggleWeek(back, 2, DateTime(2027, 1, 20)), isTrue);
      expect(back.saved, 0);
      expect(back.deposits, isEmpty);
      // Uangnya sudah ditarik: kotaknya tidak bisa dikosongkan.
      toggleWeek(g, 5, DateTime(2027, 1, 20));
      g.saved = 0;
      expect(toggleWeek(g, 5, DateTime(2027, 1, 20)), isFalse);
      expect(WeekPlan.of(g)!.done, {2, 5});
    });

    test('isi rusak tidak membuat galat', () {
      final g = Goal(id: 'g', name: 'x', target: 1, extra: {'weeks': 'apa'});
      expect(WeekPlan.of(g), isNull);
      expect(toggleWeek(g, 0, DateTime(2027)), isFalse);
    });
  });

  test('tanda hari sama di dua perangkat menjadi satu baris', () async {
    final a = FreeDay(day: DateTime(2026, 12, 28, 7));
    expect(a.id, FreeDay(day: DateTime(2026, 12, 28, 23)).id);
    final r = await _repo();
    await r.setFreeDay(DateTime(2026, 12, 28, 7), true);
    expect(r.freeDays, {DateTime(2026, 12, 28)});
    await r.setFreeDay(DateTime(2026, 12, 28), false);
    expect(r.freeDays, isEmpty);
    await r.setFreeDay(DateTime(2026, 12, 28), true);
    expect(r.freeDays, hasLength(1));
    final back = entityFromJson(tFreeDays, a.toJson()) as FreeDay;
    expect((back.id, back.day), (a.id, a.day));
  });

  testWidgets('foto impian dikecilkan 4:3 dan muat sinkron', (t) async {
    await t.runAsync(() async {
      for (final (w, h) in [(1600, 900), (700, 1500), (200, 100)]) {
        final jpg = await shrinkPhoto(
          _picture(w, h),
          width: dreamWidth,
          height: dreamHeight,
          top: .5,
        );
        final d = img.decodeJpg(jpg)!;
        expect((d.width, d.height), (dreamWidth, dreamHeight));
        expect(jpg.length, lessThanOrEqualTo(UserProfile.maxPhoto));
      }
    });
  });

  testWidgets('tombol tidak belanja menandai dan bisa dibatalkan', (t) async {
    final r = (await t.runAsync(_repo))!;
    await _show(t, r, const AchievementsView());
    expect(find.text('Mulai rangkaianmu'), findsOneWidget);
    await _shot(t, 'bebas-sebelum');
    await t.tap(find.text('Hari ini tidak belanja'));
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('1 hari berturut-turut'), findsOneWidget);
    await _shot(t, 'bebas-sesudah');
    await t.tap(find.text('Batalkan').first);
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump();
    expect(r.freeDays, isEmpty);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('foto impian dan papan 52 minggu tampil', (t) async {
    final r = (await t.runAsync(_repo))!;
    final photo = (await t.runAsync(
      () => shrinkPhoto(
        _picture(1200, 900),
        width: dreamWidth,
        height: dreamHeight,
      ),
    ))!;
    final now = DateTime.now();
    final g = Goal(id: 'g52', name: 'Mudik ke Toraja', target: 13780000);
    WeekPlan(
      step: 10000,
      start: DateTime(now.year, now.month, now.day - 30),
      done: {0, 1},
    ).saveTo(g);
    g.saved = 30000;
    await t.runAsync(() async {
      await r.upsertAll([
        g,
        for (final (i, s) in [1, 5, 9, 10].indexed)
          Goal(
            id: 'p$i',
            name: 'Liburan gunung',
            target: 10000000,
            saved: s * 1000000,
            sort: i,
          ),
      ]);
      for (var i = 0; i < 4; i++) {
        await r.setGoalPhoto('p$i', photo);
      }
    });
    Future<void> decode() async {
      for (final e in find.byType(Image).evaluate()) {
        await t.runAsync(() => precacheImage((e.widget as Image).image, e));
      }
      await t.pump(const Duration(seconds: 1));
    }

    await _show(t, r, const GoalGrid());
    await decode();
    expect(find.byType(DreamPhoto), findsNWidgets(4));
    await _shot(t, 'target-daftar');
    await _show(t, r, const GoalDetail('p1'));
    await decode();
    expect(find.text('50%'), findsOneWidget);
    await _shot(t, 'target-foto');
    await _show(t, r, const GoalDetail('g52'));
    expect(find.text('Papan 52 minggu'), findsOneWidget);
    await t.tap(find.text('3').first);
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(seconds: 1));
    expect((r.byId(tGoals, 'g52')! as Goal).saved, 60000);
    await _shot(t, 'papan');
    await _show(t, r, const WeekSaveSetup());
    expect(find.textContaining('13.780.000'), findsOneWidget);
    await _shot(t, 'papan-baru');
  });
}
