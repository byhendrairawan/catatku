// v1.45: Statistik menjawab "kenapa naik?" dan memakai satu kartu waktu.
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/compare.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/sheets/compare_sheet.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

import '../fixtures/surfaces.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  test('penyebab searah dengan perubahan totalnya', () {
    final up = topChanges(
      {'a': 500, 'b': 100, 'c': 90, 'd': 80, null: 30},
      {'a': 100, 'b': 200, 'c': 10, 'd': 20},
    );
    expect(up.map((r) => (r.categoryId, r.diff)), [
      ('a', 400),
      ('c', 80),
      ('d', 60),
    ]);
    final down = topChanges({'b': 300}, {'a': 1000, 'b': 200});
    expect(down.map((r) => (r.categoryId, r.diff)), [('a', -1000)]);
    expect(topChanges({'a': 5, 'b': 1}, {'a': 1, 'b': 5}), isEmpty);
  });

  late Repository r;
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
  }

  Future<void> open(WidgetTester t, {bool before = true}) async {
    t.view.physicalSize = const Size(390, 5000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    r = (await t.runAsync(() async {
      final r = await Repository.open(
        () => newDatabaseFactoryMemory().openDatabase('t.db'),
      );
      await r.removeSamples();
      final now = DateTime.now();
      final roots = r.rootsOf(TxKind.expense);
      Txn tx(String id, int amount, int cat, DateTime at) => Txn(
        id: id,
        bookId: r.defaultBookId,
        kind: TxKind.expense,
        amount: amount,
        categoryId: roots[cat].id,
        occurredAt: at,
      );
      await r.upsertAll([
        if (before) tx('lalu', 1000, 0, DateTime(now.year, now.month - 1)),
        tx('kini', 5000, 1, DateTime(now.year, now.month)),
      ]);
      return r;
    }))!;
    r.settings.onboarded = true;
    await t.pumpWidget(CatatkuApp(repo: r));
    t.state<ShellState>(find.byType(Shell)).go(1);
    await settle(t);
  }

  testWidgets('Kenapa naik? hanya saat ada pembandingnya', (t) async {
    await open(t);
    expect(find.text('Kenapa naik?'), findsOneWidget);
    await t.tap(find.text('Bandingkan semua kategori'));
    await settle(t);
    expect(find.byType(CompareSheet), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('tanpa bulan lalu tidak menebak sebab', (t) async {
    await open(t, before: false);
    expect(find.text('Kenapa naik?'), findsNothing);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('satu kartu waktu dengan tiga tampilan', (t) async {
    await open(t);
    expect(find.text('Kapan uang keluar?'), findsOneWidget);
    expect(find.byType(Histogram), findsOneWidget);
    await t.tap(find.text('Per minggu'));
    await settle(t);
    expect(find.byType(Histogram), findsNothing);
    expect(find.textContaining('per minggu'), findsOneWidget);
    await t.tap(find.text('Kalender'));
    await settle(t);
    expect(find.text('Sedikit'), findsOneWidget);
    // Setahun hanya punya satu tampilan, per bulan.
    await t.tap(find.text('Tahun'));
    await settle(t);
    expect(find.text('Kalender'), findsNothing);
    expect(find.byType(Histogram), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });
}
