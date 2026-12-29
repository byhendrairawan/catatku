// Hitung sedekah dari pemasukan.
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/zakat.dart' show nisabPenghasilan2026;
import 'package:catatku/domain/sedekah.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/sheets/sedekah_sheet.dart';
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

Txn _t(
  Repository r,
  TxKind k,
  int v, {
  DateTime? at,
  String? cat,
  String memo = '',
  String? book,
}) => Txn(
  id: newId(),
  bookId: book ?? r.defaultBookId,
  kind: k,
  amount: v,
  categoryId: cat == null ? null : r.byPath(k, cat)!.id,
  accountId: r.accounts.first.id,
  occurredAt: at ?? DateTime.now(),
  memo: memo,
);

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });
  setUp(() => holdCelebrations++);
  tearDown(() => holdCelebrations--);

  test('persen dari pemasukan', () {
    expect(
      [for (final v in sedekahRates) sedekahOf(5000000, v)],
      [125000, 250000, 500000],
    );
    expect(sedekahOf(0, 250), 0);
    expect(sedekahOf(-5, 250), 0);
    expect(sedekahOf(1000000, 0), 0);
  });

  test('yang dihitung: pribadi, bulan ini, bukan zakat', () async {
    final r = await _repo();
    final now = DateTime(2026, 12, 20, 9);
    final shop = Book(id: newId(), name: 'Warung')..business = true;
    await r.upsert(shop);
    const inc = TxKind.income, exp = TxKind.expense;
    await r.upsertAll([
      _t(r, inc, 5000000, at: now),
      _t(r, inc, 900000, at: DateTime(2026, 11, 30)),
      _t(r, inc, 700000, at: now, book: shop.id),
      _t(r, exp, 20000, at: now, cat: 'Zakat & sedekah/Infak & sedekah'),
      _t(r, exp, 3000, at: now, cat: 'Zakat & sedekah/Wakaf'),
      _t(r, exp, 400, at: now, cat: 'Zakat & sedekah'),
      _t(r, exp, 50, at: now, memo: 'Infaq masjid'),
      // Tidak ikut:
      _t(r, exp, 1, at: now, cat: 'Zakat & sedekah/Zakat'),
      _t(r, exp, 1, at: now, cat: 'Zakat & sedekah', memo: 'Zakat maal'),
      _t(r, exp, 1, at: now, cat: 'Zakat & sedekah/Kurban'),
      _t(
        r,
        exp,
        1,
        at: DateTime(2026, 11, 30),
        cat: 'Zakat & sedekah/Infak & sedekah',
      ),
    ]);
    final x = sedekahMonth(r, now);
    expect((x.income, x.given, x.yearIncome), (5000000, 23450, 5900000));
    // Bulan keuangan mengikuti tanggal gajian.
    r.settings.monthStart = 25;
    expect(sedekahMonth(r, now).income, 5900000);
  });

  test('yang wajib: 2,5% mulai dari nisab, atau dihitung setahun', () {
    const n = nisabPenghasilan2026;
    expect(n * 12, 91681728);
    expect(incomeDuty(income: n, nisab: n), (duty: Duty.due, amount: 191004));
    expect(incomeDuty(income: 10000000, nisab: n).amount, 250000);
    expect(incomeDuty(income: n - 1, nisab: n), (duty: Duty.none, amount: 0));
    expect(incomeDuty(income: 0, nisab: n, yearIncome: 100000000), (
      duty: Duty.yearly,
      amount: 2500000,
    ));
    expect(
      incomeDuty(income: 0, nisab: n, yearIncome: 100000000, yearZakat: 1).duty,
      Duty.none,
    );
    expect(
      incomeDuty(income: 0, nisab: n, yearIncome: n * 12 - 1).duty,
      Duty.none,
    );
    expect(incomeDuty(income: 5, nisab: 0, yearIncome: 9).duty, Duty.none);
  });

  test('zakat penghasilan yang sudah dibayar', () async {
    final r = await _repo();
    final now = DateTime(2026, 12, 20, 9);
    Txn e(int v, String cat, [String memo = '']) =>
        _t(r, TxKind.expense, v, at: now, cat: cat, memo: memo);
    await r.upsertAll([
      e(20000, 'Zakat & sedekah/Zakat'),
      e(3000, 'Zakat & sedekah', 'Zakat gaji'),
      // Tidak ikut:
      e(1, 'Zakat & sedekah'),
      e(1, 'Zakat & sedekah/Zakat', 'Zakat maal'),
      e(1, 'Zakat & sedekah/Zakat fitrah'),
      e(1, 'Zakat & sedekah/Infak & sedekah'),
    ]);
    final x = sedekahMonth(r, now);
    expect((x.zakat, x.yearZakat), (23000, 23000));
  });

  Future<Repository> open(
    WidgetTester t, {
    Future<void> Function(Repository)? prepare,
  }) async {
    t.view.physicalSize = const Size(400, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final r = (await t.runAsync(() async {
      final r = await _repo();
      await prepare?.call(r);
      return r;
    }))!;
    await t.pumpWidget(CatatkuApp(repo: r));
    await t.pump(const Duration(seconds: 1));
    showPanel(
      t.element(find.byType(Shell)),
      (_) => const SedekahSheet(),
    ).ignore();
    await _settle(t);
    return r;
  }

  String field(WidgetTester t, String label) => t
      .widget<TextField>(find.widgetWithText(TextField, label))
      .controller!
      .text;

  testWidgets('dari pemasukan bulan ini sampai tercatat', (t) async {
    final r = await open(
      t,
      prepare: (r) => r.upsertAll([
        _t(r, TxKind.income, 5000000),
        _t(r, TxKind.expense, 50000, cat: 'Zakat & sedekah/Infak & sedekah'),
      ]),
    );
    expect(field(t, 'Pemasukan'), '5.000.000');
    // 2,5% = 125.000, dikurangi 50.000 yang sudah diberikan.
    expect(field(t, 'Sedekah sekarang'), '75.000');
    await t.tap(find.text('10%'));
    await _settle(t);
    expect(field(t, 'Sedekah sekarang'), '450.000');
    await t.tap(find.text('Persen lain'));
    await _settle(t);
    await t.enterText(
      find.widgetWithText(TextField, 'Persen dari pemasukan'),
      '3,5',
    );
    await _settle(t);
    expect(field(t, 'Sedekah sekarang'), '125.000');
    // Nominal yang diketik sendiri tidak ditimpa saat pemasukan diubah.
    await t.enterText(
      find.widgetWithText(TextField, 'Sedekah sekarang'),
      '100000',
    );
    await t.enterText(find.widgetWithText(TextField, 'Pemasukan'), '6000000');
    await _settle(t);
    expect(field(t, 'Sedekah sekarang'), '100.000');
    await t.tap(find.text('Catat sedekah'));
    await _settle(t);
    await t.tap(find.text('Uang tunai').last);
    await _settle(t);
    final x = r.allTxns.firstWhere((x) => x.memo == 'Sedekah');
    expect(x.amount, 100000);
    expect(r.catLabel(x.categoryId), 'Zakat & sedekah › Infak & sedekah');
    expect(r.settings.extra['sedekah_rate'], 350);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('wajib zakat: tercatat, lalu tertulis sudah ditunaikan', (
    t,
  ) async {
    final r = await open(
      t,
      prepare: (r) => r.upsert(_t(r, TxKind.income, 10000000)),
    );
    expect(find.text('Wajib dikeluarkan'), findsOneWidget);
    await t.tap(find.text('Dasar aturannya'));
    await _settle(t);
    expect(find.textContaining('SK Ketua BAZNAS'), findsOneWidget);
    await t.tap(find.text('Catat zakat'));
    await _settle(t);
    await t.tap(find.text('Uang tunai').last);
    await _settle(t);
    final x = r.allTxns.firstWhere((x) => x.kind == TxKind.expense);
    expect((x.amount, x.memo), (250000, 'Zakat penghasilan'));
    expect(r.catLabel(x.categoryId), 'Zakat & sedekah › Zakat');
    expect(find.text('Sudah ditunaikan'), findsOneWidget);
    expect(find.text('Catat zakat'), findsNothing);
    // Zakat tidak mengurangi niat sedekah.
    expect(field(t, 'Sedekah sekarang'), '250.000');
    await t.enterText(find.widgetWithText(TextField, 'Pemasukan'), '3000000');
    await _settle(t);
    expect(find.text('Belum wajib'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('tanpa pemasukan: isi sendiri, tombol mati saat nol', (t) async {
    await open(t);
    expect(find.textContaining('Belum ada pemasukan'), findsOneWidget);
    FilledButton button() =>
        t.widget(find.widgetWithText(FilledButton, 'Catat sedekah'));
    expect(button().onPressed, isNull);
    await t.enterText(find.widgetWithText(TextField, 'Pemasukan'), '2000000');
    await _settle(t);
    expect(field(t, 'Sedekah sekarang'), '50.000');
    expect(button().onPressed, isNotNull);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 8));
  });
}
