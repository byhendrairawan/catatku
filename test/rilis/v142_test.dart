// v1.42: jadwal berulang, pembayaran utang, tagihan kartu, dan layar ringkas.
import 'dart:async';

import 'package:catatku/core/icons.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/data/txn_links.dart';
import 'package:catatku/domain/arisan.dart';
import 'package:catatku/domain/bot_summary.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/credit_card.dart';
import 'package:catatku/domain/forecast.dart';
import 'package:catatku/domain/reminders.dart';
import 'package:catatku/domain/vehicle.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/sheets/feature_hub.dart';
import 'package:catatku/ui/sheets/recurring_sheets.dart';
import 'package:catatku/ui/shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

import '../fixtures/surfaces.dart';

Future<Repository> _repo() =>
    Repository.open(() => newDatabaseFactoryMemory().openDatabase('v142.db'));

RecurringRule _rule(DateTime next, {DateTime? until, bool paused = false}) =>
    RecurringRule(id: 'r', bookId: 'b', amount: 50000, nextDate: next)
      ..until = until
      ..paused = paused;

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  test('menghapus cicilan Januari tidak menghapus cicilan Juni', () async {
    final r = await _repo();
    final debt = Debt(
      id: 'd',
      person: 'Bank',
      amount: 1200000,
      kind: DebtKind.owe,
      startDate: DateTime(2026),
    );
    final pays = [
      for (var m = 1; m <= 6; m++)
        Txn(
          id: 't$m',
          bookId: r.defaultBookId,
          kind: TxKind.expense,
          amount: 100000,
          occurredAt: DateTime(2026, m, 5, 10),
          extra: {'debt_id': 'd'},
        ),
    ];
    debt
      ..paid = 600000
      ..payments.addAll([
        for (final t in pays) GoalDeposit(t.occurredAt, t.amount),
      ]);
    await r.upsertAll([debt, ...pays]);
    await deleteTxnLinked(r, r.txn('t1')!);
    final d = r.debt('d')!;
    expect(d.paid, 500000);
    expect([for (final p in d.payments) p.at.month], [2, 3, 4, 5, 6]);
    expect(debtLeftAt(d, DateTime(2026, 5, 31)), 800000);
  });

  test('servis tanpa mengisi km mematikan peringatan menurut km', () {
    final now = DateTime(2026, 12, 26);
    final v = Vehicle(
      id: 'v',
      name: 'Beat',
      odometer: 21000,
      lastServiceAt: DateTime(2026, 6),
      lastServiceKm: 18000,
      serviceKm: 2000,
    );
    expect(vehicleAlerts(v, now).last.overdue, isTrue);
    applyVehicleCost(v, VehicleCost.service, now, null);
    expect(vehicleAlerts(v, now).last.overdue, isFalse);
  });

  group('aturan berulang', () {
    test('berhenti setelah batas tanggal', () {
      final x = _rule(DateTime(2026, 1, 10), until: DateTime(2026, 3, 10));
      expect(dueRecurring(x, DateTime(2026, 12, 1)), hasLength(3));
      expect(x.ended, isTrue);
      expect(dueRecurring(x, DateTime(2027)), isEmpty);
      expect(monthlyCost(x), 0);
    });

    test('yang dijeda tidak mencatat dan tidak dihitung', () {
      final x = _rule(DateTime(2026, 11, 10), paused: true);
      final now = DateTime(2026, 12, 26);
      expect(dueRecurring(x, now), isEmpty);
      expect(x.nextDate, DateTime(2026, 11, 10));
      expect(monthlyCost(x), 0);
      expect(upcomingBills([x], now, days: 90), isEmpty);
      // Dilanjutkan: yang terlewat tidak ikut dicatat.
      x.paused = false;
      skipMissed(x, now);
      expect(x.nextDate, DateTime(2027, 1, 10));
      expect(dueRecurring(x, now), isEmpty);
    });

    test('tagihan mendatang dan perkiraan berhenti di batasnya', () {
      final now = DateTime(2026, 12, 26);
      final x = _rule(DateTime(2027, 1, 10), until: DateTime(2027, 2, 10))
        ..accountId = 'a';
      expect(upcomingBills([x], now, days: 120), hasLength(2));
      final f = forecastBalance(
        accounts: [Account(id: 'a', name: 'Kas', initialBalance: 1000000)],
        txns: const [],
        rules: [x],
        debts: const [],
        now: now,
        days: 120,
        categoryName: (_) => '',
      );
      expect(f.events, hasLength(2));
    });

    test('batas dan jeda ikut tersimpan', () {
      final x = _rule(DateTime(2027), until: DateTime(2027, 6), paused: true);
      final y = RecurringRule.fromJson(x.toJson());
      expect((y.until, y.paused), (DateTime(2027, 6), true));
    });
  });

  group('tagihan kartu kredit', () {
    final card = Account(id: 'k', name: 'BCA', type: AccountType.liability)
      ..statementDay = 20
      ..dueDay = 5;
    Txn buy(String id, int amount, DateTime at) => Txn(
      id: id,
      bookId: 'b',
      kind: TxKind.expense,
      amount: amount,
      accountId: 'k',
      occurredAt: at,
    );
    Txn pay(int amount, DateTime at) => Txn(
      id: 'p',
      bookId: 'b',
      kind: TxKind.transfer,
      amount: amount,
      accountId: 'a',
      toAccountId: 'k',
      occurredAt: at,
    );
    final now = DateTime(2026, 12, 26);
    final txns = [
      buy('1', 300000, DateTime(2026, 12, 10)),
      buy('2', 70000, DateTime(2026, 12, 22)),
    ];

    test('belanja setelah tanggal cetak masuk bulan depan', () {
      final b = cardBills([card], txns, now).single;
      expect((b.amount, b.due), (300000, DateTime(2027, 1, 5)));
    });

    test('dikurangi pembayaran, hilang setelah lunas', () {
      expect(
        cardBills([card], [...txns, pay(100000, now)], now).single.amount,
        200000,
      );
      expect(cardBills([card], [...txns, pay(300000, now)], now), isEmpty);
    });

    test('tanpa tanggal cetak: seluruh pemakaian', () {
      final c = Account(id: 'k', name: 'BCA', type: AccountType.liability)
        ..dueDay = 5;
      expect(cardBills([c], txns, now).single.amount, 370000);
    });

    test('diingatkan sehari sebelumnya dan masuk ringkasan bot', () async {
      final p = planReminders(
        settings: Settings()..remindBills = true,
        rules: const [],
        debts: const [],
        cards: cardBills([card], txns, now),
        money: (v) => 'Rp$v',
        now: now,
      );
      expect(p.single.title, 'Besok jatuh tempo BCA');
      expect(p.single.at, DateTime(2027, 1, 4, 9));
      final r = await _repo();
      await r.upsertAll([Account.fromJson(card.toJson()), ...txns]);
      final bills = buildBotSummary(r, now)['bills'] as List;
      expect(bills.where((b) => b['n'] == 'Tagihan BCA').single['amt'], 300000);
    });
  });

  test('arisan: putaran berikutnya yang belum dibayar', () async {
    final r = await _repo();
    final a = Arisan(
      id: 'a',
      name: 'RT',
      amount: 100000,
      members: ['Aku', 'Ani', 'Budi'],
      startDate: DateTime(2026, 11, 28),
    );
    await r.upsert(a);
    final now = DateTime(2026, 12, 26);
    final due = arisanUnpaid(r, now, DateTime(2027, 1, 20)).single;
    expect((due.round, due.date), (1, DateTime(2026, 12, 28)));
    await payArisan(r, a, 1, r.accounts.first.id, at: now);
    expect(arisanUnpaid(r, now, DateTime(2027, 1, 20)), isEmpty);
  });

  test('semua ikon dan warna di pemilih punya nama', () {
    for (final k in {
      ...categoryIconKeys,
      ...bookIconKeys,
      ...accountIconKeys,
      ...goalIconKeys,
    }) {
      expect(iconLabels[k], isNotNull, reason: k);
    }
    expect(paletteNames.toSet(), hasLength(palette.length));
  });

  group('layar', () {
    late Repository r;
    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 500));
      }
    }

    Future<BuildContext> open(WidgetTester t, {int tab = 0}) async {
      t.view.physicalSize = const Size(390, 2600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      r = (await t.runAsync(_repo))!;
      r.settings.onboarded = true;
      await t.pumpWidget(CatatkuApp(repo: r));
      t.state<ShellState>(find.byType(Shell)).go(tab);
      await settle(t);
      return t.element(find.byType(Shell));
    }

    Future<void> finish(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 10));
    }

    testWidgets('mencari alat di Semua fitur', (t) async {
      final c = await open(t);
      unawaited(openFeatures(c));
      await settle(t);
      final field = find.descendant(
        of: find.byType(FeatureHub),
        matching: find.byType(TextField),
      );
      await t.enterText(field, 'pajak');
      await settle(t);
      expect(find.text('Rekap SPT'), findsOneWidget);
      expect(find.text('Patungan').hitTestable(), findsNothing);
      await t.enterText(field, 'xyz');
      await settle(t);
      expect(find.text('Alat tidak ditemukan'), findsOneWidget);
      await finish(t);
    });

    testWidgets('tanggal mulai yang lewat ditanyakan dulu', (t) async {
      final c = await open(t);
      final now = DateTime.now();
      final x = RecurringRule(
        id: 'lama',
        bookId: r.defaultBookId,
        amount: 25000,
        accountId: r.accounts.first.id,
        nextDate: DateTime(now.year, now.month - 5),
      );
      final before = r.allTxns.length;
      unawaited(showPanelForTest(c, x));
      await settle(t);
      // Jumlah lama tampil dengan titik ribuan.
      expect(find.text('25.000'), findsOneWidget);
      await t.tap(find.text('Simpan'));
      await settle(t);
      expect(find.text('Catat yang sudah lewat?'), findsOneWidget);
      await t.tap(find.text('Mulai berikutnya'));
      await settle(t);
      expect(r.allTxns.length - before, lessThanOrEqualTo(1));
      expect(
        r.recurring.firstWhere((e) => e.id == 'lama').nextDate.isBefore(now),
        isFalse,
      );
      await finish(t);
    });

    testWidgets('Pengaturan: baris terlipat tetap bisa dicari', (t) async {
      await open(t, tab: 4);
      expect(find.text('Gaya ikon'), findsNothing);
      await t.tap(find.text('Ikon, mata uang, getaran, dan suara'));
      await settle(t);
      expect(find.text('Gaya ikon'), findsOneWidget);
      await t.tap(find.text('Ringkas'));
      await settle(t);
      await t.enterText(find.byType(TextField).first, 'gaya');
      await settle(t);
      expect(find.text('Gaya ikon'), findsOneWidget);
      await finish(t);
    });
  });
}

Future<void> showPanelForTest(BuildContext c, RecurringRule x) =>
    Navigator.of(c).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Column(
            children: [Expanded(child: RecurringEditor(existing: x))],
          ),
        ),
      ),
    );
