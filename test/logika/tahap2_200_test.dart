// Versi 2.0: grafik baru, cerita bulanan, dan warna wallpaper.
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/month_story.dart';
import 'package:catatku/domain/visuals.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<Repository> _repo() async {
  final r = Repository(null);
  await seedDefaults(r);
  return r;
}

Txn _t(
  Repository r,
  String cat,
  int amount,
  DateTime at, {
  TxKind kind = TxKind.expense,
  String memo = '',
}) => Txn(
  id: newId(),
  bookId: r.defaultBookId,
  kind: kind,
  amount: amount,
  categoryId: r.byPath(kind, cat)!.id,
  accountId: r.accounts.first.id,
  occurredAt: at,
  memo: memo,
);

void main() {
  group('peta kotak', () {
    test('luas sebanding dan tidak keluar bidang', () {
      final values = [500, 300, 120, 50, 20, 10];
      final boxes = squarify(values, 300, 200);
      final total = values.reduce((a, b) => a + b);
      for (var i = 0; i < values.length; i++) {
        final b = boxes[i];
        expect(b.w * b.h, closeTo(values[i] / total * 60000, 1e-6));
        expect(b.x, greaterThanOrEqualTo(-1e-9));
        expect(b.y, greaterThanOrEqualTo(-1e-9));
        expect(b.x + b.w, lessThanOrEqualTo(300 + 1e-6));
        expect(b.y + b.h, lessThanOrEqualTo(200 + 1e-6));
      }
      // Tidak ada dua kotak yang bertumpuk.
      for (var i = 0; i < boxes.length; i++) {
        for (var j = i + 1; j < boxes.length; j++) {
          final a = boxes[i], b = boxes[j];
          final ox = (a.x + a.w).clamp(0, 1e9) - a.x.clamp(b.x, 1e9);
          final overlapX =
              (a.x + a.w < b.x + b.w ? a.x + a.w : b.x + b.w) -
              (a.x > b.x ? a.x : b.x);
          final overlapY =
              (a.y + a.h < b.y + b.h ? a.y + a.h : b.y + b.h) -
              (a.y > b.y ? a.y : b.y);
          expect(ox, isNotNull);
          expect(overlapX <= 1e-6 || overlapY <= 1e-6, isTrue);
        }
      }
    });

    test('kosong atau nol', () {
      expect(squarify([], 100, 100), isEmpty);
      expect(squarify([0, 0], 100, 100).every((b) => b.w == 0), isTrue);
    });
  });

  group('aliran uang', () {
    test('sisi kiri dan kanan sama besar', () async {
      final r = await _repo();
      final d = DateTime(2026, 12, 5);
      await r.upsert(_t(r, 'Gaji', 10000000, d, kind: TxKind.income));
      await r.upsert(_t(r, 'Makanan', 3000000, d));
      await r.upsert(_t(r, 'Transportasi', 1000000, d));
      final f = moneyFlow(
        r,
        DateRange(DateTime(2026, 12), DateTime(2026, 12, 31)),
      );
      expect(f.total, 10000000);
      expect(f.targets.fold<int>(0, (a, n) => a + n.amount), 10000000);
      expect(f.targets.last.name, 'Sisa');
      expect(f.targets.last.amount, 6000000);
    });

    test('belanja lebih besar diambil dari simpanan', () async {
      final r = await _repo();
      final d = DateTime(2026, 12, 5);
      await r.upsert(_t(r, 'Gaji', 1000000, d, kind: TxKind.income));
      await r.upsert(_t(r, 'Makanan', 3000000, d));
      final f = moneyFlow(
        r,
        DateRange(DateTime(2026, 12), DateTime(2026, 12, 31)),
      );
      expect(f.sources.last.name, 'Dari simpanan');
      expect(f.total, 3000000);
    });

    test('kategori kecil digabung', () async {
      final r = await _repo();
      final d = DateTime(2026, 12, 5);
      var n = 0;
      for (final c in r.categories.where(
        (c) => c.kind == TxKind.expense && c.parentId == null,
      )) {
        await r.upsert(_t(r, c.name, 100000 + n * 1000, d));
        if (++n == 10) break;
      }
      final f = moneyFlow(
        r,
        DateRange(DateTime(2026, 12), DateTime(2026, 12, 31)),
        keep: 5,
      );
      expect(f.targets.length, lessThanOrEqualTo(6));
      expect(f.targets.map((x) => x.name), contains('Lainnya'));
    });
  });

  group('kalender belanja', () {
    test('tingkat warna', () {
      expect(heatLevel(0, 100), 0);
      expect(heatLevel(10, 100), 1);
      expect(heatLevel(100, 100), 4);
      expect(heatLevel(1000, 100), 4);
      expect(heatCap([0, 0]), 0);
      final values = [for (var i = 1; i <= 100; i++) i];
      expect(heatCap(values), 95);
    });

    test('belanja per hari setahun', () async {
      final r = await _repo();
      await r.upsert(_t(r, 'Makanan', 10000, DateTime(2026, 3, 1, 9)));
      await r.upsert(_t(r, 'Makanan', 5000, DateTime(2026, 3, 1, 20)));
      await r.upsert(_t(r, 'Makanan', 7000, DateTime(2025, 3, 1)));
      final d = dailySpendOf(r, 2026);
      expect(d, {DateTime(2026, 3, 1): 15000});
    });
  });

  group('cerita bulanan', () {
    test('isi slide dari catatan bulan lalu', () async {
      final r = await _repo();
      final now = DateTime(2027, 1, 15);
      await r.upsert(
        _t(r, 'Gaji', 8000000, DateTime(2026, 12, 1), kind: TxKind.income),
      );
      await r.upsert(
        _t(r, 'Makanan', 50000, DateTime(2026, 12, 2), memo: 'Warung Bu Ani'),
      );
      await r.upsert(
        _t(r, 'Makanan', 60000, DateTime(2026, 12, 3), memo: 'warung bu ani'),
      );
      await r.upsert(_t(r, 'Transportasi', 900000, DateTime(2026, 12, 10)));
      await r.upsert(_t(r, 'Makanan', 500000, DateTime(2026, 11, 10)));
      final s = monthStory(r, now);
      expect(s.spent, 1010000);
      expect(s.income, 8000000);
      expect(s.count, 4);
      expect(s.top!.name, 'Transportasi');
      expect(s.bigDay, DateTime(2026, 12, 10));
      expect(s.days, 31);
      expect(s.quietDays, 28);
      expect(s.place, 'Warung Bu Ani');
      expect(s.placeCount, 2);
      expect(s.prevSpent, 500000);
      expect(s.change, closeTo(1.02, 1e-9));
      expect(s.left, 6990000);
    });

    test('bulan kosong', () async {
      final r = await _repo();
      expect(monthStory(r, DateTime(2027, 1, 15)).isEmpty, isTrue);
    });
  });

  test('warna wallpaper mengganti warna utama tab pertama saja', () {
    final plain = colorsFor('lukisan', Brightness.light);
    final tab = colorsFor('lukisan', Brightness.light, tab: 1);
    wallpaperAccent = const Color(0xFF6750A4);
    addTearDown(() => wallpaperAccent = null);
    final wall = colorsFor('lukisan', Brightness.light);
    expect(wall.brand, isNot(plain.brand));
    expect(wall.bg, plain.bg);
    expect(colorsFor('lukisan', Brightness.light, tab: 1).brand, tab.brand);
    expect(
      identical(
        buildTheme(Brightness.light),
        (() {
          wallpaperAccent = null;
          return buildTheme(Brightness.light);
        })(),
      ),
      isFalse,
    );
  });
}
