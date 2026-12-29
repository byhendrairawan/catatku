// Regresi audit v1.37: lembar yang terbuka saat sinkron, PDF panjang, nomor WA.
import 'dart:convert';

import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/platform/invoice_pdf.dart';
import 'package:catatku/platform/report.dart';
import 'package:catatku/ui/sheets/event_sheet.dart';
import 'package:catatku/ui/sheets/invest_editor.dart';
import 'package:catatku/ui/sheets/goal_sheets.dart';
import 'package:catatku/ui/sheets/debt_sheets.dart';
import 'package:catatku/ui/sheets/shop_sheet.dart';
import 'package:catatku/ui/widgets/fx.dart' show holdCelebrations;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

import '../fixtures/surfaces.dart' show loadAppFonts;

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  await r.removeSamples();
  return r;
}

Future<void> _show(WidgetTester t, Repository r, Widget sheet) async {
  // Cukup tinggi supaya tombol simpan tidak perlu digulir.
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    AppScope(
      repo: r,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(body: SingleChildScrollView(child: sheet)),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 300));
}

/// Baris yang sama diubah di perangkat lain, lalu masuk lewat sinkron.
Future<void> _remote<T extends Entity>(
  WidgetTester t,
  Repository r,
  String table,
  T fresh,
) => t.runAsync(() async {
  fresh.updatedAt = DateTime.now().toUtc().add(const Duration(minutes: 1));
  await r.applyRemoteAll([(table, fresh.toJson())]);
});

Future<void> _tap(WidgetTester t, String label) async {
  final f = find.text(label).last;
  await t.ensureVisible(f);
  await t.pump();
  await t.runAsync(() async {
    await t.tap(f);
    await Future<void>.delayed(const Duration(milliseconds: 100));
  });
  await t.pump(const Duration(seconds: 8));
}

Json _copy(Entity e) => jsonDecode(jsonEncode(e.toJson())) as Json;

