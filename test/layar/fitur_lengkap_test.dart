// Fitur kategori v5, cek kesehatan, bagi gaji, cicilan, arisan, dan zakat.
import 'dart:math';

import 'package:catatku/core/icons.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/arisan.dart';
import 'package:catatku/domain/quick_entry.dart';
import 'package:catatku/domain/zakat.dart';
import 'package:catatku/domain/health.dart';
import 'package:catatku/domain/loan.dart';
import 'package:catatku/domain/profiles.dart';
import 'package:catatku/domain/salary_split.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/sheets/arisan_sheet.dart';
import 'package:catatku/ui/sheets/loan_sheet.dart';
import 'package:catatku/ui/sheets/salary_sheet.dart';
import 'package:catatku/ui/sheets/zakat_sheet.dart';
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

Txn _t(Repository r, TxKind k, int v, DateTime at, [String? cat]) => Txn(
  id: newId(),
  bookId: r.defaultBookId,
  kind: k,
  amount: v,
  categoryId: cat,
  accountId: r.accounts.first.id,
  occurredAt: at,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });
  setUp(() => holdCelebrations++);
  tearDown(() => holdCelebrations--);

  group('kategori', () {
    test('isi bawaan: nama unik, ikon ada, punya subkategori', () async {
      final r = Repository(null);
      await seedDefaults(r);
      for (final k in [TxKind.expense, TxKind.income]) {
        final names = [for (final c in r.categoriesOf(k)) c.name.toLowerCase()];
        expect(names.toSet().length, names.length);
      }
      for (final c in r.categories) {
        expect(appIcons.containsKey(c.icon), isTrue, reason: c.icon);
      }
      expect(r.categories.length, greaterThan(290));
      expect(r.byPath(TxKind.income, 'Gaji/Tunjangan')!.name, 'Tunjangan');
      expect(r.rootsOf(TxKind.expense).last.name, 'Lainnya');
      // Setiap kunci subkategori menempel ke kategori utama yang ada.
      for (final (k, m) in [
        (TxKind.expense, subcategories),
        (TxKind.income, incomeSubcategories),
      ]) {
        final roots = {for (final c in r.rootsOf(k)) c.name};
        expect(m.keys.where((n) => !roots.contains(n)), isEmpty);
      }
    });

    test(
      'pengguna v4: hanya yang baru ditambah, ganti nama dihormati',
      () async {
        final r = Repository(null);
        await r.upsertAll([
          Category(id: 'n', name: 'Ngopi', kind: TxKind.expense),
          Category(id: 'm', name: 'Makanan', kind: TxKind.expense, sort: 1),
          Category(id: 'l', name: 'Lainnya', kind: TxKind.expense, sort: 2),
        ]);
        await migrateCategories(r, since: 4);
        final names = {for (final c in r.categories) c.name};
        expect(names, isNot(contains('Kopi')));
        expect(names, isNot(contains('Beras')));
        expect(names, isNot(contains('Warkop & kopi keliling')));
        expect(names, containsAll(['Katering & bekal', 'Hari raya', 'Mudik']));
        expect(r.rootsOf(TxKind.expense).last.name, 'Lainnya');
        final n = r.allCategories.length;
        await migrateCategories(r, since: 4);
        expect(r.allCategories.length, n);
      },
    );

    test('kata sehari-hari menemukan kategorinya', () async {
      final r = Repository(null);
      await seedDefaults(r);
      String label(String s) =>
          r.catLabel(parseQuick(s, r.categories)!.categoryId);
      for (final MapEntry(:key, :value) in {
        'kirim ortu 500rb': 'Orang tua & keluarga › Kirim orang tua',
        'perpanjang sim 75rb': 'Dokumen & surat › Bikin & perpanjang SIM',
        'mudik lebaran 1jt': 'Hari raya › Mudik',
        'simpan di laci 5rb': 'Tanpa kategori',
        'takziah 50rb': 'Sosial › Takziah & layat',
        'vaksin kucing 200rb': 'Hewan › Vaksin & steril hewan',
        'vaksin 200rb': 'Kesehatan › Vaksin',
        'tambal ban 15rb': 'Kendaraan › Tambal ban',
        'bukber kantor 80rb': 'Makanan › Buka puasa & sahur',
        'bpjs tk 36rb': 'Tagihan › BPJS Ketenagakerjaan',
        'bpjs 150rb': 'Tagihan › BPJS',
        'ongkir 12rb': 'Belanja › Ongkir & kirim paket',
        'kue lebaran 100rb': 'Hari raya › Kue & hidangan hari raya',
        'makan siang 25rb': 'Makanan',
        'dividen 1jt': 'Investasi › Dividen',
        'freelance 2jt': 'Sampingan › Freelance',
      }.entries) {
        expect(label(key), value, reason: key);
      }
    });

    test('jalur kategori di semua profil awal ada', () async {
      final r = Repository(null);
      await seedDefaults(r);
      for (final p in starterProfiles.where((p) => p.key != 'business')) {
        for (final i in p.items) {
          final k = i.kind == StarterKind.income
              ? TxKind.income
              : TxKind.expense;
          for (final path in i.category!.split('|')) {
            final want = path.contains('/') && r.byPath(k, path) != null
                ? path.substring(path.indexOf('/') + 1)
                : path;
            expect(r.byPath(k, path)?.name, anyOf(want, path), reason: path);
          }
        }
      }
    });
  });

  group('cek kesehatan', () {
    test('rasio dari bulan penuh terakhir', () async {
      final r = await _repo();
      expect(financeHealth(r, DateTime(2026, 6, 10)).score, isNull);
      await r.upsertAll([
        for (final m in [3, 4, 5]) ...[
          _t(r, TxKind.income, 10000000, DateTime(2026, m, 1)),
          _t(r, TxKind.expense, 7000000, DateTime(2026, m, 5)),
        ],
        // Bulan berjalan belum penuh, tidak ikut rata-rata.
        _t(r, TxKind.expense, 1000000, DateTime(2026, 6, 2)),
        Debt(id: 'k', person: 'Leasing', amount: 12000000)
          ..tenor = 3
          ..installment = 4000000,
      ]);
      final h = financeHealth(r, DateTime(2026, 6, 10));
      expect((h.income, h.expense, h.months), (10000000, 7000000, 3));
      final by = {for (final i in h.items) i.key: i};
      expect(by['save']!.value, closeTo(.3, 1e-9));
      expect(by['save']!.level, HealthLevel.good);
      expect(by['debt']!.level, HealthLevel.fair);
      // Saldo 8 juta dibanding pengeluaran 7 juta.
      expect(by['emergency']!.level, HealthLevel.poor);
      expect(by['solvency']!.level, HealthLevel.poor);
      expect(h.score, 50);
    });
  });

  group('bagi gaji', () {
    test(
      'disimpan sekali, diperbarui, tidak menyentuh anggaran sendiri',
      () async {
        final r = await _repo();
        await r.upsert(Budget(id: 'ku', name: 'Punyaku', limit: 5));
        expect(await saveSplit(r, splitSchemes[0], 10000001, [50, 30, 20]), 2);
        int sum() =>
            splitAmounts(10000001, [50, 30, 20]).fold(0, (a, b) => a + b);
        expect(sum(), 10000001);
        final need = r.budgets.firstWhere((b) => b.name == 'Kebutuhan');
        final want = r.budgets.firstWhere((b) => b.name == 'Keinginan');
        final ids = [...need.items, ...want.items].map((i) => i.categoryId);
        // Semua kategori utama masuk tepat satu pos.
        expect(ids.toSet().length, ids.length);
        expect(ids.toSet(), {for (final c in r.rootsOf(TxKind.expense)) c.id});
        expect(await saveSplit(r, splitSchemes[2], 5000000, [70, 20, 10]), 2);
        expect(
          {for (final b in r.budgets) b.name: b.limit},
          {'Punyaku': 5, 'Hidup sehari-hari': 3500000, 'Kebaikan': 500000},
        );
      },
    );
  });

  group('cicilan', () {
    test('flat dan efektif', () {
      final flat = loan(12000000, 12, 12, LoanMethod.flat)!;
      expect(flat.installment, 1120000);
      expect(flat.interest, 1440000);
      expect(flat.effectiveRate, closeTo(21.46, .05));
      final eff = loan(12000000, 12, 12, LoanMethod.annuity)!;
      expect(eff.installment, 1066186);
      expect(eff.effectiveRate, closeTo(12, .01));
      expect(loan(1200, 0, 12, LoanMethod.annuity)!.installment, 100);
      expect(loan(0, 5, 12, LoanMethod.flat), isNull);
      expect(effectiveRateOf(1000, 50, 12), 0);
      expect(parseRate('1,99%'), 1.99);
    });

    test('bola salju: terkecil dulu, dananya pindah', () {
      const d = [PayoffDebt('Besar', 1000, 100), PayoffDebt('Kecil', 200, 50)];
      final p = snowball(d, 50);
      expect(
        [for (final x in p.finish) (x.$1.name, x.$2)],
        [('Kecil', 2), ('Besar', 6)],
      );
      expect(p.months, 6);
      expect(plainMonths(d), 10);
      expect(snowball(const [PayoffDebt('A', 5, 0)], 0).months, isNull);
      expect(plainMonths(const [PayoffDebt('A', 5, 0)]), isNull);
      expect(snowball(const [], 0).months, 0);
    });
  });

  group('arisan', () {
    test('setiap anggota dapat tepat sekali', () async {
      final a = Arisan(
        id: 'a',
        name: 'RT',
        amount: 100,
        members: ['Aku', 'B', 'C', 'D'],
        startDate: DateTime(2026, 1, 31),
      );
      expect(a.pot, 400);
      final rnd = Random(1);
      while (!a.done) {
        a.winners.add(drawArisan(a, rnd)!);
      }
      expect(a.winners.toSet(), {0, 1, 2, 3});
      expect(drawArisan(a), isNull);
      expect(arisanDate(a, 1), DateTime(2026, 2, 28));
      expect(arisanDate(a, 2), DateTime(2026, 3, 31));
      final b = entityFromJson(tArisans, a.toJson()) as Arisan;
      expect(b.toJson(), a.toJson());
      expect(arisanText(a, (v) => '$v', ymd), contains('2026-03-31'));
    });

    test('iuran dan uang yang didapat tercatat sekali', () async {
      final r = await _repo();
      final acc = r.accounts.first;
      final before = r.balanceOf(acc);
      final a = Arisan(
        id: 'a',
        name: 'RT',
        amount: 100,
        members: ['Aku', 'B', 'C'],
      );
      await r.upsert(a);
      await payArisan(r, a, 0, acc.id);
      await payArisan(r, a, 0, acc.id);
      await cashArisan(r, a, acc.id);
      expect(r.balanceOf(acc), before - 100 + 300);
      expect(arisanPaid(r, a), {0});
      expect(arisanCashed(r, a), isTrue);
      expect(
        r.catLabel((r.byId(tTxns, arisanPayId('a', 0))! as Txn).categoryId),
        'Sosial › Arisan',
      );
      await r.remove(r.byId(tTxns, arisanPayId('a', 0))!);
      expect(arisanPaid(r, a), isEmpty);
    });
  });

  test('kategori yang paling sering dipakai', () async {
    final r = await _repo();
    final now = DateTime.now();
    final kopi = r.byPath(TxKind.expense, 'Kopi')!.id;
    final parkir = r.byPath(TxKind.expense, 'Transportasi/Parkir')!.id;
    final lama = r.byPath(TxKind.expense, 'Pajak')!.id;
    await r.upsertAll([
      _t(r, TxKind.expense, 1, now, kopi),
      for (var i = 0; i < 3; i++) _t(r, TxKind.expense, 1, now, parkir),
      for (var i = 0; i < 9; i++)
        _t(r, TxKind.expense, 1, DateTime(now.year - 1), lama),
    ]);
    expect(
      [for (final c in r.frequentCategories(TxKind.expense)) c.id],
      [parkir, kopi],
    );
    expect(r.frequentCategories(TxKind.income), isEmpty);
  });

  test('zakat penghasilan', () {
    expect(zakatIncome(10000000, nisabPenghasilan2026), 250000);
    expect(zakatIncome(7640143, nisabPenghasilan2026), 0);
    expect(zakatIncome(5, 0), 0);
  });

  group('layar', () {
    Future<Repository> open(
      WidgetTester t,
      Widget sheet, {
      Future<void> Function(Repository)? prepare,
    }) async {
      t.view.physicalSize = const Size(400, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = (await t.runAsync(() async {
        final r = await _repo();
        await prepare?.call(r);
        return r;
      }))!;
      await t.pumpWidget(CatatkuApp(repo: r));
      await t.pump(const Duration(seconds: 1));
      showPanel(t.element(find.byType(Shell)), (_) => sheet).ignore();
      await _settle(t);
      return r;
    }

    testWidgets('bagi gaji jadi anggaran', (t) async {
      final r = await open(t, const SalarySheet());
      await t.enterText(find.byType(TextField).first, '6000000');
      await t.tap(find.byTooltip('Kurangi Keinginan'));
      await _settle(t);
      expect(find.textContaining('Masih ada 5%'), findsOneWidget);
      await t.tap(find.byTooltip('Tambah Tabungan'));
      await _settle(t);
      await t.tap(find.text('Jadikan anggaran'));
      await _settle(t);
      expect(
        {for (final b in r.budgets) b.name: b.limit},
        {'Kebutuhan': 3000000, 'Keinginan': 1500000},
      );
      await _drain(t);
    });

    testWidgets('simulasi dicatat jadi cicilan', (t) async {
      final r = await open(t, const LoanSheet());
      final f = find.byType(TextField);
      await t.enterText(f.at(0), '12000000');
      await t.enterText(f.at(2), '12');
      await t.tap(find.text('Bunga flat'));
      await _settle(t);
      expect(find.text('Rp 1.120.000'), findsOneWidget);
      await t.tap(find.text('Catat sebagai cicilan'));
      await _settle(t);
      expect(r.debts.single.installment, 1120000);
      expect(r.debts.single.tenor, 12);
      await _drain(t);
    });

    testWidgets('kocok, bayar iuran, batalkan', (t) async {
      final r = await open(
        t,
        const ArisanDetail('a'),
        prepare: (r) => r.upsert(
          Arisan(id: 'a', name: 'RT', amount: 1000, members: ['Aku', 'B']),
        ),
      );
      await t.tap(find.text('Kocok putaran 1'));
      await _settle(t);
      expect(r.arisans.single.winners, hasLength(1));
      await t.pump(const Duration(seconds: 6)); // perayaan selesai
      await _settle(t);
      await t.tap(find.text('Bayar iuran putaran 1'));
      await _settle(t);
      await t.tap(find.text('Uang tunai').last);
      await _settle(t);
      expect(r.allTxns.single.amount, 1000);
      expect(find.text('Bayar iuran putaran 2'), findsOneWidget);
      await t.tap(find.text('Batalkan kocokan terakhir'));
      await _settle(t);
      expect(r.arisans.single.winners, isEmpty);
      await _drain(t);
    });

    testWidgets('zakat fitrah masuk kategorinya', (t) async {
      final r = await open(t, const ZakatSheet());
      await t.tap(find.text('Penghasilan'));
      await _settle(t);
      expect(find.text('Belum mencapai nisab'), findsOneWidget);
      await t.tap(find.text('Fitrah'));
      await _settle(t);
      await t.enterText(find.byType(TextField).first, '4');
      await _settle(t);
      await t.tap(find.text('Catat pembayaran'));
      await _settle(t);
      await t.tap(find.text('Uang tunai').last);
      await _settle(t);
      expect(r.allTxns.single.amount, 200000);
      expect(
        r.catLabel(r.allTxns.single.categoryId),
        'Zakat & sedekah › Zakat fitrah',
      );
      await _drain(t);
    });
  });
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _drain(WidgetTester t) async {
  expect(t.takeException(), isNull);
  await t.pump(const Duration(seconds: 8));
}
