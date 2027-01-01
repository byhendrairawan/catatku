// Versi 1.95: pembaruan gratis dari daftar audit.
import 'dart:io';

import 'package:catatku/core/presets.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/bank_notice.dart';
import 'package:catatku/domain/bot_summary.dart';
import 'package:catatku/domain/data_health.dart';
import 'package:catatku/domain/goal_auto.dart';
import 'package:catatku/domain/price_watch.dart';
import 'package:catatku/domain/txn_filter.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Repository> _repo() async {
  final r = Repository(null);
  await seedDefaults(r);
  return r;
}

Txn _t(
  Repository r,
  String? cat, {
  int amount = 10000,
  DateTime? at,
  TxKind kind = TxKind.expense,
  List<BoughtItem> items = const [],
  String? accountId,
}) => Txn(
  id: newId(),
  bookId: r.defaultBookId,
  kind: kind,
  amount: amount,
  categoryId: cat == null ? null : r.byPath(kind, cat)!.id,
  accountId: accountId ?? r.accounts.first.id,
  occurredAt: at ?? DateTime(2026, 12, 20),
)..items = items;

void main() {
  test('semua logo bank ada dan berformat WebP', () {
    for (final b in bankMarks) {
      final a = b.asset;
      if (a == null) continue;
      expect(a, endsWith('.webp'));
      expect(File(a).existsSync(), isTrue, reason: a);
    }
  });

  test('aplikasi bank daerah dan dompet digital baru dikenali', () {
    for (final (app, name) in [
      ('com.dwidasa.bpdbali.mb.android', 'BPD Bali Mobile'),
      ('com.dwidasa.bjtm.mb.android', 'JConnect'),
      ('id.co.bankfama.android', 'superbank'),
      ('com.telkom.mwallet', 'LinkAja'),
      ('com.ada.astrapay', 'AstraPay'),
    ]) {
      expect(bankApps[app], name);
    }
  });

  group('sisihkan saat gajian', () {
    test('persen, sisa target, dan tidak dobel', () async {
      final r = await _repo();
      final a = Goal(id: 'g1', name: 'Dana darurat', target: 10000000);
      final b = Goal(
        id: 'g2',
        name: 'Umroh',
        target: 500000,
        saved: 300000,
        sort: 1,
      );
      final off = Goal(id: 'g3', name: 'Tanpa', target: 1000000, sort: 2);
      setGoalAutoPct(a, 10);
      setGoalAutoPct(b, 20);
      await r.upsertAll([a, b, off]);
      final gaji = _t(r, 'Gaji', amount: 5000000, kind: TxKind.income);
      await r.upsert(gaji);
      final done = await applyAutoSave(r, gaji);
      expect(
        [for (final (g, n) in done) (g.name, n)],
        [
          ('Dana darurat', 500000),
          // 20% = 1jt, tapi sisa targetnya hanya 200rb.
          ('Umroh', 200000),
        ],
      );
      expect(r.live(a).saved, 500000);
      expect(r.live(a).deposits.single.accountId, gaji.accountId);
      expect(r.live(b).done, isTrue);
      // Gaji yang sama tidak disisihkan dua kali.
      expect(planAutoSave(r, gaji), isEmpty);

      await undoAutoSave(r, gaji, done);
      expect(r.live(a).saved, 0);
      expect(r.live(a).deposits, isEmpty);
      expect(r.live(b).saved, 300000);
    });

    test('hanya untuk gaji', () async {
      final r = await _repo();
      final g = Goal(id: 'g', name: 'Rumah', target: 100000000);
      setGoalAutoPct(g, 30);
      await r.upsert(g);
      final bonus = _t(r, 'Lainnya', amount: 1000000, kind: TxKind.income);
      expect(isSalaryIncome(r, bonus), isFalse);
      expect(planAutoSave(r, bonus), isEmpty);
      final belanja = _t(r, 'Makanan', amount: 50000);
      expect(planAutoSave(r, belanja), isEmpty);
      setGoalAutoPct(g, 0);
      expect(g.extra.containsKey('auto_pct'), isFalse);
      setGoalAutoPct(g, 90);
      expect(goalAutoPct(g), 50);
    });
  });

  test('harga barang naik dari struk', () async {
    final r = await _repo();
    final now = DateTime(2026, 12, 31);
    BoughtItem beras(int p) => BoughtItem('Beras 5kg', p);
    await r.upsertAll([
      _t(r, 'Makanan', at: DateTime(2026, 8, 3), items: [beras(70000)]),
      _t(r, 'Makanan', at: DateTime(2026, 9, 3), items: [beras(72000)]),
      _t(r, 'Makanan', at: DateTime(2026, 10, 3), items: [beras(71000)]),
      _t(r, 'Makanan', at: DateTime(2026, 12, 20), items: [beras(80000)]),
      // Telur naik sedikit saja: tidak ditandai.
      _t(
        r,
        'Makanan',
        at: DateTime(2026, 9, 3),
        items: [BoughtItem('Telur', 28000)],
      ),
      _t(
        r,
        'Makanan',
        at: DateTime(2026, 10, 3),
        items: [BoughtItem('Telur', 28000)],
      ),
      _t(
        r,
        'Makanan',
        at: DateTime(2026, 12, 21),
        items: [BoughtItem('Telur', 29000)],
      ),
      // Salah baca struk (10 kali lipat): tidak ditandai.
      _t(
        r,
        'Makanan',
        at: DateTime(2026, 9, 3),
        items: [BoughtItem('Sabun', 5000)],
      ),
      _t(
        r,
        'Makanan',
        at: DateTime(2026, 10, 3),
        items: [BoughtItem('Sabun', 5000)],
      ),
      _t(
        r,
        'Makanan',
        at: DateTime(2026, 12, 22),
        items: [BoughtItem('Sabun', 50000)],
      ),
    ]);
    final up = priceRises(r, now);
    expect(up.length, 1);
    expect(up.single.name, 'Beras 5kg');
    expect(up.single.before, 71000);
    expect(up.single.now, 80000);
    expect(up.single.percent, 13);
    // Sudah lama tidak dibeli: tidak dianggap harga sekarang.
    expect(priceRises(r, DateTime(2027, 3, 31)), isEmpty);
  });

  test('cari nama barang di struk', () async {
    final r = await _repo();
    final t = _t(r, 'Makanan', items: [BoughtItem('Minyak Goreng 2L', 38000)]);
    expect(txnMatches(r, t, 'minyak'), isTrue);
    expect(txnMatches(r, t, 'gula'), isFalse);
  });

  test(
    'catatan yang menunjuk data terhapus ditemukan dan diperbaiki',
    () async {
      final r = await _repo();
      final gone = Account(id: 'x', name: 'Dompet lama');
      final cat = Category(
        id: 'c',
        name: 'Kategori lama',
        kind: TxKind.expense,
      );
      await r.upsertAll([gone, cat]);
      final a = _t(r, 'Makanan', accountId: 'x');
      final b = _t(r, null)..categoryId = 'c';
      final ok = _t(r, 'Makanan');
      await r.upsertAll([a, b, ok]);
      await r.remove(r.live(gone));
      await r.remove(r.live(cat));
      final found = findBroken(r);
      expect(found.noAccount.map((t) => t.id), [a.id]);
      expect(found.noCategory.map((t) => t.id), [b.id]);
      expect(found.count, 2);
      final main = r.accounts.first.id;
      final before = await repairBroken(r, found, accountId: main);
      expect(r.live(a).accountId, main);
      expect(r.live(a).amount, a.amount);
      expect(r.live(b).categoryId, isNull);
      expect(r.live(ok).accountId, ok.accountId);
      expect(findBroken(r).isEmpty, isTrue);
      await r.upsertAll(before);
      expect(r.live(a).accountId, 'x');
    },
  );

  test('ringkasan bot memuat bulan lalu', () async {
    final r = await _repo();
    await r.upsertAll([
      _t(r, 'Makanan', amount: 30000, at: DateTime(2026, 12, 10)),
      _t(
        r,
        'Gaji',
        amount: 5000000,
        kind: TxKind.income,
        at: DateTime(2026, 12, 1),
      ),
    ]);
    final s = buildBotSummary(r, DateTime(2027, 1, 1, 9));
    final prev = s['prev'] as Map;
    expect(prev['label'], 'Desember 2026');
    expect(prev['to'], '2026-12-31');
    expect(prev['out'], 30000);
    expect(prev['in'], 5000000);
  });
}
