// Fitur v1.59: rekap SPT menurut tabel Coretax, hitungan pajak, dan neraca.
import 'package:catatku/core/format.dart';
import 'package:catatku/data/asset_ops.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/data/txn_links.dart';
import 'package:catatku/domain/asset.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/reminders.dart';
import 'package:catatku/domain/tax_calc.dart';
import 'package:catatku/domain/tax_codes.dart';
import 'package:catatku/domain/tax_recap.dart';
import 'package:catatku/main.dart';
import 'package:catatku/platform/tax_pdf.dart';
import 'package:catatku/platform/tax_xlsx.dart';
import 'package:catatku/ui/screens/business_screen.dart';
import 'package:catatku/ui/sheets/asset_sheets.dart';
import 'package:catatku/ui/sheets/tax_sheet.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/common.dart' show showPanel;
import 'package:catatku/ui/widgets/fx.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' hide Finder;

import '../fixtures/surfaces.dart';

Future<Repository> _repo() async {
  final r = Repository(null);
  await seedDefaults(r);
  return r;
}

Txn _in(Repository r, String cat, int v, DateTime at, {String? book}) => Txn(
  id: newId(),
  bookId: book ?? r.defaultBookId,
  kind: TxKind.income,
  amount: v,
  categoryId: r.byPath(TxKind.income, cat)!.id,
  accountId: r.accounts.first.id,
  occurredAt: at,
);