int _pages(List<int> pdf) =>
    RegExp(r'/Type\s*/Page\b(?!s)').allMatches(latin1.decode(pdf)).length;

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });
  setUp(() => holdCelebrations++);
  tearDown(() => holdCelebrations--);

  group('lembar terbuka saat sinkron', () {
    testWidgets('utang: pembayaran dari perangkat lain tidak hilang', (
      t,
    ) async {
      final r = (await t.runAsync(_repo))!;
      final d = Debt(id: 'd', person: 'Budi', amount: 1000000);
      await t.runAsync(() => r.upsert(d));
      await _show(t, r, DebtEditor(existing: d));
      await _remote(
        t,
        r,
        tDebts,
        Debt.fromJson(_copy(d))
          ..paid = 300000
          ..payments = [GoalDeposit(DateTime(2026, 12, 1), 300000)],
      );
      await _tap(t, 'Simpan');
      expect(r.debt('d')!.paid, 300000);
      expect(r.debt('d')!.payments, hasLength(1));
    });

    testWidgets('target: setoran digabung, dan gagal isi tidak dobel', (
      t,
    ) async {
      final r = (await t.runAsync(_repo))!;
      final g = Goal(
        id: 'g',
        name: 'Haji',
        icon: 'mosque',
        color: 0xFF0CA678,
        target: 1000000,
        saved: 100000,
      );
      await t.runAsync(() => r.upsert(g));
      await _show(t, r, GoalEditor(existing: g));
      await _remote(
        t,
        r,
        tGoals,
        Goal.fromJson(_copy(g))
          ..saved = 150000
          ..deposits = [GoalDeposit(DateTime(2026, 12, 1), 50000)],
      );
      final fields = find.byType(TextField);
      await t.enterText(fields.at(2), '120000');
      await t.enterText(fields.at(0), '');
      await _tap(t, 'Simpan'); // ditolak: nama kosong
      expect(find.text('Isi nama dan jumlah target'), findsOneWidget);
      // Pewaktunya dibuat di runAsync, jadi pemberitahuannya ditutup sendiri.
      t
          .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
          .removeCurrentSnackBar();
      await t.pump();
      await t.enterText(fields.at(0), 'Haji');
      await _tap(t, 'Simpan');
      final now = r.goals.single;
      expect(now.saved, 170000);
      expect(now.deposits.map((x) => x.amount), [50000, 20000]);
    });

    testWidgets('daftar belanja: barang baru tetap ada', (t) async {
      final r = (await t.runAsync(_repo))!;
      final l = ShopList(id: 'l', name: 'Pasar', items: [ShopItem('Beras')]);
      await t.runAsync(() => r.upsert(l));
      await _show(t, r, const ShopItemEditor('l', 0));
      await _remote(
        t,
        r,
        tShopLists,
        ShopList.fromJson(_copy(l))
          ..items = [ShopItem('Telur'), ShopItem('Beras')],
      );
      await t.enterText(find.byType(TextField).at(1), '75000');
      await _tap(t, 'Simpan');
      final now = r.byId(tShopLists, 'l')! as ShopList;
      expect(now.items.map((x) => (x.name, x.price)), [
        ('Telur', 0),
        ('Beras', 75000),
      ]);
    });

    testWidgets('acara: pos dari perangkat lain tetap ada', (t) async {
      final r = (await t.runAsync(_repo))!;
      final e = EventPlan(
        id: 'e',
        name: 'Nikah',
        items: [EventItem('a', 'Katering', 0)],
      );
      await t.runAsync(() => r.upsert(e));
      await _show(t, r, const EventItemSheet('e', 'a'));
      await _remote(
        t,
        r,
        tEvents,
        EventPlan.fromJson(_copy(e))
          ..items = [EventItem('a', 'Katering', 0), EventItem('b', 'Tenda', 5)],
      );
      await t.enterText(find.byType(TextField).at(1), '9000');
      await _tap(t, 'Simpan');
      final now = r.byId(tEvents, 'e')! as EventPlan;
      expect(now.items.map((x) => (x.name, x.plan)), [
        ('Katering', 9000),
        ('Tenda', 5),
      ]);
    });

    testWidgets('investasi: pembelian dari perangkat lain tetap ada', (
      t,
    ) async {
      final r = (await t.runAsync(_repo))!;
      final i = Investment(id: 'i', name: 'Antam');
      await t.runAsync(() => r.upsert(i));
      await _show(t, r, InvestmentEditor(existing: i));
      await _remote(
        t,
        r,
        tInvestments,
        Investment.fromJson(_copy(i))
          ..trades = [
            InvestTrade(
              id: 't',
              kind: TradeKind.buy,
              at: DateTime(2026, 12, 1),
              qty: 1,
              amount: 1000000,
            ),
          ],
      );
      await _tap(t, 'Simpan');
      expect(r.investment('i')!.trades, hasLength(1));
    });
  });

  testWidgets('nota dan laporan panjang tetap jadi PDF', (t) async {
    await t.runAsync(() async {
      final r = await _repo();
      final long = await buildInvoicePdf(
        r,
        Invoice(
          id: 'n',
          bookId: r.defaultBookId,
          number: 'INV-1',
          date: DateTime(2026, 12, 1),
          lines: [
            for (var i = 0; i < 80; i++)
              InvoiceLine(name: 'Barang $i', price: 1000),
          ],
        ),
      );
      expect(_pages(long), greaterThan(1));
      await r.upsertAll([
        for (var i = 0; i < 1500; i++)
          Txn(
            id: 'x$i',
            bookId: r.defaultBookId,
            kind: TxKind.expense,
            amount: 1000 + i,
            accountId: r.accounts.first.id,
            occurredAt: DateTime(2026, 11, 1 + i % 30),
            memo: 'Catatan $i',
          ),
      ]);
      final report = await buildReport(
        r,
        DateRange(DateTime(2026, 11), DateTime(2026, 11, 30)),
        title: 'November',
      );
      expect(_pages(report), greaterThan(20));
    });
  });

  test('nomor WhatsApp dalam berbagai penulisan', () {
    for (final s in [
      '0812-3456-789',
      '812 3456 789',
      '+62 812 3456 789',
      '+62 0812 3456 789',
      '62812 3456 789',
    ]) {
      expect(waNumber(s), '628123456789', reason: s);
    }
    expect(waNumber('+81 90 1234 5678'), '819012345678');
    expect(waNumber('+60 12 345 6789'), '60123456789');
  });
}
