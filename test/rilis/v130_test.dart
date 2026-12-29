// Fitur v1.30: patungan, struk bulanan, daftar keinginan, dan rekap SPT.
import 'dart:ui' show Tristate;

import 'package:catatku/core/format.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/patungan_ops.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/month_receipt.dart';
import 'package:catatku/domain/patungan.dart';
import 'package:catatku/domain/tax_recap.dart';
import 'package:catatku/domain/wish.dart';

import 'package:catatku/main.dart';
import 'package:catatku/platform/tax_pdf.dart';
import 'package:catatku/ui/sheets/feature_hub.dart';
import 'package:catatku/ui/sheets/patungan_sheet.dart';
import 'package:catatku/ui/sheets/struk_sheet.dart';
import 'package:catatku/ui/sheets/wish_sheet.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:catatku/ui/widgets/fx.dart';
import 'package:flutter/services.dart';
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

Txn _txn(
  Repository r,
  String id,
  TxKind kind,
  int amount,
  DateTime at, {
  String? category,
  int reimburse = 0,
  String? account,
}) => Txn(
  id: id,
  bookId: r.defaultBookId,
  kind: kind,
  amount: amount,
  categoryId: category,
  accountId: account ?? r.accounts.first.id,
  occurredAt: at,
  reimburse: reimburse,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });
  setUp(() => holdCelebrations++);
  tearDown(() => holdCelebrations--);

  group('patungan', () {
    test('jumlah bagian selalu tepat sama dengan tagihan', () {
      expect(shareOut(100, [1, 1, 1]), [34, 33, 33]);
      expect(shareOut(100000, [25000, 75000]), [25000, 75000]);
      expect(shareOut(10, [0, 0]), [5, 5]);
      expect(shareOut(5, const []), isEmpty);
      const big = 123456789012345;
      final s = shareOut(big, [big, 1, big ~/ 3]);
      expect(s.fold<int>(0, (a, b) => a + b), big);
    });

    test('pajak dan diskon dibagi sebanding pesanan', () {
      const p = Patungan(
        people: ['Aku', 'Raka'],
        even: false,
        orders: [30000, 60000],
        extra: 18000,
        discount: 9000,
      );
      expect(p.bill, 99000);
      expect(p.shares, [33000, 66000]);
      expect(p.ready, isTrue);
      expect(
        const Patungan(people: ['Aku'], total: 5).ready,
        isFalse,
        reason: 'butuh minimal satu teman',
      );
    });

    test('diskon melebihi pesanan tidak jadi minus', () {
      const p = Patungan(
        people: ['Aku', 'B'],
        even: false,
        orders: [10, 10],
        discount: 99,
      );
      expect(p.bill, 0);
      expect(p.ready, isFalse);
    });

    test('teks untuk grup', () {
      const p = Patungan(people: ['Aku', 'Raka'], total: 50000);
      expect(
        patunganText(p, ' Kopi ', (v) => 'Rp $v', payTo: 'GoPay 0812'),
        'Patungan Kopi\nTotal Rp 50000 untuk 2 orang\n\n'
        '• Aku: Rp 25000\n• Raka: Rp 25000\n\nTransfer ke GoPay 0812',
      );
    });

    test('saldo turun seluruh tagihan, belanja hanya bagian sendiri', () async {
      final r = await _repo();
      final acc = r.accounts.first;
      final before = r.balanceOf(acc);
      final out = await savePatungan(
        r,
        const Patungan(people: ['Aku', 'Raka', 'Dewi'], total: 100000),
        title: 'Makan',
        accountId: acc.id,
        categoryId: null,
      );
      expect(r.balanceOf(acc), before - 100000);
      expect(sumKind(r.txns, TxKind.expense), 33334);
      expect([for (final t in out) t.reimburse], [0, 1, 1]);
      expect(out[1].memo, 'Makan: bagian Raka');
    });
  });

  test('struk bulanan', () async {
    final r = await _repo();
    final roots = [
      for (final c in r.categories)
        if (c.kind == TxKind.expense && r.parentMap[c.id] == null) c,
    ];
    final sub = r.categories.firstWhere((c) => r.parentMap[c.id] != null);
    final parent = r.parentMap[sub.id]!;
    final day = DateTime(2026, 3, 10);
    await r.upsertAll([
      _txn(r, 'in', TxKind.income, 50000, day),
      _txn(r, 'a', TxKind.expense, 20000, day, category: parent),
      _txn(r, 'b', TxKind.expense, 10000, day, category: sub.id),
      _txn(r, 'talang', TxKind.expense, 9000, day, reimburse: 1),
      _txn(r, 'lain', TxKind.expense, 777, DateTime(2026, 4, 1)),
    ]);
    final range = periodRange(PeriodType.month, 0, day);
    var x = monthReceipt(r, range);
    expect((x.lines.length, x.count, x.spent), (1, 2, 30000));
    expect(x.lines.single.count, 2);
    expect(x.change, 20000);

    await r.upsertAll([
      for (final (i, c) in roots.take(12).indexed)
        _txn(r, 'k$i', TxKind.expense, 100 + i, day, category: c.id),
    ]);
    x = monthReceipt(r, range);
    expect(x.lines.length, 8);
    expect(x.lines.last.name, 'Lain-lain');
    expect(x.lines.fold<int>(0, (a, l) => a + l.amount), x.spent);
    expect(
      monthReceipt(r, periodRange(PeriodType.month, -5, day)).isEmpty,
      true,
    );
  });

  group('daftar keinginan', () {
    test('hitungan hari dan hemat', () {
      final w = Wish(
        id: 'w',
        name: 'Sepatu',
        price: 500000,
        createdAt: DateTime(2026, 12, 1, 22),
      );
      expect(wishDaysLeft(w, DateTime(2026, 12, 1, 23)), 7);
      expect(wishDaysLeft(w, DateTime(2026, 12, 8, 1)), 0);
      expect(wishDaysLeft(w, DateTime(2027)), 0);
      expect(wishInDays(500000, 120000), 5);
      expect(wishInDays(500000, 0), isNull);
      expect(wishSaved([w]), 0);
      expect(wishSaved([w..status = WishStatus.skipped]), 500000);
    });

    test('ikut tersimpan dan ikut cadangan', () async {
      final r = await _repo();
      final w = Wish(
        id: 'w',
        name: 'Sepatu',
        price: 5,
        waitDays: 30,
        status: WishStatus.skipped,
        decidedAt: DateTime(2026, 12, 3),
      );
      await r.upsert(w);
      expect(r.wishes.single.name, 'Sepatu');
      final back = Wish.fromJson(w.toJson());
      expect(back.toJson(), w.toJson());
      expect(back.status, WishStatus.skipped);
      await r.remove(w);
      expect(r.wishes, isEmpty);
    });
  });

  group('rekap SPT', () {
    test('sisa utang pada tanggal lampau', () {
      final d = Debt(
        id: 'd',
        person: 'Budi',
        amount: 1000,
        paid: 700,
        startDate: DateTime(2025, 6, 1),
        payments: [
          GoalDeposit(DateTime(2025, 8, 1), 300),
          GoalDeposit(DateTime(2026, 2, 1), 400),
        ],
      );
      expect(debtLeftAt(d, DateTime(2025, 12, 31)), 700);
      expect(debtLeftAt(d, DateTime(2026, 12, 31)), 300);
      expect(debtLeftAt(d, DateTime(2024, 12, 31)), 0);
    });

    test('posisi akhir tahun tidak tercampur tahun berikutnya', () async {
      final r = await _repo();
      final acc = r.accounts.first;
      final base = r.balanceOf(acc);
      await r.upsertAll([
        _txn(r, 'g25', TxKind.income, 9000000, DateTime(2025, 12, 31, 20)),
        _txn(r, 'g26', TxKind.income, 5000000, DateTime(2026, 1, 1, 8)),
        Debt(
          id: 'd1',
          person: 'Raka',
          kind: DebtKind.lend,
          amount: 200000,
          startDate: DateTime(2025, 5, 5),
        ),
        Vehicle(id: 'v', name: 'Vario'),
      ]);
      final x = taxRecap(r, 2025, DateTime(2026, 3, 1));
      expect(x.at, DateTime(2025, 12, 31));
      expect(x.income.total, 9000000);
      final cash = x.assets.first.rows.firstWhere((t) => t.name == acc.name);
      expect(cash.value, base + 9000000);
      expect(x.assets.firstWhere((s) => s.title == 'Piutang').total, 200000);
      expect(
        x.assets
            .firstWhere((s) => s.title == 'Harta bergerak')
            .rows
            .single
            .value,
        isNull,
      );
      final now = taxRecap(r, 2026, DateTime(2026, 3, 1));
      expect(now.at, DateTime(2026, 3, 1));
      expect(now.income.total, 5000000);

      final pdf = await buildTaxPdf(x, r.taxYear(2025), Money(r.settings));
      expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    });
  });

  group('lewat antarmuka', () {
    Future<(Repository, BuildContext)> open(WidgetTester t) async {
      t.view.physicalSize = const Size(390, 1600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = (await t.runAsync(_repo))!;
      await t.pumpWidget(CatatkuApp(repo: r));
      await t.pump(const Duration(seconds: 1));
      return (r, t.element(find.byType(Shell)));
    }

    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 5; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 5)));
        await t.pump(const Duration(milliseconds: 250));
      }
    }

    testWidgets('patungan: isi, salin, catat', (t) async {
      String? copied;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (c) async {
          if (c.method == 'Clipboard.setData') {
            copied = (c.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      final (r, ctx) = await open(t);
      openPatungan(ctx).ignore();
      await settle(t);
      await t.enterText(find.widgetWithText(TextField, 'Untuk apa'), 'Bakso');
      await t.enterText(
        find.widgetWithText(TextField, 'Total tagihan'),
        '90000',
      );
      await t.enterText(
        find.widgetWithText(TextField, 'Tambah teman'),
        'Raka, Dewi',
      );
      await t.tap(find.byTooltip('Tambah'));
      await settle(t);
      expect(find.text('Rp 30.000'), findsNWidgets(3));
      await t.tap(find.text('Salin rincian'));
      await settle(t);
      expect(copied, contains('• Dewi: Rp 30.000'));
      await t.tap(find.byTooltip('Hapus Dewi'));
      await settle(t);
      expect(find.text('Rp 45.000'), findsNWidgets(2));
      await t.pump(const Duration(seconds: 6));
      await t.tap(find.text('Aku yang talangi, catat'));
      await settle(t);
      await t.tap(find.text(r.accounts.first.name).last);
      await settle(t);
      expect(find.byType(PatunganSheet), findsNothing);
      expect(r.txns.where((x) => x.reimburse == 1).single.amount, 45000);
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('keinginan: tambah, tahan, beli', (t) async {
      final (r, ctx) = await open(t);
      openWishes(ctx).ignore();
      await settle(t);
      await t.tap(find.text('Tambah keinginan'));
      await settle(t);
      await t.enterText(find.widgetWithText(TextField, 'Mau beli apa'), 'Tas');
      await t.enterText(find.widgetWithText(TextField, 'Harga'), '250000');
      await t.tap(find.text('Simpan'));
      await settle(t);
      expect(find.text('Beli'), findsNothing);
      final w = r.wishes.single;
      expect(w.price, 250000);
      w.createdAt = DateTime.now().subtract(const Duration(days: 10));
      await t.runAsync(() => r.upsert(w));
      await settle(t);
      await t.tap(find.text('Beli'));
      await settle(t);
      await t.tap(find.text(r.accounts.first.name).last);
      await settle(t);
      expect(r.wishes.single.status, WishStatus.bought);
      expect(r.txns.single.amount, 250000);
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets(
      'semua fitur membuka alatnya, struk bisa menyembunyikan nominal',
      (t) async {
        final (r, ctx) = await open(t);
        await t.runAsync(
          () => r.upsertAll([
            _txn(r, 'i', TxKind.income, 100000, DateTime.now()),
            _txn(r, 'x', TxKind.expense, 40000, DateTime.now()),
          ]),
        );
        openFeatures(ctx).ignore();
        await settle(t);
        await t.tap(find.text('Lihat hasilnya'));
        await settle(t);
        await t.tap(find.text('Struk bulanan'));
        await settle(t);
        expect(find.byType(FeatureHub), findsNothing);
        final poster = find.byType(StrukPoster);
        Finder on(String s) =>
            find.descendant(of: poster, matching: find.text(s));
        expect(on('Kembalian'), findsOneWidget);
        expect(on('60.000'), findsOneWidget);
        await t.tap(find.text('Tampilkan nominal'));
        await settle(t);
        expect(on('60.000'), findsNothing);
        expect(find.textContaining('40.000').hitTestable(), findsNothing);
        await t.pump(const Duration(seconds: 6));
      },
    );

    testWidgets('Segmented berganti pilihan dan terbaca pembaca layar', (
      t,
    ) async {
      var v = 1;
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, set) => Segmented<int>(
                segments: const [
                  ButtonSegment(value: 1, label: Text('Satu')),
                  ButtonSegment(value: 2, label: Text('Dua')),
                ],
                selected: {v},
                onSelectionChanged: (s) => set(() => v = s.first),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Dua'));
      await t.pump(const Duration(milliseconds: 400));
      expect(v, 2);
      expect(
        t.getSemantics(find.text('Dua')).flagsCollection.isSelected,
        Tristate.isTrue,
      );
    });
  });
}
