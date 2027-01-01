// Level belanja: golongan, julukan, laporan akhir bulan, dan pengingatnya.
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/reminders.dart';
import 'package:catatku/domain/spend_level.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:catatku/core/scope.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/sheets/level_sheet.dart';
import 'package:catatku/ui/widgets/level_badge.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  late Repository r;
  final now = DateTime(2026, 12, 26);
  var n = 0;

  Future<void> add(DateTime at, int amount, {bool income = false}) => r.upsert(
    Txn(
      id: 't${n++}',
      bookId: r.books.first.id,
      kind: income ? TxKind.income : TxKind.expense,
      amount: amount,
      occurredAt: at,
    ),
  );
  Future<void> spend(int year, int month, int total, {int notes = 5}) async {
    for (var i = 0; i < notes; i++) {
      await add(DateTime(year, month, 1 + i), total ~/ notes);
    }
  }

  setUpAll(() => initializeDateFormatting('id_ID'));

  setUp(() async {
    r = await Repository.open(
      () => newDatabaseFactoryMemory().openDatabase('t.db'),
    );
    for (final t in r.allTxns.toList()) {
      await r.remove(t);
    }
  });

  test('batas level dari bagian pemasukan', () {
    SpendLevel of(double v) => spendLevelOf(v, SpendBasis.income);
    expect(of(.6), SpendLevel.master);
    expect(of(.61), SpendLevel.saver);
    expect(of(.8), SpendLevel.saver);
    expect(of(.9), SpendLevel.balanced);
    expect(of(1), SpendLevel.spender);
    expect(of(1.01), SpendLevel.leaking);
    expect(SpendLevel.master.step, 5);
    expect({for (final l in SpendLevel.values) l.nick}.length, 5);
  });

  test('bulan selesai: level, sisa ruang, dan cara naik', () async {
    await add(DateTime(2026, 11), 10000000, income: true);
    await spend(2026, 11, 8500000);
    final x = spendReport(r, -1, now);
    expect(x.running, isFalse);
    expect(x.level, SpendLevel.balanced);
    expect(x.room, 500000);
    expect(x.toClimb, 500000);
  });

  test('catatan terlalu sedikit tidak dinilai', () async {
    await add(DateTime(2026, 11), 10000000, income: true);
    await spend(2026, 11, 100000, notes: 4);
    expect(spendReport(r, -1, now).level, isNull);
  });

  test('tanpa pemasukan dibandingkan rata-rata, bulan setengah jalan '
      'tidak ikut', () async {
    // September baru dicatat mulai tanggal 20: bukan patokan yang adil.
    for (var i = 0; i < 5; i++) {
      await add(DateTime(2026, 9, 20 + i), 10000);
    }
    expect(spendReport(r, -2, now).level, isNull);
    await spend(2026, 10, 1000000);
    await spend(2026, 11, 1250000);
    final x = spendReport(r, -1, now);
    expect(x.basis, SpendBasis.average);
    expect(x.base, 1000000);
    expect(x.level, SpendLevel.spender);
  });

  test('buku usaha dan uang kantor tidak ikut', () async {
    await add(DateTime(2026, 11), 10000000, income: true);
    await spend(2026, 11, 5000000);
    final shop = Book(id: 'usaha', name: 'Toko')..business = true;
    await r.upsert(shop);
    await r.upsert(
      Txn(
        id: 'stok',
        bookId: 'usaha',
        kind: TxKind.expense,
        amount: 90000000,
        occurredAt: DateTime(2026, 11, 3),
      ),
    );
    await r.upsert(
      Txn(
        id: 'kantor',
        bookId: r.books.first.id,
        kind: TxKind.expense,
        amount: 90000000,
        occurredAt: DateTime(2026, 11, 3),
      )..reimburse = 1,
    );
    final x = spendReport(r, -1, now);
    expect(x.spent, 5000000);
    expect(x.level, SpendLevel.master);
  });

  test('musim laporan: hari terakhir sampai seminggu berikutnya', () {
    expect(spendReportSeason(DateTime(2026, 12, 30)), isNull);
    expect(spendReportSeason(DateTime(2026, 12, 31, 20)), 0);
    expect(spendReportSeason(DateTime(2027, 1, 7)), -1);
    expect(spendReportSeason(DateTime(2027, 1, 8)), isNull);
    // Bulan keuangan mulai tanggal 25.
    expect(spendReportSeason(DateTime(2026, 12, 24), monthStart: 25), 0);
    expect(spendReportSeason(DateTime(2026, 12, 25), monthStart: 25), -1);
  });

  test('pengingat jam 19 di hari terakhir, lepas dari pengingat tagihan', () {
    final p = planReminders(
      settings: Settings()..remindBills = false,
      rules: const [],
      debts: const [],
      levelReports: spendReportDays(now),
      money: (v) => '$v',
      now: now,
    );
    expect(
      [for (final x in p) x.at],
      [DateTime(2026, 12, 31, 19), DateTime(2027, 1, 31, 19)],
    );
    expect(p.first.key, 'level:2026-12-31');
  });

  testWidgets('laporan di Beranda bisa ditutup dan dibuka lengkap', (t) async {
    t.view.physicalSize = const Size(390, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final today = DateTime.now();
    await t.runAsync(() async {
      await add(DateTime(today.year, today.month - 1), 10000000, income: true);
      await spend(today.year, today.month - 1, 12000000);
      r.settings.onboarded = true;
    });
    await t.pumpWidget(CatatkuApp(repo: r));
    await t.pump(const Duration(seconds: 2));
    final c = t.element(find.byType(Shell));
    final first = DateTime(today.year, today.month);
    final card = levelBanner(c, first)! as LevelCard;
    expect(card.title, 'Dompet Bocor');
    expect(card.step, 1);
    // Di tengah bulan tidak ada ajakan.
    expect(levelBanner(c, DateTime(today.year, today.month, 15)), isNull);

    card.onTap!();
    for (var i = 0; i < 3; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
    // Di awal bulan kartunya juga sudah tampil di Beranda di belakang lembar.
    final onHome = levelBanner(c, today) == null ? 0 : 1;
    expect(find.text('Dompet Bocor'), findsNWidgets(2 + onHome));
    expect(find.text('Tekor'), findsOneWidget);
    expect(find.textContaining('membawamu ke Tukang Jajan'), findsOneWidget);
    await t.tap(find.byTooltip('Bulan berikutnya'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Belum bisa dinilai'), findsOneWidget);

    await t.runAsync(() async => card.onClose!());
    expect(levelBanner(c, first), isNull);
    expect(c.repo.settings.levelHidden, isNotEmpty);
    await t.pump(const Duration(seconds: 1));
  });
}
