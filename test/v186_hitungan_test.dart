// Audit hitungan setelah v1.85: angka besar di web, uang pinjaman di buku
// usaha, zakat, peringatan anggaran, dan laporan yang harus sama angkanya.
import 'dart:io';

import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/txn_links.dart';
import 'package:catatku/domain/asset.dart';
import 'package:catatku/domain/budget_alert.dart';
import 'package:catatku/domain/business.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/extras.dart';
import 'package:catatku/domain/invest_return.dart';
import 'package:catatku/domain/tax_calc.dart';
import 'package:catatku/main.dart';
import 'package:catatku/platform/xlsx.dart';
import 'package:catatku/ui/sheets/zakat_sheet.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  r.settings.onboarded = true;
  await r.removeSamples();
  return r;
}

var _n = 0;
Txn _t(
  int amount,
  DateTime at, {
  TxKind kind = TxKind.expense,
  String book = 'b',
  String? from,
  Json? extra,
}) => Txn(
  id: 't${_n++}',
  bookId: book,
  kind: kind,
  amount: amount,
  accountId: from,
  occurredAt: at,
  extra: extra,
);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('angka besar', () {
    test('tidak ada geseran bit besar di kode yang jalan di web', () {
      // Di web 1 << 52 hasilnya 0. fast_gcm.dart hanya untuk aplikasi.
      final wide = RegExp(r'<<\s*(\d+)');
      final bad = [
        for (final f in Directory('lib').listSync(recursive: true))
          if (f is File &&
              f.path.endsWith('.dart') &&
              !f.path.endsWith('fast_gcm.dart'))
            for (final m in wide.allMatches(f.readAsStringSync()))
              if (int.parse(m[1]!) >= 31) '${f.path}: ${m[0]}',
      ];
      expect(bad, isEmpty);
      expect(maxAmount, 4503599627370496);
    });

    test('barang tetap bernilai dan lapisan pajak 35% terpakai', () {
      final a = OwnedAsset(
        id: 'a',
        name: 'Emas',
        cost: 5000000,
        boughtAt: DateTime(2026),
        trend: AssetTrend.flat,
      );
      expect(assetValue(a, DateTime(2026, 12)), 5000000);
      final top = taxLayers(6000000000, taxRules.last).last;
      expect(top, (35, 1000000000, 350000000));
    });
  });

  group('uang pinjaman di buku usaha', () {
    final dec = DateRange(DateTime(2026, 12), DateTime(2026, 12, 31));
    final at = DateTime(2026, 12, 5, 9);
    final txns = [
      _t(700000, at, kind: TxKind.income),
      _t(200000, at),
      // Meminjam 10 juta, sudah kembali 4 juta.
      _t(10000000, at, kind: TxKind.income, extra: {'pinjam_id': 'bank'}),
      _t(4000000, at, extra: {'debt_id': 'bank', 'pokok': true}),
      // Meminjamkan 1 juta, sudah kembali 250 ribu.
      _t(1000000, at, extra: {'pinjam_id': 'budi'}),
      _t(250000, at, kind: TxKind.income, extra: {'debt_id': 'budi'}),
    ];

    test('bukan omzet, bukan biaya, bukan pajak', () {
      final pl = profitLoss(const [], txns, dec);
      expect(pl.otherIncome, 700000);
      expect(pl.expenses, 200000);
      expect(pl.expenseByCategory.values.fold(0, (a, v) => a + v), 200000);
      expect(monthlyOmzet(const [], txns, 2026)[11], 700000);
    });

    test('arus kas dan neraca tetap seimbang', () {
      final cf = cashFlow(txns, dec);
      expect(cf.operating, 500000);
      expect(cf.loansIn, 10250000);
      expect(cf.loansOut, 5000000);
      final bs = balanceSheet(const [], const [], txns);
      expect(cf.net, bs.cash);
      expect(bs.loans, 6000000);
      expect(bs.lent, 750000);
      expect(bs.retained, 500000);
      expect(bs.debts + bs.equity, bs.assets);
    });
  });

  group('zakat harta', () {
    final now = DateTime(2026, 12, 10);
    Debt owe(int amount, {DateTime? due, int tenor = 0, int each = 0}) =>
        Debt(
            id: 'd${_n++}',
            person: 'Bank',
            amount: amount,
            due: due,
            startDate: DateTime(2026, 12),
          )
          ..tenor = tenor
          ..installment = each;

    test('KPR hanya mengurangi cicilan setahun ke depan', () {
      final kpr = owe(480000000, tenor: 240, each: 2000000);
      expect(zakatDebts([kpr], now), 24000000);
      // Tinggal tiga cicilan: seluruh sisanya.
      final end = owe(6000000, tenor: 3, each: 2000000);
      expect(zakatDebts([end], now), 6000000);
    });

    test('utang tanpa tanggal ikut, yang jatuh tempo lama tidak', () {
      expect(zakatDebts([owe(1000)], now), 1000);
      expect(zakatDebts([owe(1000, due: DateTime(2027, 12, 10))], now), 1000);
      expect(zakatDebts([owe(1000, due: DateTime(2027, 12, 11))], now), 0);
      final lend = owe(1000)..kind = DebtKind.lend;
      expect(zakatDebts([lend, owe(1000)..paid = 1000], now), 0);
    });

    testWidgets('piutang ikut dihitung dan bisa dimatikan', (t) async {
      final r = (await t.runAsync(() async {
        final r = await _repo();
        r.settings.goldPrice = 1000000;
        await r.upsert(
          Debt(
            id: 'budi',
            person: 'Budi',
            kind: DebtKind.lend,
            amount: 100000000,
          ),
        );
        return r;
      }))!;
      t.view.physicalSize = const Size(420, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Future<void> settle() async {
        for (var i = 0; i < 5; i++) {
          await t.pump(const Duration(milliseconds: 250));
        }
      }

      await t.pumpWidget(CatatkuApp(repo: r));
      await settle();
      showPanel<void>(
        t.element(find.byType(Shell)),
        (_) => const ZakatSheet(),
      ).ignore();
      await settle();
      expect(find.text('Zakat yang perlu dibayar'), findsOneWidget);
      await t.tap(find.text('Hitung piutang'));
      await settle();
      expect(find.text('Belum mencapai nisab'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  test('peringatan anggaran: 99,6% belum terlampaui', () async {
    final now = DateTime(2026, 12, 10, 12);
    Future<String?> after(int spent, {Json? extra}) async {
      final r = await _repo();
      await r.upsert(Budget(id: 'b', name: 'Bulanan', limit: 1000000));
      final t = _t(spent, now, book: r.defaultBookId, extra: extra);
      await r.upsert(t);
      return budgetWarning(r, t, now);
    }

    expect(await after(500000), isNull);
    expect(await after(996000), 'Anggaran "Bulanan" sudah 99%');
    expect(await after(1000000), 'Anggaran "Bulanan" habis');
    expect(await after(1001000), 'Anggaran "Bulanan" terlampaui (100%)');
    expect(await after(2000000, extra: {'pinjam_id': 'x'}), isNull);
  });

  test('catatan uang pinjaman dibetulkan: utangnya ikut', () async {
    final r = await _repo();
    final day = DateTime(2026, 12, 3);
    await r.upsert(
      Debt(id: 'd', person: 'Budi', amount: 500000, startDate: day),
    );
    Txn note(int v, DateTime at) => Txn(
      id: 'n',
      bookId: r.defaultBookId,
      kind: TxKind.income,
      amount: v,
      accountId: r.accounts.first.id,
      occurredAt: at,
      extra: {'pinjam_id': 'd'},
    );
    final first = note(500000, day.add(const Duration(hours: 9)));
    final next = note(750000, DateTime(2026, 12, 5, 9));
    await r.upsert(next);
    await syncReimburseAfterEdit(r, next, before: first);
    expect(r.debt('d')!.amount, 750000);
    expect(r.debt('d')!.startDate, DateTime(2026, 12, 5));

    // Jumlahnya sudah sengaja dibedakan: tidak disentuh.
    await r.upsert(r.debt('d')!..amount = 900000);
    final last = note(800000, next.occurredAt);
    await r.upsert(last);
    await syncReimburseAfterEdit(r, last, before: next);
    expect(r.debt('d')!.amount, 900000);
  });

  test('ringkasan Excel mengikuti tanggal awal bulan', () async {
    final r = await _repo();
    r.settings.monthStart = 25;
    await r.upsertAll([
      _t(1000, DateTime(2026, 12, 24, 9), book: r.defaultBookId),
      _t(2000, DateTime(2026, 12, 25, 9), book: r.defaultBookId),
      _t(4000, DateTime(2027, 1, 24, 9), book: r.defaultBookId),
    ]);
    final rows = xlsxSheets(r)[1].rows;
    expect([for (final x in rows.skip(1).take(2)) x[2].value], [1000, 6000]);
    expect(rows[1][0].value, XCell.month(DateTime(2026, 11)).value);
  });

  test('hasil investasi tepat setahun lalu dihitung sekali', () {
    final i = Investment(id: 'i', name: 'Obligasi')
      ..trades = [
        for (final d in [10, 11])
          for (final h in [0, 15])
            InvestTrade(
              id: '$d-$h',
              kind: TradeKind.income,
              at: DateTime(2025, 12, d, h),
              qty: 0,
              amount: 100,
            ),
      ];
    expect(incomeLastYear([i], DateTime(2026, 12, 10, 20)), 200);
  });
}
