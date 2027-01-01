// Versi 1.26: riwayat dengan saringan dan ubah massal, tempat sampah,
// perkiraan saldo, kilas balik, dan angka "aman dibelanjakan" yang sama di
// semua tempat.
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/txn_links.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/forecast.dart';
import 'package:catatku/domain/month.dart';
import 'package:catatku/domain/recap.dart';
import 'package:catatku/domain/txn_filter.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/screens/history_screen.dart';
import 'package:catatku/ui/screens/recap_screen.dart';
import 'package:catatku/ui/shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

import '../fixtures/surfaces.dart';

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  r.settings.onboarded = true;
  await r.removeSamples();
  return r;
}

var _n = 0;
Txn _txn(
  Repository r,
  int amount,
  DateTime at, {
  TxKind kind = TxKind.expense,
  String memo = '',
  String? cat,
  String? acc,
  String? to,
}) => Txn(
  id: 'v126-${_n++}',
  bookId: r.defaultBookId,
  kind: kind,
  amount: amount,
  occurredAt: at,
  memo: memo,
  categoryId: cat,
  accountId: acc ?? r.accounts.first.id,
  toAccountId: to,
);

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  group('saringan riwayat', () {
    test('jenis, kategori induk, dompet, tanggal, jumlah, dan teks', () async {
      final r = await _repo();
      final parent = r
          .rootsOf(TxKind.expense)
          .firstWhere((c) => r.childrenOf(c.id).isNotEmpty);
      final child = r.childrenOf(parent.id).first;
      final a = r.accounts[0].id, b = r.accounts[1].id;
      final x = _txn(
        r,
        5000,
        DateTime(2026, 1, 5),
        memo: 'Bakso',
        cat: child.id,
      );
      final y = _txn(
        r,
        90000,
        DateTime(2026, 3, 1),
        kind: TxKind.income,
        acc: b,
      );
      final z = _txn(
        r,
        20000,
        DateTime(2026, 3, 9),
        kind: TxKind.transfer,
        acc: a,
        to: b,
      );
      await r.upsertAll([x, y, z]);
      List<Txn> run(TxnFilter f) => f.apply(r, r.txns);
      expect(run(const TxnFilter()), [z, y, x]);
      expect(const TxnFilter(query: 'x').active, isFalse);
      expect(run(const TxnFilter(kind: TxKind.income)), [y]);
      expect(run(TxnFilter(categoryId: parent.id)), [x]);
      expect(run(TxnFilter(accountId: b)), [z, y]);
      expect(run(const TxnFilter(min: 10000, max: 30000)), [z]);
      expect(
        run(
          TxnFilter(range: DateRange(DateTime(2026, 3), DateTime(2026, 3, 1))),
        ),
        [y],
      );
      expect(run(const TxnFilter(query: 'bakso')), [x]);
      expect(run(const TxnFilter(query: '90.000')), [y]);
      final f = TxnFilter(accountId: b, min: 1).copyWith(min: () => null);
      expect((f.accountId, f.min, f.active), (b, null, true));
    });
  });

  group('ubah dan hapus banyak', () {
    test('kategori, dompet, dan tag; yang tidak cocok dilewati', () async {
      final r = await _repo();
      final cat = r.rootsOf(TxKind.expense).last.id;
      final other = r.accounts[1].id;
      final d = DateTime(2026, 1, 5);
      final a = _txn(r, 1000, d, memo: 'a');
      final b = _txn(r, 2000, d, memo: 'b #kerja');
      final tr = _txn(r, 3000, d, kind: TxKind.transfer, to: other);
      await r.upsertAll([a, b, tr]);
      final all = [a, b, tr];
      final snap = await editTxns(
        r,
        all,
        (t) => setCategory(t, TxKind.expense, cat),
      );
      expect(snap, hasLength(2));
      expect((a.categoryId, tr.categoryId), (cat, null));
      expect(await editTxns(r, all, (t) => setAccount(t, other)), hasLength(2));
      expect(tr.accountId, r.accounts.first.id);
      expect(
        await editTxns(r, [a, b], (t) => addTag(t, 'Kerja')),
        hasLength(1),
      );
      expect(a.memo, 'a #Kerja');
      await restoreTxns(r, snap);
      expect((r.byId(tTxns, a.id)! as Txn).categoryId, isNull);
    });

    test('pasangan reimburse dan utang ikut benar, lalu dibatalkan', () async {
      final r = await _repo();
      final acc = r.accounts.first;
      final d = DateTime(2026, 1, 5);
      final before = r.balanceOf(acc);
      final e = _txn(r, 50000, d)..reimburse = 1;
      final debt = Debt(id: 'd1', person: 'Budi', amount: 100000)..paid = 30000;
      final pay = _txn(r, 30000, d)..extra['debt_id'] = 'd1';
      await r.upsertAll([e, debt, pay]);
      final income = await settleReimburse(r, e, acc.id);
      final mid = r.balanceOf(acc);
      final snap = await deleteTxnsLinked(r, [e, income, pay]);
      expect(r.allTxns, isEmpty);
      expect(r.balanceOf(acc), before);
      expect(r.debt('d1')!.paid, 0);
      await restoreTxns(r, snap);
      expect(r.allTxns, hasLength(3));
      expect(r.balanceOf(acc), mid);
      expect(r.debt('d1')!.paid, 30000);
      expect((r.byId(tTxns, e.id)! as Txn).reimburse, 2);
    });
  });

  group('tempat sampah', () {
    test('menampilkan dan mengembalikan beserta pasangannya', () async {
      final r = await _repo();
      final acc = r.accounts.first;
      final e = _txn(r, 50000, DateTime(2026, 1, 5))..reimburse = 1;
      final debt = Debt(id: 'd1', person: 'Budi', amount: 100000)..paid = 30000;
      final pay = _txn(r, 30000, DateTime(2026, 1, 6))..extra['debt_id'] = 'd1';
      await r.upsertAll([e, debt, pay]);
      await settleReimburse(r, e, acc.id);
      final bal = r.balanceOf(acc);
      await deleteTxnsLinked(r, [e, pay]);
      expect(trashedTxns(r), hasLength(3));
      expect(
        trashedTxns(r, now: DateTime.now().add(const Duration(days: 91))),
        isEmpty,
      );
      await restoreFromTrash(r, r.byId(tTxns, e.id)! as Txn);
      await restoreFromTrash(r, r.byId(tTxns, pay.id)! as Txn);
      expect(trashedTxns(r), isEmpty);
      expect(r.balanceOf(acc), bal);
      expect(r.debt('d1')!.paid, 30000);
    });
  });

  group('perkiraan saldo', () {
    final now = DateTime(2026, 6, 10, 9);
    Forecast run(
      Repository r, {
      List<Txn> txns = const [],
      List<RecurringRule> rules = const [],
      List<Debt> debts = const [],
      List<Account>? accounts,
      int days = 30,
    }) => forecastBalance(
      accounts: accounts ?? r.accounts,
      txns: txns,
      rules: rules,
      debts: debts,
      now: now,
      categoryName: (_) => 'x',
      days: days,
    );

    test('tagihan, gaji, utang, dan hari pertama minus', () async {
      final r = await _repo();
      final a = Account(id: 'a', name: 'Tunai', initialBalance: 100000);
      final f = run(
        r,
        accounts: [a],
        rules: [
          RecurringRule(
            id: 'sewa',
            bookId: 'b',
            amount: 150000,
            accountId: 'a',
            nextDate: DateTime(2026, 6, 15),
            memo: 'Sewa',
          ),
          RecurringRule(
            id: 'gaji',
            bookId: 'b',
            kind: TxKind.income,
            amount: 500000,
            accountId: 'a',
            nextDate: DateTime(2026, 6, 25),
          ),
        ],
        debts: [
          Debt(
            id: 'u',
            person: 'Ani',
            amount: 20000,
            kind: DebtKind.owe,
            due: DateTime(2026, 6, 20),
          ),
        ],
      );
      expect(f.start, 100000);
      expect(f.shortDay, DateTime(2026, 6, 15));
      expect(f.lowest, -70000);
      expect(f.lowestDay, DateTime(2026, 6, 20));
      expect(f.end, 430000);
      expect(f.hasIncome, isTrue);
      expect(f.events.map((e) => e.amount), [-150000, -20000, 500000]);
      expect(f.balances, hasLength(31));
    });

    test(
      'rata-rata belanja harian tahan terhadap satu belanja besar',
      () async {
        final r = await _repo();
        final txns = [
          for (var i = 1; i <= 20; i++)
            _txn(r, i == 3 ? 9000000 : 10000, DateTime(2026, 6, 10 - i, 12)),
        ];
        final ids = {r.accounts.first.id};
        expect(typicalDailySpend(txns, now, ids), 10000);
        expect(typicalDailySpend(txns.take(3), now, ids), 0);
        final f = run(r, txns: txns);
        expect(f.end, f.start - 300000);
        expect(f.hasIncome, isFalse);
      },
    );
  });

  test('aman dibelanjakan sudah dikurangi tagihan yang akan datang', () async {
    final r = await _repo();
    final now = DateTime(2026, 6, 11, 9);
    await r.upsertAll([
      _txn(r, 3000000, DateTime(2026, 6, 1), kind: TxKind.income),
      RecurringRule(
        id: 'sewa',
        bookId: r.defaultBookId,
        amount: 1000000,
        accountId: r.accounts.first.id,
        nextDate: DateTime(2026, 6, 20),
      ),
    ]);
    final ins = currentMonthInsight(r, now);
    expect(ins.reserved, 1000000);
    expect(ins.safePerDay, 2000000 ~/ ins.daysLeft);
  });

  test('kekayaan bersih memakai tanda saldo, bukan jenis akun', () {
    expect(netWorthParts([100, -30, 20, -50]), (assets: 120, debts: 80));
    expect(netWorthParts(const []), (assets: 0, debts: 0));
  });

  test('kilas balik setahun', () async {
    final r = await _repo();
    final cat = r.rootsOf(TxKind.expense).first.id;
    await r.upsertAll([
      _txn(r, 10000000, DateTime(2026, 1, 1), kind: TxKind.income),
      for (var i = 1; i <= 10; i++)
        _txn(r, 20000, DateTime(2026, 2, i), memo: 'Kopi susu', cat: cat),
      _txn(r, 900000, DateTime(2026, 5, 3), memo: 'Sepatu', cat: cat),
      _txn(r, 100000, DateTime(2025, 5, 3), cat: cat),
    ]);
    final x = yearRecap(r, 2026, DateTime(2026, 12, 23));
    expect(x.ready, isTrue);
    expect((x.count, x.spent, x.income), (12, 1100000, 10000000));
    expect((x.favorite, x.favoriteCount), ('Kopi susu', 10));
    expect((x.biggest!.memo, x.priciestMonth), ('Sepatu', 4));
    expect((x.prevSpent, x.topCategories.first.$1), (100000, cat));
    expect(x.savingRate, closeTo(.89, .001));
    expect(yearRecap(r, 2024, DateTime(2026, 12, 23)).ready, isFalse);
    expect(recapSeason(DateTime(2026, 12, 14)), isNull);
    expect(recapSeason(DateTime(2026, 12, 15)), 2026);
    expect(recapSeason(DateTime(2027, 1, 31)), 2026);
    expect(recapSeason(DateTime(2027, 2, 1)), isNull);
  });

  Future<(Repository, BuildContext)> open(WidgetTester t, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final r = (await t.runAsync(_repo))!;
    final now = DateTime.now();
    await t.runAsync(
      () => r.upsertAll([
        for (var i = 0; i < 40; i++)
          _txn(
            r,
            1000 * (i + 1),
            DateTime(now.year, now.month, now.day - i ~/ 2, 1),
            memo: 'Catatan $i',
          ),
      ]),
    );
    await t.pumpWidget(CatatkuApp(repo: r));
    await t.pump(const Duration(seconds: 2));
    return (r, t.element(find.byType(Shell)));
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await t.pump(const Duration(milliseconds: 250));
    }
  }

  testWidgets('riwayat: cari, pilih banyak, hapus, batalkan', (t) async {
    final (r, c) = await open(t, const Size(390, 844));
    openHistory(c).ignore();
    await settle(t);
    // Hanya baris yang terlihat yang dibangun.
    expect(find.text('Catatan 0'), findsOneWidget);
    expect(find.text('Catatan 39', skipOffstage: false), findsNothing);
    await t.enterText(find.byType(TextField), 'catatan 39');
    await settle(t);
    expect(find.text('Catatan 39'), findsOneWidget);
    await t.longPress(find.text('Catatan 39'));
    await settle(t);
    expect(find.text('1 dipilih'), findsOneWidget);
    await t.tap(find.text('Hapus'));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Hapus'));
    await settle(t);
    expect(r.allTxns, hasLength(39));
    await t.tap(find.text('Batalkan'));
    await settle(t);
    expect(r.allTxns, hasLength(40));
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('kilas balik: semua halaman bisa dibuka di layar kecil', (
    t,
  ) async {
    final (r, c) = await open(t, const Size(320, 568));
    // Tahun dengan catatan contoh terbanyak: di awal Januari tahun ini masih
    // kosong, jadi kilas baliknya hanya satu halaman.
    final per = <int, int>{};
    for (final x in r.allTxns) {
      per[x.occurredAt.year] = (per[x.occurredAt.year] ?? 0) + 1;
    }
    final year = per.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    openRecap(c, year: year).ignore();
    await settle(t);
    for (var i = 0; i < 5; i++) {
      await t.tap(find.text('Lanjut'));
      await settle(t);
    }
    expect(find.text('Simpan atau bagikan'), findsOneWidget);
    expect(find.byType(RecapScreen), findsOneWidget);
    await t.tap(find.byTooltip('Tutup'));
    await settle(t);
    expect(find.byType(RecapScreen), findsNothing);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('pengaturan: pencarian menyaring baris dan bagian', (t) async {
    await open(t, const Size(390, 844));
    t.state<ShellState>(find.byType(Shell)).go(4);
    await settle(t);
    await t.enterText(find.byType(TextField).last, 'zakat');
    await settle(t);
    expect(find.text('Kalkulator zakat'), findsOneWidget);
    expect(find.text('Gaya tema'), findsNothing);
    expect(find.text('Pengingat'), findsNothing);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('pengguna lama tanpa penanda perkenalan terbuka tanpa galat', (
    t,
  ) async {
    final r = (await t.runAsync(_repo))!;
    r.settings.onboarded = false;
    await t.pumpWidget(CatatkuApp(repo: r));
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);
    expect(r.settings.onboarded, isTrue);
    await t.pump(const Duration(seconds: 6));
  });
}
