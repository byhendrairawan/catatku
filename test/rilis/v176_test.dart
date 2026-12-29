import 'dart:io';

import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/commands.dart';
import 'package:catatku/domain/salary.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/sheets/privacy_sheet.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

import '../fixtures/surfaces.dart';

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('v176-${newId()}.db'),
  );
  r.settings.extra['onboarded'] = true;
  for (final t in [tGoals, tRecurring, tBudgets]) {
    for (final e in r.all(t).toList()) {
      await r.upsert(e..deleted = true);
    }
  }
  return r;
}

double _width(String s, {FontWeight weight = FontWeight.w600}) => (TextPainter(
  text: TextSpan(
    text: s,
    style: TextStyle(fontFamily: kFont, fontSize: 100, fontWeight: weight),
  ),
  textDirection: TextDirection.ltr,
)..layout()).width;

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  group('huruf', () {
    test('angka selebar tanpa fitur huruf, di semua ketebalan', () {
      for (final w in [
        FontWeight.w400,
        FontWeight.w500,
        FontWeight.w600,
        FontWeight.w700,
      ]) {
        final all = {for (var i = 0; i < 10; i++) _width('$i', weight: w)};
        expect(all, hasLength(1), reason: '$w');
      }
    });

    test('tanda mata uang di pilihan ada di berkas hurufnya', () {
      // Yang tidak ada di berkas memakai kotak pengganti yang sama lebarnya.
      for (final s in ['฿', '₩', '₹', '€', '£', '¥', '−', '×', '÷']) {
        expect(_width(s), isNot(_width('\u{F8FE}')), reason: s);
      }
    });

    test('semua huruf yang dipaket tercatat lisensinya', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      registerAssetLicenses();
      final names = {
        await for (final e in LicenseRegistry.licenses) ...e.packages,
      };
      expect(names, contains('Figtree'));
      final files = [
        for (final f in Directory('assets/fonts').listSync())
          f.uri.pathSegments.last,
      ];
      final titles = files.where((f) => f.startsWith('Judul')).length;
      expect(names.where((n) => n.contains('huruf judul')), hasLength(titles));
      final used = {for (final p in palettes) p.light.look.font}..remove(kFont);
      expect(titles, used.length);
    });

    testWidgets('nominal di sampul memakai huruf isi di semua tema', (t) async {
      final r = (await t.runAsync(_repo))!;
      for (final p in palettes) {
        r.settings.palette = p.key;
        await t.pumpWidget(CatatkuApp(key: ValueKey(p.key), repo: r));
        await t.pump(const Duration(seconds: 1));
        final amount = t.widget<AnimatedAmount>(
          find
              .descendant(
                of: find.byType(HeroCard),
                matching: find.byType(AnimatedAmount),
              )
              .first,
        );
        expect(amount.style!.fontFamily ?? kFont, kFont, reason: p.key);
      }
      await t.pump(const Duration(seconds: 6));
    });
  });

  group('perintah mengubah yang sudah ada', () {
    test('target diubah, bukan digandakan', () async {
      final r = await _repo();
      Future<Undo> go(String s) => parseCommand(r, s)!.action!.run();
      await go('buat target liburan 5 juta');
      final undo = await go('ubah target liburan jadi 10 juta');
      expect(r.goals.single.target, 10000000);
      await undo();
      expect(r.goals.single.target, 5000000);
      await go('naikkan target liburan 1 juta');
      expect(r.goals.single.target, 6000000);
      expect(parseCommand(r, 'turunkan target liburan 9 juta')!.action, isNull);
      expect(parseCommand(r, 'ubah target rumah 9 juta')!.action, isNull);
    });

    test('tagihan diubah tanpa membuat tagihan kedua', () async {
      final r = await _repo();
      Future<Undo> go(String s) => parseCommand(r, s)!.action!.run();
      await go('buat tagihan internet 350 ribu tiap tanggal 5');
      await go('ubah tagihan internet jadi 400 ribu');
      expect(r.recurring.single.amount, 400000);
      expect(
        parseCommand(r, 'ubah tagihan internet 1 juta tiap tanggal 9')!.action,
        isNull,
      );
    });

    test('menurunkan anggaran yang belum ada tidak membuat anggaran', () async {
      final r = await _repo();
      expect(
        parseCommand(r, 'turunkan anggaran makan 200 ribu')!.action,
        isNull,
      );
    });
  });

  test('nama orang tidak dikira nama bulan di gaji bulan berikutnya', () {
    String next(String name) =>
        nextSalary(Salary(id: 'x', name: name, amount: 1000, parts: const []))
            .name;
    expect(next('Gaji Meilani'), 'Gaji Meilani');
    expect(next('Gaji Junior'), 'Gaji Junior');
    expect(next('Gaji Mei'), 'Gaji Juni');
    expect(next('Gaji Desember 2026'), 'Gaji Januari 2027');
  });
}
