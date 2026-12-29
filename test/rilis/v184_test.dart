// v1.84: layout desktop memakai satu kisi. Kolom sama lebar, kaki kolom rata,
// dan judul layar penuh sejajar dengan isinya.
import 'dart:async';

import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/screens/accounts_screen.dart';
import 'package:catatku/ui/screens/history_screen.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/grid.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' hide Finder;

import '../fixtures/surfaces.dart';

const _pc = TargetPlatformVariant({TargetPlatform.windows});

/// Kotak tiap kartu di dalam sebuah kisi, dikelompokkan per kolom.
Map<double, List<Rect>> _columns(RenderCardGrid grid) {
  final out = <double, List<Rect>>{};
  grid.visitChildren((k) {
    final box = k as RenderBox;
    final at = box.localToGlobal(Offset.zero) & box.size;
    if (at.height > 0) out.putIfAbsent(at.left, () => []).add(at);
  });
  for (final l in out.values) {
    l.sort((a, b) => a.top.compareTo(b.top));
  }
  return out;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  Future<void> open(WidgetTester t, Size size) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final r = (await t.runAsync(() async {
      final r = await Repository.open(
        () => newDatabaseFactoryMemory().openDatabase('v184.db'),
      );
      await r.upsert(UserProfile(name: 'Tes'));
      return r;
    }))!;
    r.settings.onboarded = true;
    await t.pumpWidget(CatatkuApp(repo: r));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> go(WidgetTester t, int i) async {
    t.state<ShellState>(find.byType(Shell)).go(i);
    for (var k = 0; k < 4; k++) {
      await t.pump(const Duration(milliseconds: 700));
    }
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  }

  group('balance', () {
    double spread(List<double> h, int cols) {
      final ends = List.filled(cols, 0.0);
      for (final (i, c) in balance(h, List.filled(cols, 0)).indexed) {
        ends[c] += h[i];
      }
      ends.sort();
      return ends.last - ends.first;
    }

    test('kaki kolom serata mungkin dan kartu pertama di kiri', () {
      expect(spread([300, 200, 100, 300, 300], 3), 200);
      expect(spread([400, 100, 300, 200, 200], 3), 0);
      for (final h in [
        [100.0, 500.0, 300.0],
        List.generate(14, (i) => 80.0 + i * 17),
      ]) {
        expect(balance(h, [0, 0, 0]).first, 0);
      }
    });

    test('kosong dan satu kolom', () {
      expect(balance([], [0, 0]), isEmpty);
      expect(balance([10, 20], [0]), [0, 0]);
    });
  });

  test('kartu dompet tidak tertinggal sendirian', () {
    expect(walletCols(13, 6), 7);
    expect(walletCols(12, 6), 6);
    for (var n = 7; n < 40; n++) {
      expect(n % walletCols(n, 6), isNot(1), reason: '$n dompet');
    }
  });

  testWidgets('1920: tiga kolom sama lebar dan jarak seragam', (t) async {
    await open(t, const Size(1920, 1010));
    for (var tab = 0; tab < 5; tab++) {
      await go(t, tab);
      final grids = t
          .renderObjectList<RenderCardGrid>(find.byType(CardGrid))
          .where((g) => g.size.width > 1500)
          .toList();
      expect(grids, isNotEmpty, reason: 'tab $tab');
      for (final g in grids) {
        // Mengisi layar: kiri 28 px dari menu, kanan 28 px dari tepi.
        final left = g.localToGlobal(Offset.zero).dx;
        expect(left, 240, reason: 'tab $tab');
        expect(left + g.size.width, 1892, reason: 'tab $tab');
        final step = (g.size.width + gridGap) / 3;
        for (final MapEntry(key: x, value: cards) in _columns(g).entries) {
          final n = (x - left) / step;
          expect(n, closeTo(n.roundToDouble(), .01), reason: 'tab $tab');
          for (var i = 1; i < cards.length; i++) {
            expect(
              cards[i].top - cards[i - 1].bottom,
              closeTo(gridGap, 9),
              reason: 'tab $tab',
            );
          }
        }
      }
      expect(t.takeException(), isNull, reason: 'tab $tab');
    }
    await close(t);
  }, variant: _pc);

  for (final size in const [
    Size(390, 844),
    Size(1080, 700),
    Size(1366, 768),
    Size(1536, 864),
    Size(2560, 1440),
  ]) {
    testWidgets('tidak ada yang meluap di ${size.width}', (t) async {
      await open(t, size);
      for (var tab = 0; tab < 5; tab++) {
        await go(t, tab);
        expect(t.takeException(), isNull, reason: 'tab $tab');
      }
      await close(t);
    }, variant: _pc);
  }

  testWidgets('Rencana: bagian yang berisi langsung terbuka', (t) async {
    await open(t, const Size(1920, 2400));
    await go(t, 2);
    expect(find.text('Dana darurat'), findsOneWidget);
    await t.tap(find.text('Target tabungan'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Dana darurat').hitTestable(), findsNothing);
    await close(t);
  }, variant: _pc);

  testWidgets('Riwayat: saringan menetap di kiri daftar', (t) async {
    await open(t, const Size(1920, 1010));
    unawaited(openHistory(t.element(find.byType(Shell))));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    final title = t.getTopLeft(find.text('Riwayat').last).dx;
    final search = find.byType(TextField).last;
    final before = t.getRect(search);
    // Judul sejajar dengan tepi kiri panel (bantalan 20 px + garis 1 px).
    expect(before.left - title, closeTo(20, 1.5));
    final day = t.getRect(find.text('Hari ini').last);
    expect(day.left, greaterThan(before.right));
    await t.drag(find.byType(CustomScrollView).last, const Offset(0, -400));
    await t.pump(const Duration(seconds: 1));
    expect(t.getRect(search), before);
    expect(t.takeException(), isNull);
    await close(t);
  }, variant: _pc);
}
