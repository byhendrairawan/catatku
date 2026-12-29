import 'dart:math';

import 'package:catatku/data/asset_ops.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/data/txn_links.dart';
import 'package:catatku/domain/asset.dart';
import 'package:catatku/domain/calc.dart' show addMonths;
import 'package:catatku/domain/net_worth.dart' show netWorthHistory;
import 'package:catatku/domain/health.dart';
import 'package:catatku/domain/tax_recap.dart';
import 'package:catatku/domain/wealth.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/screens/assets_screen.dart';
import 'package:catatku/ui/sheets/wealth_sheet.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/fx.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' hide Finder;

import '../fixtures/surfaces.dart';

OwnedAsset _a({
  int cost = 12000000,
  int life = 48,
  int residual = 0,
  AssetTrend trend = AssetTrend.straight,
  double growth = 0,
  DateTime? at,
  String kind = 'phone',
}) => OwnedAsset(
  id: 'h',
  name: 'HP',
  kind: kind,
  cost: cost,
  boughtAt: at ?? DateTime(2026, 1, 31),
  trend: trend,
  lifeMonths: life,
  residual: residual,
  growth: growth,
);

Future<Repository> _repo() async {
  final r = Repository(null);
  await seedDefaults(r);
  return r;
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

Future<(Repository, BuildContext)> _app(WidgetTester t) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(390, 2600);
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
  await _settle(t);
  return (r, t.element(find.byType(Shell)));
}

Future<void> _tap(WidgetTester t, String text) async {
  final f = find.text(text).last;
  await t.ensureVisible(f);
  await t.tap(f);
  await _settle(t);
}

