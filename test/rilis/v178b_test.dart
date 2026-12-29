// Fitur v1.78 paket 2: jam kerja, celengan receh, surat, worth it, kenangan,
// dan cerita mingguan.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/reflect.dart';
import 'package:catatku/ui/sheets/goal_sheets.dart';
import 'package:catatku/ui/sheets/story_sheet.dart';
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

Future<Txn> _add(
  Repository r,
  DateTime at,
  int amount, {
  TxKind kind = TxKind.expense,
  String? cat,
  String memo = '',
}) async {
  final t = Txn(
    id: newId(),
    bookId: r.books.first.id,
    kind: kind,
    amount: amount,
    accountId: r.accounts.first.id,
    categoryId: cat == null
        ? null
        : r.categories.firstWhere((c) => c.name == cat).id,
    memo: memo,
    occurredAt: at,
  );
  await r.upsert(t);
  return t;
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

  final now = DateTime(2026, 12, 27, 15); // Minggu
  DateTime d(int day, [int month = 12]) => DateTime(2026, month, day, 9);

  test('harga dalam jam kerja', () async {
    expect(workText(1000, 0), isNull);
    expect(workText(1000, 4400000), isNull);
    // 4,4 juta sebulan = 25 ribu sejam.
    expect(workText(75000, 4400000), '3 jam kerja');
    expect(workText(37500, 4400000), '1,5 jam kerja');
    expect(workText(400000, 4400000), '2 hari kerja');
    expect(workText(6600000, 4400000), '1,5 bulan kerja');
    final r = await _repo();
    expect(workPrice(r, 75000, now), isNull);
    for (final (m, v) in [(9, 4000000), (10, 4400000), (11, 9000000)]) {
      await _add(r, d(25, m), v, kind: TxKind.income);
    }
    // Bulan dengan THR tidak menggeser patokannya, bulan berjalan tidak ikut.
    await _add(r, d(25), 100, kind: TxKind.income);
    expect(workIncome(r, now), 4400000);
    expect(workPrice(r, 75000, now), '3 jam kerja');
    r.settings.extra['work_price'] = false;
    expect(workPrice(r, 75000, now), isNull);
  });

  test('receh dibulatkan ke kelipatan', () async {
    final r = await _repo();
    final j = CoinJar(to: 5000, since: d(20));
    expect(j.coinOf(18500), 1500);
    expect(j.coinOf(20000), 0);
    await _add(r, d(19), 18500);
    await _add(r, d(20), 18500);
    await _add(r, d(21), 21000);
    await _add(r, d(21), 1, kind: TxKind.income);
    expect(j.waiting(r), 5500);
    j.taken = 5500;
    expect(j.waiting(r), 0);
    final g = Goal(id: 'g', name: 'G', target: 10);
    j.saveTo(g);
    final back = CoinJar.of(Goal.fromJson(g.toJson()))!;
    expect((back.to, back.since, back.taken), (5000, dayOf(d(20)), 5500));
  });

  test('worth it menanyakan belanja besar yang bukan kebutuhan', () async {
    final r = await _repo();
    await _add(r, d(20), 900000, cat: 'Tagihan');
    await _add(r, d(26), 800000, memo: 'Terlalu baru');
    await _add(r, d(1), 800000, memo: 'Terlalu lama');
    await _add(r, d(20), 50000, memo: 'Kecil');
    expect(askWorth(r, now), isNull);
    final t = await _add(r, d(20), 300000, memo: 'Sepatu');
    expect(askWorth(r, now)?.id, t.id);
    t.extra['worth'] = Worth.no.id;
    await r.upsert(t);
    expect(askWorth(r, now), isNull);
    expect(worthSum(r, DateRange(d(1), d(27))), (yes: 0, no: 300000));
  });

  test('kenangan tahun lalu, yang disesali tidak muncul', () async {
    final r = await _repo();
    await _add(r, DateTime(2026, 6, 27, 9), 50000, memo: 'Enam bulan');
    expect(memoryOf(r, now)?.when, '6 bulan lalu');
    final t = await _add(r, DateTime(2025, 12, 27, 9), 9000, memo: 'Bakso');
    expect(memoryOf(r, now)?.txn.memo, 'Bakso');
    expect(memoryOf(r, now)?.when, 'Setahun lalu');
    t.extra['worth'] = Worth.no.id;
    await r.upsert(t);
    expect(memoryOf(r, now)?.when, '6 bulan lalu');
  });

  test('cerita mingguan', () async {
    final r = await _repo();
    expect(weekStory(r, 0, now).ready, isFalse);
    await _add(r, d(15), 200000);
    await _add(r, d(21), 40000, cat: 'Makanan', memo: 'Soto');
    await _add(r, d(22), 60000, cat: 'Makanan', memo: 'Pizza');
    await _add(r, d(25), 5000000, kind: TxKind.income);
    final x = weekStory(r, 0, now);
    expect(x.ready, isTrue);
    expect(x.spent, 100000);
    expect(x.before, 200000);
    expect(x.income, 5000000);
    expect(x.days, 3);
    expect(x.free, 4); // Rabu sampai Sabtu; hari ini belum selesai.
    expect(x.biggest?.memo, 'Pizza');
    expect(x.topAmount, 100000);
    expect(x.daily, [40000, 60000, 0, 0, 0, 0, 0]);
    expect(weekHeadline(x), 'Belanjamu turun 50% dari minggu sebelumnya');
    expect(storySeason(now), 0);
    expect(storySeason(d(28)), -1);
    expect(storySeason(d(23)), isNull);
  });

  testWidgets('receh dipindahkan, surat terbuka saat tercapai', (t) async {
    final r = (await t.runAsync(_repo))!;
    final today = DateTime.now();
    final g = Goal(
      id: 'g',
      name: 'Kamera',
      target: 100000,
      saved: 98000,
      extra: {'surat': 'Kamu hebat.'},
    );
    CoinJar(to: 5000, since: dayOf(today)).saveTo(g);
    await t.runAsync(() => r.upsert(g));
    await t.runAsync(() => _add(r, today, 18500, memo: 'Kopi'));
    await t.runAsync(() => _add(r, today, 19000, memo: 'Roti'));
    await _show(t, r, const GoalDetail('g'));
    expect(find.text('Kamu hebat.'), findsNothing);
    expect(find.textContaining('tersegel'), findsOneWidget);
    await _shot(t, 'receh');
    await t.tap(find.text('Masukkan ke target'));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await t.pump(const Duration(seconds: 10));
    final n = r.goals.firstWhere((x) => x.id == 'g');
    expect(n.saved, 100500);
    expect(n.deposits.last.amount, 2500);
    expect(CoinJar.of(n)!.waiting(r), 0);
    await t.pump(const Duration(seconds: 10));
    await _show(t, r, const GoalDetail('g'));
    expect(find.text('Kamu hebat.'), findsOneWidget);
    await _shot(t, 'surat');
  });

  testWidgets('ajakan di Beranda', (t) async {
    final r = (await t.runAsync(_repo))!;
    late Txn shoe;
    await t.runAsync(() async {
      shoe = await _add(r, d(20), 650000, memo: 'Sepatu lari');
      await _add(r, DateTime(2025, 12, 27, 9), 85000, memo: 'Kopi di Bromo');
      await _add(r, d(21), 40000, cat: 'Makanan', memo: 'Soto');
      await _add(r, d(23), 60000, cat: 'Makanan', memo: 'Pizza');
      await _add(r, d(24), 25000, cat: 'Transportasi', memo: 'Ojek');
    });
    await _show(
      t,
      r,
      Builder(
        builder: (c) => Column(
          spacing: 12,
          children: [
            ?worthBanner(c, now),
            ?weekStoryBanner(c, now),
            ?memoryBanner(c, now),
          ],
        ),
      ),
    );
    await _shot(t, 'ajakan');
    expect(find.text('Sepatu lari, puas dengan belanja ini?'), findsOneWidget);
    expect(find.text('Kopi di Bromo'), findsOneWidget);
    await t.tap(find.text('Menyesal'));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await t.pump(const Duration(seconds: 10));
    expect(Worth.of(r.txn(shoe.id)!), Worth.no);
    expect(find.text('Menyesal'), findsNothing);
    await t.tap(find.byTooltip('Tutup').last);
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Kopi di Bromo'), findsNothing);
    // Cerita minggu yang sedang berjalan.
    await t.runAsync(() async {
      for (var i = 0; i < 3; i++) {
        await _add(r, DateTime.now(), 20000 + i * 7000, memo: 'Bakso $i');
      }
    });
    await _show(t, r, const WeekStorySheet());
    expect(find.text('Terbesar'), findsOneWidget);
    await _shot(t, 'cerita');
  });
}
