// v1.43: Beranda menjawab "boleh belanja berapa hari ini", tagihan dibayar
// langsung, dan tampilan kosong tidak mengarang cerita.
import 'dart:async';

import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/net_worth.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/sheets/debt_sheets.dart';
import 'package:catatku/ui/sheets/recurring_sheets.dart';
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

  group('jatah hari ini', () {
    final now = DateTime(2026, 12, 22, 20);
    final cur = DateRange(
      DateTime(2026, 12),
      DateTime(2026, 12, 31, 23, 59, 59),
    );
    final prev = DateRange(
      DateTime(2026, 11),
      DateTime(2026, 11, 30, 23, 59, 59),
    );
    var n = 0;
    Txn tx(TxKind k, int amount, int day, {String? rule, String? debt}) => Txn(
      id: '${n++}',
      bookId: 'b',
      kind: k,
      amount: amount,
      occurredAt: DateTime(2026, 12, day, 10),
      recurringId: rule,
      extra: debt == null ? null : {'debt_id': debt},
    );
    MonthInsight ins(List<Txn> l, {int reserved = 0, int? budget}) =>
        monthInsight(l, cur, prev, now, reserved: reserved, budget: budget);

    test('sisa uang dibagi sisa hari, dikurangi belanja hari ini', () {
      final i = ins([
        tx(TxKind.income, 1000000, 1),
        tx(TxKind.expense, 300000, 5),
        tx(TxKind.expense, 40000, 22),
      ], reserved: 100000);
      // (1.000.000 - 300.000 - 100.000) / 10 hari
      expect(i.todayQuota, 60000);
      expect(i.spentToday, 40000);
      expect(i.todayLeft, 20000);
    });

    test('tagihan dan cicilan yang dibayar hari ini tidak memakan jatah', () {
      final before = ins([tx(TxKind.income, 1000000, 1)], reserved: 500000);
      final after = ins([
        tx(TxKind.income, 1000000, 1),
        tx(TxKind.expense, 300000, 22, rule: 'sewa'),
        tx(TxKind.expense, 200000, 22, debt: 'motor'),
      ]);
      expect(before.todayLeft, 50000);
      expect(after.todayLeft, 50000);
    });

    test('lewat jatah: minus, dan besok menyesuaikan', () {
      final i = ins([
        tx(TxKind.income, 1000000, 1),
        tx(TxKind.expense, 190000, 22),
      ]);
      expect(i.todayQuota, 100000);
      expect(i.todayLeft, -90000);
      expect(i.tomorrowQuota, 90000);
    });

    test('tanpa uang yang bisa dibagi tidak ada jatah', () {
      expect(ins([]).todayQuota, 0);
      expect(ins([tx(TxKind.income, 100, 1)], reserved: 200).todayQuota, 0);
      expect(ins([], budget: 500000).todayQuota, 50000);
    });
  });

  test('hari tanpa belanja: tanpa catatan tidak ada yang dihitung', () {
    final ns = noSpend(const [], DateTime(2026, 12, 26));
    expect(ns.empty, isTrue);
    expect(ns.days, isEmpty);
    expect(ns.streak, 0);
  });

  late Repository r;
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
  }

  Future<void> open(
    WidgetTester t, {
    int tab = 0,
    bool samples = false,
    double text = 1,
  }) async {
    t.view.physicalSize = const Size(390, 3400);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    r = (await t.runAsync(() async {
      final r = await Repository.open(
        () => newDatabaseFactoryMemory().openDatabase('t.db'),
      );
      if (!samples) await r.removeSamples();
      return r;
    }))!;
    r.settings.onboarded = true;
    await t.pumpWidget(CatatkuApp(repo: r));
    t.state<ShellState>(find.byType(Shell)).go(tab);
    await settle(t);
  }

  testWidgets('pengguna baru: kartu kosong ringkas dan jujur', (t) async {
    await open(t);
    expect(find.text('Hari ini sudah ada belanja'), findsNothing);
    // Kartu kosongnya sudah punya tombol catat sendiri.
    expect(find.text('Ketuk + untuk mencatat'), findsNothing);
    t.state<ShellState>(find.byType(Shell)).go(2);
    await settle(t);
    // Tidak ada ajakan besar yang berulang di tiap bagian.
    expect(find.byType(EmptyState), findsNothing);
    t.state<ShellState>(find.byType(Shell)).go(1);
    await settle(t);
    expect(find.text('Kapan uang keluar?'), findsNothing);
    expect(find.text('Daftar transaksi'), findsNothing);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Beranda: angka utama jatah hari ini', (t) async {
    await open(t);
    final now = DateTime.now();
    await t.runAsync(
      () => r.upsert(
        Txn(
          id: 'gaji',
          bookId: r.defaultBookId,
          kind: TxKind.income,
          amount: 31000000,
          occurredAt: now,
        ),
      ),
    );
    await settle(t);
    expect(find.text('Boleh belanja hari ini'), findsOneWidget);
    await t.runAsync(
      () => r.upsert(
        Txn(
          id: 'hp',
          bookId: r.defaultBookId,
          kind: TxKind.expense,
          amount: 31000001,
          occurredAt: now,
        ),
      ),
    );
    await settle(t);
    expect(find.text('Lewat jatah hari ini'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('huruf besar: petunjuk tidak menutupi pintasan', (t) async {
    await open(t, text: 1.5, samples: true);
    expect(find.text('Ketuk + untuk mencatat'), findsNothing);
    final a = t.getTopLeft(find.text('Cepat')).dy;
    final b = t.getTopLeft(find.text('Semua').first).dy;
    expect(b, greaterThan(a + 40));
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Perlu diurus: bayar cicilan langsung', (t) async {
    await open(t);
    final now = DateTime.now();
    final debt = Debt(id: 'motor', person: 'Leasing', amount: 1200000)
      ..tenor = 12
      ..installment = 100000
      ..payDay = 1
      ..startDate = DateTime(now.year, now.month - 2);
    await t.runAsync(() => r.upsert(debt));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Bayar'));
    await settle(t);
    expect(find.text('Bayar cicilan ke-1'), findsOneWidget);
    final before = r.allTxns.length;
    await t.tap(
      find.descendant(
        of: find.byType(DebtPaySheet),
        matching: find.text('Bayar'),
      ),
    );
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await settle(t);
    expect(find.byType(DebtPaySheet), findsNothing);
    expect(r.debt('motor')!.paid, 100000);
    expect(r.allTxns.length, before + 1);
    expect(r.allTxns.first.extra['debt_id'], 'motor');
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Tagihan & langganan satu halaman, per bulan atau tahun', (
    t,
  ) async {
    await open(t);
    final now = DateTime.now();
    await t.runAsync(
      () => r.upsertAll([
        RecurringRule(
          id: 'net',
          bookId: r.defaultBookId,
          kind: TxKind.expense,
          amount: 100000,
          memo: 'Internet',
          nextDate: DateTime(now.year, now.month, now.day + 9),
        ),
      ]),
    );
    final ctx = t.element(find.byType(Shell));
    unawaited(openBills(ctx));
    await settle(t);
    expect(find.text('Tagihan & langganan'), findsOneWidget);
    expect(find.text('Biaya rutin per bulan'), findsOneWidget);
    await t.tap(find.text('Per tahun'));
    await settle(t);
    expect(find.text('Biaya rutin setahun'), findsOneWidget);
    expect(find.textContaining('1.200.000'), findsWidgets);
    await t.pump(const Duration(seconds: 6));
  });
}