Finder _field(String label) => find.widgetWithText(TextField, label);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });
  setUp(() => holdCelebrations++);
  tearDown(() => holdCelebrations--);

  group('nilai', () {
    test('garis lurus: turun sama rata, berhenti di nilai sisa', () {
      final a = _a(residual: 2400000);
      expect(assetValue(a, DateTime(2026, 1, 30)), 0, reason: 'belum dibeli');
      expect(assetValue(a, DateTime(2026, 1, 31)), 12000000);
      // 31 Jan + 1 bulan = 28 Feb.
      expect(assetValue(a, DateTime(2026, 2, 27)), 12000000);
      expect(assetValue(a, DateTime(2026, 2, 28)), 11800000);
      expect(monthlyChange(a, DateTime(2026, 2, 28)), -200000);
      expect(assetValue(a, DateTime(2028, 1, 31)), 7200000);
      expect(assetValue(a, DateTime(2030, 1, 31)), 2400000);
      expect(assetValue(a, DateTime(2050)), 2400000);
      expect(monthlyChange(a, DateTime(2050)), 0);
    });

    test('saldo menurun: lebih cepat di awal, tidak di bawah nilai sisa', () {
      final fast = _a(trend: AssetTrend.declining, residual: 1200000);
      final even = _a(residual: 1200000);
      final y1 = DateTime(2027, 1, 31);
      expect(assetValue(fast, y1), lessThan(assetValue(even, y1)));
      var last = 1 << 52;
      for (var i = 0; i < 60; i++) {
        final v = assetValue(fast, addMonths(DateTime(2026, 1, 31), i));
        expect(v, inInclusiveRange(1200000, last));
        last = v;
      }
      expect(last, 1200000);
      final short = _a(trend: AssetTrend.declining, life: 1);
      expect(assetValue(short, DateTime(2026, 2, 28)), 0);
    });

    test('tetap dan naik', () {
      expect(assetValue(_a(trend: AssetTrend.flat), DateTime(2040)), 12000000);
      final land = _a(trend: AssetTrend.rising, growth: 10);
      expect(assetValue(land, DateTime(2027, 1, 31)), 13200000);
      expect(
        assetValue(land, DateTime(2028, 1, 31)),
        (12000000 * pow(1.1, 2)).round(),
      );
    });

    test('dinilai sendiri: hitungan lanjut dari nilai itu', () {
      final a = _a(at: DateTime(2025));
      appraise(a, DateTime(2027), 4800000);
      // Sebelum tanggal penilaian, hitungan lama tetap berlaku.
      expect(assetValue(a, DateTime(2026)), 9000000);
      expect(assetValue(a, DateTime(2027)), 4800000);
      // Sisa umurnya 24 bulan.
      expect(assetValue(a, DateTime(2027, 2)), 4600000);
      expect(assetValue(a, DateTime(2029)), 0);
      appraise(a, DateTime(2027), 5000000);
      expect(a.appraisals, hasLength(1));
      // Umurnya habis tapi masih dinilai: pakai nilai itu.
      appraise(a, DateTime(2031), 700000);
      expect(assetValue(a, DateTime(2032)), 700000);
      // Dinilai di bawah nilai sisa: tidak naik lagi ke nilai sisa.
      final b = _a(residual: 5000000);
      appraise(b, DateTime(2026, 3), 1000000);
      expect(assetValue(b, DateTime(2026, 6)), 1000000);
    });

    test('bulan penuh', () {
      expect(fullMonths(DateTime(2026, 5, 10), DateTime(2026, 5, 9)), 0);
      expect(fullMonths(DateTime(2024, 2, 29), DateTime(2025, 2, 28)), 12);
      expect(fullMonths(DateTime(2026, 1, 15), DateTime(2026, 3, 14)), 1);
    });

    test('semua jenis punya nilai bawaan yang masuk akal', () {
      expect({for (final k in assetKinds) k.key}, hasLength(assetKinds.length));
      for (final k in assetKinds) {
        expect(k.years, greaterThan(0));
        expect(k.keep, inInclusiveRange(0, 100));
      }
      expect(assetKindOf('tidak dikenal').key, 'other');
      expect(loanKindOf(''), isNull);
    });
  });

  group('data', () {
    test('bolak-balik JSON dan tabel tersinkron', () {
      final a = _a(trend: AssetTrend.rising, growth: 2.5)
        ..note = 'n'
        ..debtId = 'd'
        ..vehicleId = 'v'
        ..endedAt = DateTime(2027)
        ..soldFor = 5
        ..saleTxnId = 't';
      appraise(a, DateTime(2026, 5), 7);
      final j = entityFromJson(tAssets, a.toJson()) as OwnedAsset;
      expect(j.toJson(), a.toJson());
      expect(tableOf(j), tAssets);
      expect(dataTables, contains(tAssets));
    });

    test('jual: uang masuk dompet, lalu dibatalkan', () async {
      final r = await _repo();
      final acc = r.accounts.first;
      final before = r.balanceOf(acc);
      final a = _a(at: DateTime(2025));
      await r.upsert(a);
      expect(r.isPristine, isFalse);
      await releaseAsset(
        r,
        a,
        at: DateTime(2026, 1),
        price: 9500000,
        accountId: acc.id,
      );
      final t = r.txn(a.saleTxnId!)!;
      expect((t.kind, t.amount), (TxKind.income, 9500000));
      expect(r.catLabel(t.categoryId), 'Penjualan › Jual barang bekas');
      expect(r.balanceOf(acc), before + 9500000);
      expect(saleGain(a), 500000);
      expect(assetValue(a, DateTime(2025, 12, 31)), greaterThan(0));
      expect(assetValue(a, DateTime(2026, 1)), 0);
      await keepAsset(r, a);
      expect(r.balanceOf(acc), before);
      expect(assetValue(a, DateTime(2026, 1)), 9000000);
      // Hilang: tidak ada uang.
      await releaseAsset(r, a, at: DateTime(2026, 2));
      expect((a.soldFor, a.saleTxnId), (null, null));
      // Hapus lalu batalkan.
      final snap = await deleteAsset(r, a);
      expect(r.assets, isEmpty);
      await restoreTxns(r, snap);
      expect(r.assets, hasLength(1));
    });

    test(
      'neraca: barang, utang pendek dan panjang, tanpa hitung ganda',
      () async {
        final r = await _repo();
        final now = DateTime(2026, 7);
        final base = netWorth(r, now).net;
        await r.upsertAll([
          _a(at: DateTime(2026, 7), kind: 'motor')..debtId = 'kredit',
          Debt(
              id: 'kredit',
              person: 'Leasing',
              amount: 36 * 500000,
              startDate: DateTime(2026, 6),
            )
            ..tenor = 36
            ..installment = 500000
            ..loanKind = 'vehicle',
          Debt(id: 'b', person: 'Budi', amount: 100000, startDate: now),
          Debt(
            id: 'c',
            person: 'Ani',
            kind: DebtKind.lend,
            amount: 70000,
            startDate: now,
          ),
        ]);
        final n = netWorth(r, now);
        expect((n.goods, n.lent, n.debts), (12000000, 70000, 18100000));
        expect(n.net, base + 12070000 - 18100000);
        expect(
          [for (final l in n.liabilities) (l.name, l.label, l.long)],
          [('Leasing', 'Kredit kendaraan', true), ('Budi', 'Utang', false)],
        );
        final h = netWorthHistory(
          r.accounts,
          r.allTxns,
          now,
          debts: r.debts,
          assets: r.assets,
        );
        expect(h.last.$2, n.net);
        expect(
          financeHealth(r, now).items.last.value,
          closeTo(18100000 / n.assets, 1e-9),
        );
      },
    );

    test(
      'rekap SPT: harga perolehan dan nilai, kendaraan tidak ganda',
      () async {
        final r = await _repo();
        await r.upsertAll([
          Vehicle(id: 'v1', name: 'Vario', plate: 'AB 1'),
          Vehicle(id: 'v2', name: 'Beat'),
          _a(at: DateTime(2025), kind: 'motor')..vehicleId = 'v1',
          OwnedAsset(
            id: 'l',
            name: 'Kavling',
            kind: 'land',
            cost: 5,
            boughtAt: DateTime(2020),
            trend: AssetTrend.flat,
          ),
        ]);
        final x = taxRecap(r, 2025, DateTime(2026, 7));
        TaxSection s(String t) => x.assets.firstWhere((s) => s.title == t);
        final move = s('Harta bergerak').rows;
        expect([for (final m in move) m.name], ['HP', 'Beat']);
        expect((move[0].cost, move[0].year), (12000000, 2025));
        expect(move[0].info, {'Nomor polisi/registrasi': 'AB 1'});
        expect(move[1].value, isNull);
        expect(s('Harta tidak bergerak').rows.single.value, 5);
      },
    );
  });

  group('level kekayaan', () {
    test('level mengikuti batas, tepat di batas ikut naik', () {
      String at(int v) => wealthLevels[wealthLevelIndex(v)].name;
      expect(at(-5000000), 'Miskin');
      expect(at(0), 'Miskin');
      expect(at(8320999), 'Miskin');
      expect(at(8321000), 'Perintis');
      expect(at(122800000), 'Juragan');
      expect(at(418600000), 'Boss');
      expect(at(1042000000), 'Sultan');
      expect(at(3900000000), 'Crazy Rich');
      expect(at(1 << 52), 'Konglomerat');
      // Batas level diambil dari tabel sumber, bukan angka sendiri.
      final marks = {for (final (_, v) in wealthMarks) v};
      for (final l in wealthLevels.skip(1)) {
        expect(marks, contains(l.from));
      }
    });

    test('persentil dan desil naik terus dan cocok di titik sumber', () {
      for (final (p, v) in wealthMarks) {
        expect(wealthPercentile(v), closeTo(p, 1e-6));
      }
      var last = 0.0;
      for (var v = 0; v < 12000000000; v += 7000000) {
        final p = wealthPercentile(v);
        expect(p, greaterThanOrEqualTo(last));
        last = p;
      }
      expect(decileOf(wealthPercentile(-1)), 1);
      expect(decileOf(wealthPercentile(122800000)), 6);
      expect(decileOf(wealthPercentile(1042000000)), 10);
      expect(decileOf(wealthPercentile(1 << 52)), 10);
    });

    test('kelas pengeluaran menurut garis kemiskinan', () {
      String at(int v) => spendClasses[spendClassIndex(v)].$1;
      expect(at(669234), 'Di bawah garis kemiskinan');
      expect(at(669235), 'Rentan miskin');
      expect(at(1100000), 'Menuju kelas menengah');
      expect(at(2400000), 'Kelas menengah');
      expect(at(12000000), 'Kelas atas');
    });
  });

  group('layar', () {
    testWidgets('tambah, perbarui nilai, jual, batalkan', (t) async {
      final (r, c) = await _app(t);
      openAssets(c).ignore();
      await _settle(t);
      // Yang pertama milik barang, yang kedua milik liabilitas.
      await t.tap(find.text('Tambah').first);
      await _settle(t);
      await _tap(t, 'Laptop & komputer');
      // Tanpa nama dan harga tidak tersimpan.
      await _tap(t, 'Simpan');
      expect(r.assets, isEmpty);
      await t.enterText(_field('Nama barang'), 'ThinkPad');
      await t.enterText(_field('Harga beli'), '10000000');
      await _settle(t);
      await _tap(t, 'Simpan');
      final a = r.assets.single;
      final k = assetKindOf('laptop');
      expect((a.name, a.kind, a.cost), ('ThinkPad', 'laptop', 10000000));
      expect((a.trend, a.lifeMonths), (k.trend, k.years * 12));
      expect(a.residual, 10000000 * k.keep ~/ 100);

      await _tap(t, 'ThinkPad');
      await _tap(t, 'Perbarui nilai');
      await t.enterText(find.byType(TextField).last, '7000000');
      await _settle(t);
      await _tap(t, 'Simpan');
      expect(assetValue(r.assets.single, DateTime.now()), 7000000);

      await _tap(t, 'Jual atau lepas');
      await t.enterText(_field('Harga jual'), '6500000');
      await _settle(t);
      await _tap(t, 'Simpan');
      expect(r.assets.single.soldFor, 6500000);
      expect(r.balanceOf(r.accounts.first), 6500000);
      await _tap(t, 'Batalkan, masih dimiliki');
      expect(r.assets.single.endedAt, isNull);
      expect(r.balanceOf(r.accounts.first), 0);
      await t.pump(const Duration(seconds: 10));
    });

    testWidgets('level kekayaan: julukan dan pembagian orang dewasa', (
      t,
    ) async {
      final (r, c) = await _app(t);
      await t.runAsync(
        () => r.upsert(
          _a(cost: 200000000, trend: AssetTrend.flat, at: DateTime(2020)),
        ),
      );
      openWealth(c).ignore();
      await _settle(t);
      expect(find.text('Level 3 dari 7'), findsOneWidget);
      expect(find.textContaining('lagi jadi Boss'), findsOneWidget);
      expect(find.textContaining('Perkiraan desil 6'), findsOneWidget);
      await t.tap(find.byTooltip('Tambah').first);
      await _settle(t);
      expect(r.settings.extra['wealth_adults'], 2);
      expect(find.text('Level 2 dari 7'), findsOneWidget);
      await t.pump(const Duration(seconds: 10));
    });
  });
}
