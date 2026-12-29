// Daftar belanja, rencana acara, kas bersama, langganan, banding, masa depan.
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/compare.dart';
import 'package:catatku/domain/event_plan.dart';
import 'package:catatku/domain/future_value.dart';
import 'package:catatku/domain/kas.dart';
import 'package:catatku/domain/shopping.dart';
import 'package:catatku/domain/subscriptions.dart';
import 'package:catatku/main.dart';
import 'package:catatku/platform/sync_core.dart';
import 'package:catatku/ui/sheets/event_sheet.dart';
import 'package:catatku/ui/sheets/kas_sheet.dart';
import 'package:catatku/ui/sheets/shop_sheet.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:catatku/ui/widgets/fx.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

import '../fixtures/surfaces.dart';

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  r.settings.onboarded = true;
  await r.removeSamples();
  return r;
}

Txn _t(Repository r, int v, DateTime at, {String memo = '', String? cat}) =>
    Txn(
      id: newId(),
      bookId: r.defaultBookId,
      kind: TxKind.expense,
      amount: v,
      categoryId: cat,
      accountId: r.accounts.first.id,
      occurredAt: at,
      memo: memo,
    );

String _rp(int v) => 'Rp$v';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });
  setUp(() => holdCelebrations++);
  tearDown(() => holdCelebrations--);

  group('daftar belanja', () {
    test('membaca harga, jumlah, dan harga yang diingat', () {
      List<(String, int)> read(String s, [Map<String, int> k = const {}]) => [
        for (final i in parseShopping(s, k)) (i.name, i.price),
      ];
      expect(read('beras 5 kg 75rb, telur 28.000, sabun'), [
        ('beras 5 kg', 75000),
        ('telur', 28000),
        ('sabun', 0),
      ]);
      expect(read('telur 2'), [('telur 2', 0)]);
      expect(read('daging 1,5 kg\nikan 12,5rb'), [
        ('daging 1,5 kg', 0),
        ('ikan', 12500),
      ]);
      expect(read('Sabun', {'sabun': 4000}), [('Sabun', 4000)]);
      expect(read(' , ;'), isEmpty);
    });

    test('selesai belanja: tercatat sekali, sisanya tinggal', () async {
      final r = await _repo();
      final l = ShopList(
        id: 'l',
        name: 'Pasar',
        items: [
          ShopItem('Telur', price: 28000, done: true),
          ShopItem('Cabai', done: true),
          ShopItem('Beras', price: 75000),
        ],
      );
      await r.upsert(l);
      final t = await checkout(
        r,
        l,
        amount: 40000,
        accountId: r.accounts.first.id,
      );
      expect((t.amount, t.memo), (40000, 'Pasar: Telur, Cabai'));
      expect(r.category(t.categoryId), isNotNull);
      expect(l.items.single.name, 'Beras');
      expect(l.prices, {'telur': 28000});
      expect(usualItems(l), ['telur']);
      final back = entityFromJson(tShopLists, l.toJson()) as ShopList;
      expect(back.toJson(), l.toJson());
    });
  });

  test('acara: terbayar per pos ikut transaksi yang dihapus', () async {
    final r = await _repo();
    final e = EventPlan(
      id: 'e',
      name: 'Nikah',
      date: DateTime(2027, 3, 20),
      items: [
        EventItem('a', 'Katering', 1000000),
        EventItem('b', 'Dekor', 500000),
      ],
    );
    await r.upsert(e);
    await payEvent(r, e, e.items[0], 400000, r.accounts.first.id);
    await payEvent(r, e, e.items[1], 500000, r.accounts.first.id);
    var s = eventStatus(r, e);
    expect((s.paid, s.left, s.byItem['a']), (900000, 600000, 400000));
    expect(eventMonthlyNeed(e, s.left, DateTime(2026, 12, 24)), 200000);
    expect(eventMonthlyNeed(e, s.left, DateTime(2027, 4)), isNull);
    // Pos dihapus: uangnya tetap terhitung.
    e.items = [e.items[0]];
    await r.upsert(e);
    s = eventStatus(r, e);
    expect((s.paid, s.byItem[null]), (900000, 500000));
    await r.remove(eventTxns(r, 'e').firstWhere((t) => t.eventItem == 'a'));
    expect(eventStatus(r, e).paid, 500000);
    final back = entityFromJson(tEvents, e.toJson()) as EventPlan;
    expect(back.toJson(), e.toJson());
  });

  group('kas bersama', () {
    test('iuran lama tidak berubah saat iuran dinaikkan', () {
      final k = Kas(
        id: 'k',
        name: 'RT',
        dues: 10000,
        opening: 50000,
        members: [KasMember(0, 'A'), KasMember(1, 'B')],
      );
      toggleKas(k, '2026-11', 0);
      toggleKas(k, '2026-11', 1);
      k.dues = 20000;
      toggleKas(k, '2026-12', 0);
      k.entries = [KasEntry(DateTime(2026, 12, 2), -15000, 'Konsumsi')];
      final t = kasTotals(k);
      expect((t.income, t.spent, t.balance), (40000, 15000, 75000));
      final back = entityFromJson(tKas, k.toJson()) as Kas;
      expect(back.toJson(), k.toJson());
      expect(kasTotals(back).balance, 75000);
      final text = kasText(k, '2026-12', 'Desember', _rp, ymd);
      expect(text, contains('Sudah: A\nBelum: B'));
      toggleKas(k, '2026-12', 0);
      expect(k.paid.keys, ['2026-11']);
    });

    test('id bekas anggota tidak dipakai lagi, minggu mulai Senin', () {
      final k = Kas(id: 'k', name: 'X', weekly: true);
      expect(nextMember(k), 0);
      k.paid = {
        '2026-12-21': {4},
      };
      expect(nextMember(k), 5);
      expect(kasKey(k, DateTime(2026, 12, 27)), '2026-12-21');
      expect(kasShift(k, DateTime(2026, 12, 28), 1), DateTime(2027, 1, 4));
    });

    test('kas penuh tetap di bawah batas sinkron 64 KB', () {
      final k = Kas(id: 'k', name: 'X', dues: 20000);
      for (var i = 0; i < 80; i++) {
        k.members.add(
          KasMember(i, 'Nama anggota yang panjang sekali nomor $i'),
        );
      }
      for (var i = 0; i < 36; i++) {
        k.paid['2026-$i'] = {for (var j = 0; j < 80; j++) j};
      }
      for (var i = 0; i < 500; i++) {
        k.entries.add(KasEntry(DateTime(2026), -100000, 'Konsumsi rapat $i'));
      }
      // Terenkripsi lalu base64: sekitar 4/3 kali.
      expect('${k.toJson()}'.length * 4 / 3, lessThan(64 * 1024));
    });
  });

  test(
    'langganan: bulanan dan tahunan dikenali, belanja biasa tidak',
    () async {
      final r = await _repo();
      final now = DateTime(2026, 12, 24);
      final txns = [
        _t(r, 54000, DateTime(2026, 10, 5), memo: 'Netflix Okt'),
        _t(r, 54000, DateTime(2026, 11, 5), memo: 'netflix nov'),
        _t(r, 65000, DateTime(2026, 12, 5), memo: 'Netflix Des 2026'),
        _t(r, 150000, DateTime(2025, 6, 1), memo: 'Domain'),
        _t(r, 150000, DateTime(2026, 6, 1), memo: 'Domain'),
        for (var i = 0; i < 20; i++)
          _t(r, 25000, DateTime(2026, 12, 1 + i), memo: 'makan siang'),
        // Sudah berhenti sejak lama.
        for (var i = 1; i < 5; i++)
          _t(r, 30000, DateTime(2026, i, 1), memo: 'gym'),
      ];
      final found = findSubscriptions(txns, const [], now);
      expect([for (final f in found) f.key], ['netflix', 'domain']);
      expect((found[0].rise, found[0].yearly), (11000, false));
      expect((found[1].monthly, found[1].yearly), (12500, true));
      final rule = ruleFrom(found[0], 'r', now);
      expect(rule.nextDate, DateTime(2027, 1, 5));
      expect(dueRecurring(rule, now), isEmpty);
      expect(findSubscriptions(txns, [rule], now).single.key, 'domain');
      expect(
        findSubscriptions(txns, [rule], now, ignored: {'domain'}),
        isEmpty,
      );
      // Tanggal 31 tidak bergeser setelah melewati bulan pendek.
      final end = FoundSubscription(
        'x',
        _t(r, 1000, DateTime(2027, 1, 31), memo: 'x'),
        1000,
        false,
      );
      expect(
        ruleFrom(end, 'e', DateTime(2027, 3, 5)).nextDate,
        DateTime(2027, 3, 31),
      );
    },
  );

  test('banding bulan: bulan berjalan sampai hari yang sama', () async {
    final r = await _repo();
    final roots = r.rootsOf(TxKind.expense);
    final a = roots[0].id, b = roots[1].id;
    await r.upsertAll([
      _t(r, 100, DateTime(2026, 12, 3), cat: a),
      _t(r, 70, DateTime(2026, 11, 3), cat: a),
      _t(r, 999, DateTime(2026, 11, 20), cat: a),
      _t(r, 500, DateTime(2026, 11, 2), cat: b),
    ]);
    final now = DateTime(2026, 12, 10);
    var x = compareMonths(r, 0, CompareWith.previous, now);
    expect((x.now, x.before, x.days), (100, 570, 10));
    expect(x.rows.first.categoryId, b);
    // Rata-rata hanya dari bulan yang sudah ada catatannya.
    expect(compareMonths(r, 0, CompareWith.average, now).before, 570);
    x = compareMonths(r, -1, CompareWith.previous, now);
    expect((x.now, x.days, x.hasBefore), (1569, 0, false));
    expect(compareMonths(r, 0, CompareWith.lastYear, now).hasBefore, isFalse);
  });

  test('sinkron membaca ulang semua setelah ada tabel baru', () {
    expect(savedCursor({'sync_cursor': 'x', 'sync_tables': 3}), isNull);
    expect(savedCursor({'sync_cursor': 'x'}), isNull);
    expect(
      savedCursor({'sync_cursor': 'x', 'sync_tables': dataTables.length}),
      'x',
    );
  });

  test('masa depan: setoran yang dihitung memang mencapai target', () {
    expect(futureCost(100000000, 10, 2), 121000000);
    expect(grow(0, 100000, 0, 12), 1200000);
    expect(monthlyFor(1200000, 0, 0, 12), 100000);
    final per = monthlyFor(500000000, 20000000, 6, 120);
    expect(grow(20000000, per, 6, 120), closeTo(500000000, 200));
    expect(monthlyFor(1000, 5000, 5, 12), 0);
    // Tanpa selisih riil, dananya sama dengan biaya kali lamanya.
    expect(pensionFund(1000000, 0, 20, 5, 5), 240000000);
    expect(pensionFund(1000000, 0, 20, 0, 5), lessThan(240000000));
    expect(futureCost(999999999999999, 50, 60), 9000000000000000);
  });

  group('tampilan', () {
    Future<Repository> pump(
      WidgetTester t,
      Widget Function(Repository) sheet, [
      Entity? seed,
    ]) async {
      t.view.physicalSize = const Size(390, 1600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = (await t.runAsync(() async {
        final r = await _repo();
        if (seed != null) await r.upsert(seed);
        return r;
      }))!;
      await t.pumpWidget(CatatkuApp(repo: r));
      await t.pump(const Duration(seconds: 2));
      showPanel<void>(t.element(find.byType(Shell)), (_) => sheet(r)).ignore();
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      return r;
    }

    Future<void> settle(WidgetTester t) async {
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      // Lembar yang isinya bertambah tinggi menyusul setelah datanya masuk.
      await t.pump(const Duration(seconds: 1));
    }

    testWidgets('belanja dari ketikan sampai tercatat', (t) async {
      final r = await pump(
        t,
        (_) => const ShopDetail('l'),
        ShopList(id: 'l', name: 'Pasar'),
      );
      await t.enterText(find.byType(TextField).last, 'telur 28rb, sabun');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await settle(t);
      await t.tap(find.text('telur'));
      await settle(t);
      await t.tap(find.text('Selesai belanja'));
      await settle(t);
      await t.tap(find.text('Catat belanja'));
      await settle(t);
      await t.tap(find.text(r.accounts.first.name).last);
      await settle(t);
      expect(r.allTxns.single.amount, 28000);
      expect(r.shopLists.single.items.single.name, 'sabun');
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('pembayaran pos acara', (t) async {
      final r = await pump(
        t,
        (_) => const EventDetail('e'),
        EventPlan(
          id: 'e',
          name: 'Mudik',
          items: [EventItem('a', 'Tiket', 600000)],
        ),
      );
      await t.tap(find.text('Tiket'));
      await settle(t);
      await t.tap(find.text('Catat pembayaran').last);
      await settle(t);
      await t.tap(find.text(r.accounts.first.name).last);
      await settle(t);
      expect(eventStatus(r, r.events.single).left, 0);
      expect(find.text('Lunas'), findsOneWidget);
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('centang iuran kas, saldo pribadi tidak berubah', (t) async {
      final r = await pump(
        t,
        (_) => const KasDetail('k'),
        Kas(
          id: 'k',
          name: 'RT',
          dues: 20000,
          members: [KasMember(0, 'Bu Sri'), KasMember(1, 'Pak Budi')],
        ),
      );
      await t.tap(find.text('Bu Sri'));
      await settle(t);
      expect(find.text('1 dari 2 sudah bayar'), findsOneWidget);
      expect(kasTotals(r.kasList.single).balance, 20000);
      expect(r.allTxns, isEmpty);
      await t.pump(const Duration(seconds: 8));
    });
  });
}