TaxSection _part(TaxRecap x, TaxTable t) =>
    x.assets.firstWhere((s) => s.table == t);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });
  setUp(() => holdCelebrations++);
  tearDown(() => holdCelebrations--);

  group('hitungan pajak', () {
    test('PTKP tiap status', () {
      expect(ptkpOf('TK/0', 2026), 54000000);
      expect(ptkpOf('TK/3', 2026), 67500000);
      expect(ptkpOf('K/0', 2026), 58500000);
      expect(ptkpOf('K/3', 2026), 72000000);
      expect(ptkpOf('K/I/0', 2026), 112500000);
      expect(ptkpOf('K/I/3', 2026), 126000000);
    });

    test('lapisan tarif tepat di batasnya', () {
      final r = taxRulesOf(2026);
      int tax(int v) => taxLayers(v, r).fold(0, (a, l) => a + l.$3);
      expect(tax(0), 0);
      expect(tax(60000000), 3000000);
      expect(tax(250000000), 31500000);
      expect(tax(500000000), 94000000);
      expect(tax(5000000000), 1444000000);
      expect(tax(6000000000), 1794000000);
    });

    test('karyawan: biaya jabatan, iuran, PTKP, dan kredit pajak', () {
      // Rp120 juta - 6 juta - 2,4 juta - 54 juta = 57,6 juta x 5%.
      final x = taxCalc(
        year: 2026,
        ptkp: 'TK/0',
        gross: 120000000,
        pension: 2400000,
        withheld: 3000000,
      );
      expect((x.jobCost, x.taxable, x.tax), (6000000, 57600000, 2880000));
      expect(x.due, -120000);
      // Bekerja 3 bulan: biaya jabatan paling banyak Rp1,5 juta.
      expect(
        taxCalc(year: 2026, ptkp: 'TK/0', gross: 90000000, months: 3).jobCost,
        1500000,
      );
    });

    test('norma, zakat, pembulatan ribuan, dan tidak pernah minus', () {
      final x = taxCalc(
        year: 2026,
        ptkp: 'TK/0',
        free: 200000000,
        norm: 5050,
        zakat: 1000500,
      );
      expect(x.freeNet, 101000000);
      expect(x.taxable, 45999000);
      final small = taxCalc(
        year: 2026,
        ptkp: 'K/3',
        gross: 10000000,
        zakat: 99999999,
      );
      expect((small.taxable, small.tax), (0, 0));
      expect(small.zakat, small.net, reason: 'zakat tidak membuat rugi');
    });
  });

  group('rekap', () {
    test('tiap barang masuk tabel Coretax yang benar', () {
      final want = {
        'phone': ('0708', TaxTable.other),
        'laptop': ('0708', TaxTable.other),
        'furniture': ('0709', TaxTable.other),
        'jewelry': ('0702', TaxTable.other),
        'motor': ('0402', TaxTable.movable),
        'car': ('0403', TaxTable.movable),
        'house': ('0502', TaxTable.property),
        'land': ('0501', TaxTable.property),
      };
      for (final MapEntry(:key, :value) in want.entries) {
        final a = OwnedAsset(id: 'x', name: 'X', kind: key, cost: 1);
        expect((taxCodeOf(a), taxTableOf(taxCodeOf(a))), value, reason: key);
      }
      for (final k in assetKinds) {
        expect(taxCodes, contains(k.tax));
      }
      // Kode harta tidak bisa dipakai untuk utang.
      final d = Debt(id: 'd', person: 'A', amount: 1)..taxCode = '0101';
      expect(taxTableOf(taxCodeOf(d)), TaxTable.debt);
      expect(taxCodeChoices(d), ['101', '102', '103', '109']);
    });

    test('jenis penghasilan: tebakan, induk, dan pilihan sendiri', () async {
      final r = await _repo();
      String id(String p) => r.byPath(TxKind.income, p)!.id;
      expect(taxKindOf(r, id('Gaji')), TaxKind.job);
      expect(taxKindOf(r, id('Penjualan')), TaxKind.trade);
      expect(taxKindOf(r, id('Penjualan/Jual barang bekas')), TaxKind.none);
      final c = r.category(id('Gaji'))!..extra['tax_kind'] = 'exempt';
      await r.upsert(c);
      expect(taxKindOf(r, c.id), TaxKind.exempt);
    });

    test('omzet usaha dan pribadi digabung untuk batas Rp500 juta', () async {
      final r = await _repo();
      final shop = Book(id: 'toko', name: 'Toko')..business = true;
      await r.upsertAll([
        shop,
        Invoice(
          id: 'n1',
          bookId: 'toko',
          kind: InvoiceKind.sale,
          number: '1',
          date: DateTime(2025, 3, 5),
          lines: [InvoiceLine(name: 'A', price: 400000000)],
        ),
        _in(r, 'Penjualan', 300000000, DateTime(2025, 4, 2)),
      ]);
      final x = taxRecap(r, 2025, DateTime(2026, 2));
      expect((x.turnover[2], x.turnover[3]), (400000000, 300000000));
      // 700 juta - 500 juta, setengah persen, semuanya di April.
      final y = taxResult(x, r.taxYear(2025));
      expect((y.umkm[2].tax, y.umkm[3].tax), (0, 1000000));
      // Nota yang belum dibayar menjadi piutang usaha.
      final claim = _part(x, TaxTable.receivable).rows.single;
      expect((claim.code, claim.value), ('0201', 400000000));
    });

    test('hanya zakat yang mengurangi, isian sendiri menang', () async {
      final r = await _repo();
      final cats = r
          .categoriesOf(TxKind.expense)
          .where((c) => c.name.toLowerCase().startsWith('zakat'));
      expect(cats, isNotEmpty);
      await r.upsertAll([
        _in(r, 'Gaji', 120000000, DateTime(2025, 1, 5)),
        for (final c in cats)
          Txn(
            id: newId(),
            bookId: r.defaultBookId,
            kind: TxKind.expense,
            amount: 100,
            categoryId: c.id,
            occurredAt: DateTime(2025, 2),
          ),
      ]);
      final x = taxRecap(r, 2025, DateTime(2026, 2));
      expect(x.zakat, lessThan(100 * cats.length + 1));
      final t = r.taxYear(2025);
      expect(taxResult(x, t).jobCost, 6000000);
      t.figures['gross'] = 60000000;
      await r.upsert(t);
      expect(taxResult(x, r.taxYear(2025)).jobCost, 3000000);
      final back = entityFromJson(tTaxYears, t.toJson()) as TaxYear;
      expect(back.id, TaxYear.idOf(2025));
      expect(back.figures, {'gross': 60000000});
    });

    test('cicilan: sisa tahun lalu dan pokok tanpa bunga', () {
      final d =
          Debt(
              id: 'k',
              person: 'Bank',
              amount: 24 * 1100000,
              paid: 20 * 1100000,
              startDate: DateTime(2025, 1, 10),
            )
            ..tenor = 24
            ..installment = 1100000
            ..payDay = 10;
      final now = DateTime(2026, 9, 15);
      final close = DateTime(2025, 12, 31);
      final left = debtLeftAt(d, close, now: now);
      expect(left, greaterThan(d.remaining));
      expect(principalLeftAt(d, close, now: now), left);
      d.principal = 22000000;
      final owed = principalLeftAt(d, close, now: now);
      expect(owed, lessThan(left));
      expect(owed, greaterThan(left * 22000000 ~/ d.amount));
    });

    test('hal janggal ditunjukkan beserta barisnya', () async {
      final r = await _repo();
      await r.upsertAll([
        _in(r, 'Gaji', 1000, DateTime(2025, 1, 5)),
        Vehicle(id: 'v', name: 'Vario'),
        Debt(id: 'd', person: 'Bank', amount: 12000, startDate: DateTime(2025))
          ..tenor = 12
          ..installment = 1000,
      ]);
      final now = DateTime(2025, 1, 20);
      final x = taxRecap(r, 2025, now);
      final g = taxGrowth(taxRecap(r, 2024, now), x);
      final names = [for (final i in taxIssues(x, r.taxYear(2025), g)) i.title];
      expect(names, contains('1 harta belum ada nilainya'));
      expect(names, contains('1 cicilan masih termasuk bunga'));
      expect(names, contains('Angka bukti potong belum diisi'));
    });

    test('Excel memakai kolom Coretax, PDF tetap jadi', () async {
      final r = await _repo();
      await r.upsertAll([
        _in(r, 'Gaji', 9000000, DateTime(2025, 1, 5)),
        OwnedAsset(
          id: 'h',
          name: 'Rumah',
          kind: 'house',
          cost: 700000000,
          boughtAt: DateTime(2019, 5),
          trend: AssetTrend.flat,
        )..taxInfo = {'Alamat': 'Jl. Mawar 1', 'Nomor sertifikat': ' '},
      ]);
      final x = taxRecap(r, 2025, DateTime(2026, 2));
      final t = r.taxYear(2025), m = Money(r.settings);
      final s = taxSheets(
        x,
        t,
        m,
      ).firstWhere((s) => s.name == 'Harta tidak bergerak');
      expect([for (final c in s.rows[0]) c.value], TaxTable.property.columns);
      expect(
        [for (final c in s.rows[1]) c.value],
        [
          '0502', 'Rumah', 'Jl. Mawar 1', null, null, null, null, //
          2019, 700000000, 700000000,
        ],
      );
      expect(buildTaxXlsx(x, t, m).take(2), 'PK'.codeUnits);
      final pdf = await buildTaxPdf(x, t, m);
      expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    });
  });

  group('aset', () {
    test('mengubah uang jual ikut mengubah harga jual barang', () async {
      final r = await _repo();
      final a = OwnedAsset(
        id: 'h',
        name: 'HP',
        kind: 'phone',
        cost: 5000,
        boughtAt: DateTime(2025),
      );
      await r.upsert(a);
      await releaseAsset(
        r,
        a,
        at: DateTime(2026, 5, 1),
        price: 3000,
        accountId: r.accounts.first.id,
      );
      final t = r.txn(a.saleTxnId!)!;
      final before = Txn.fromJson(t.toJson());
      t
        ..amount = 2500
        ..occurredAt = DateTime(2026, 5, 3, 9);
      await r.upsert(t);
      await syncReimburseAfterEdit(r, t, before: before);
      final b = r.asset('h')!;
      expect((b.soldFor, b.endedAt), (2500, DateTime(2026, 5, 3)));
    });

    test('neraca lampau dan nilai sebelum tanggal beli', () async {
      final r = await _repo();
      final base = r.accounts.fold(0, (a, x) => a + r.balanceOf(x));
      final a = OwnedAsset(
        id: 'h',
        name: 'Tanah',
        kind: 'land',
        cost: 900,
        boughtAt: DateTime(2025),
        trend: AssetTrend.flat,
        appraisals: [PricePoint(DateTime(2024), 1)],
      );
      await r.upsertAll([
        _in(r, 'Gaji', 50, DateTime(2025, 12, 31, 22)),
        _in(r, 'Gaji', 70, DateTime(2026, 1, 1)),
        a,
        Debt(id: 'd', person: 'A', amount: 40, startDate: DateTime(2025, 6)),
      ]);
      final n = balanceAt(r, DateTime(2025, 12, 31), DateTime(2026, 2));
      expect((n.cash, n.goods, n.debts), (base + 50, 900, 40));
    });
  });

  test('pengingat SPT dan garansi', () {
    final a = OwnedAsset(id: 'h', name: 'HP', kind: 'phone', cost: 1)
      ..boughtAt = DateTime(2026)
      ..warranty = DateTime(2027, 3, 10);
    List<PlannedReminder> plan({int? year}) => planReminders(
      settings: Settings()..remindBills = true,
      rules: const [],
      debts: const [],
      assets: [a],
      taxYear: year,
      money: (v) => '$v',
      now: DateTime(2026, 12, 26),
    );
    final got = [
      for (final p in plan(year: 2026))
        if (!p.daily) p.key,
    ];
    expect(got, ['warranty:h:2027-02-24', 'spt:2027-03-01', 'spt:2027-03-24']);
    expect(plan().any((p) => p.key.startsWith('spt')), isFalse);
  });

  group('lewat antarmuka', () {
    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 5; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 5)));
        await t.pump(const Duration(milliseconds: 250));
      }
    }

    Future<(Repository, BuildContext)> app(WidgetTester t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 3000);
      addTearDown(t.view.reset);
      final r = (await t.runAsync(() async {
        final r = await Repository.open(
          () => newDatabaseFactoryMemory().openDatabase('t.db'),
        );
        r.settings.onboarded = true;
        await r.removeSamples();
        return r;
      }))!;
      await t.pumpWidget(CatatkuApp(repo: r));
      await settle(t);
      return (r, t.element(find.byType(Shell)));
    }

    Future<void> tap(WidgetTester t, String text) async {
      final f = find.text(text).last;
      await t.ensureVisible(f);
      await t.tap(f);
      await settle(t);
    }

    testWidgets('isi bukti potong, pilih kode, tandai lapor', (t) async {
      final (r, c) = await app(t);
      final y = taxSeason(DateTime.now());
      await t.runAsync(
        () => r.upsertAll([
          _in(r, 'Gaji', 90000000, DateTime(y, 1, 5)),
          OwnedAsset(
            id: 'h',
            name: 'Laptop kerja',
            kind: 'laptop',
            cost: 9000000,
            boughtAt: DateTime(y, 1, 2),
          ),
        ]),
      );
      openTaxRecap(c).ignore();
      await settle(t);
      await tap(t, 'Laptop kerja');
      await t.enterText(
        find.widgetWithText(TextField, 'Bukti kepemilikan'),
        'Faktur 12',
      );
      await tap(t, 'Simpan');
      expect(r.asset('h')!.taxInfo, {'Bukti kepemilikan': 'Faktur 12'});
      expect(r.asset('h')!.taxCode, isNull, reason: 'kodenya tidak diganti');

      await tap(t, 'Pajak');
      expect(find.textContaining('Isi bukti potong'), findsOneWidget);
      await tap(t, TaxField.withheld.label);
      await t.enterText(find.widgetWithText(TextField, 'Jumlah'), '1000000');
      await tap(t, 'Simpan');
      expect(r.taxYear(y).figures, {'withheld': 1000000});
      // 90 juta - 4,5 juta - 54 juta = 31,5 juta x 5% - 1 juta.
      expect(find.textContaining('Kurang bayar'), findsOneWidget);
      expect(find.textContaining('575.000'), findsWidgets);

      await tap(t, 'Cek');
      await tap(t, 'Sudah lapor');
      expect(r.taxYear(y).done, {taxFiled});
      expect(find.text('SPT $y sudah dilaporkan'), findsOneWidget);
    });

    testWidgets('laporan usaha: batas Rp500 juta untuk semua usaha', (t) async {
      final (r, c) = await app(t);
      final now = DateTime.now();
      final a = Book(id: 'a', name: 'Toko A')..business = true;
      final b = Book(id: 'b', name: 'Toko B')..business = true;
      await t.runAsync(
        () => r.upsertAll([
          a,
          b,
          for (final x in [a, b])
            Invoice(
              id: 'n${x.id}',
              bookId: x.id,
              number: '1',
              date: DateTime(now.year, now.month),
              lines: [InvoiceLine(name: 'A', price: 400000000)],
            ),
        ]),
      );
      showPanel(
        c,
        (_) => SingleChildScrollView(child: ReportsTab(book: a)),
      ).ignore();
      await settle(t);
      // (800 - 500 juta) x 0,5%, padahal satu toko belum melewati batas.
      expect(find.textContaining('1.500.000'), findsWidgets);
      await tap(t, 'Wajib pajak orang pribadi');
      expect(find.textContaining('1.500.000'), findsNothing);
      expect(find.textContaining('2.000.000'), findsWidgets);
    });

    testWidgets('nilai per tanggal bisa ditambah dan dihapus', (t) async {
      final (r, c) = await app(t);
      final close = DateTime(DateTime.now().year - 1, 12, 31);
      await t.runAsync(
        () => r.upsert(
          OwnedAsset(
            id: 'h',
            name: 'Motor',
            kind: 'motor',
            cost: 9000000,
            boughtAt: DateTime(2020),
          ),
        ),
      );
      showPanel(c, (_) => const AppraiseSheet('h')).ignore();
      await settle(t);
      await t.enterText(find.widgetWithText(TextField, 'Nilainya'), '7000000');
      await tap(t, fdate(close));
      await tap(t, 'Simpan');
      expect(assetValue(r.asset('h')!, close), 7000000);
      showPanel(c, (_) => const AppraiseSheet('h')).ignore();
      await settle(t);
      await t.tap(find.byTooltip('Hapus nilai ${fdate(close)}'));
      await settle(t);
      expect(r.asset('h')!.appraisals, isEmpty);
    });
  });
}
