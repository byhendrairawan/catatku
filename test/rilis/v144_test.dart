// v1.44: Rencana dibuka dengan jadwal uang, satu daftar bertanggal untuk semua
// yang harus dibayar.
import 'package:catatku/ui/widgets/common.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/schedule.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/sheets/goal_sheets.dart';
import 'package:catatku/ui/sheets/debt_sheets.dart';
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

  RecurringRule rule(String id, DateTime next, {TxKind? kind}) => RecurringRule(
    id: id,
    bookId: 'b',
    kind: kind ?? TxKind.expense,
    amount: 100,
    memo: id,
    nextDate: next,
  );

  test('jadwal uang: semua sumber, urut tanggal, tanpa piutang', () async {
    final now = DateTime(2026, 12, 26, 10);
    final r = Repository(null);
    await seedDefaults(r);
    final card =
        Account(
            id: 'kartu',
            name: 'Kartu',
            type: AccountType.liability,
            initialBalance: -700,
          )
          ..dueDay = 10
          ..statementDay = 20;
    await r.upsertAll([
      card,
      rule('internet', DateTime(2026, 12, 29)),
      rule('dijeda', DateTime(2026, 12, 29))..paused = true,
      rule('gaji', DateTime(2026, 12, 28), kind: TxKind.income),
      rule('jauh', DateTime(2027, 3)),
      // Dua cicilan: 5 Des lewat tempo dan sudah dicicil 60, 5 Jan utuh.
      Debt(id: 'motor', person: 'Leasing', amount: 300, paid: 160)
        ..tenor = 3
        ..installment = 100
        ..payDay = 5
        ..startDate = DateTime(2026, 10, 5),
      Debt(id: 'budi', person: 'Budi', amount: 500, due: DateTime(2027)),
      Debt(
        id: 'ani',
        person: 'Ani',
        amount: 900,
        kind: DebtKind.lend,
        due: DateTime(2027),
      ),
    ]);
    final due = moneySchedule(r, now);
    expect(
      [
        for (final d in due)
          switch (d) {
            BillDue(:final rule) => rule.id,
            DebtDue(:final debt, :final number) => '${debt.id} $number',
            CardDue(:final account) => account.id,
            ArisanPayDue(:final arisan) => arisan.id,
          },
      ],
      ['motor 2', 'internet', 'budi null', 'motor 3', 'kartu'],
    );
    expect(due.map((d) => d.amount), [40, 100, 500, 100, 700]);
    expect(due.where((d) => d.lateAt(now)).length, 1);
  });

  late Repository r;
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
  }

  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 3400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    r = (await t.runAsync(
      () => Repository.open(
        () => newDatabaseFactoryMemory().openDatabase('t.db'),
      ),
    ))!;
    r.settings.onboarded = true;
    await t.pumpWidget(CatatkuApp(repo: r));
    t.state<ShellState>(find.byType(Shell)).go(2);
    await settle(t);
  }

  testWidgets('Rencana: angka utama sama dengan jumlah jadwalnya', (t) async {
    await open(t);
    final due = moneySchedule(r, DateTime.now());
    expect(due, isNotEmpty);
    expect(find.textContaining('Harus dibayar sampai'), findsOneWidget);
    expect(
      t.widget<HeroCard>(find.byType(HeroCard)).amount,
      due.fold(0, (a, d) => a + d.amount),
    );
    expect(find.textContaining('${due.length} pembayaran'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('bagian lain dibuka dan ditutup di tempat', (t) async {
    await open(t);
    expect(find.byType(GoalGrid), findsNothing);
    await t.tap(find.text('Target tabungan'));
    await settle(t);
    expect(find.byType(GoalGrid), findsOneWidget);
    await t.tap(find.text('Target tabungan'));
    await settle(t);
    expect(find.byType(GoalGrid), findsNothing);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('cicilan dibayar dari jadwal', (t) async {
    await open(t);
    await t.tap(find.textContaining('Cicilan ').first);
    await settle(t);
    expect(find.byType(DebtPaySheet), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });
}
