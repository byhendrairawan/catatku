import 'dart:convert';

import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/db_factory_io.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/vehicle.dart';
import 'package:catatku/ui/sheets/csv_export.dart' show exportCsv;
import 'package:catatku/ui/screens/stats_screen.dart';
import 'package:catatku/ui/sheets/csv_import_sheet.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

Txn _t(
  String cat,
  int amount, {
  TxKind kind = TxKind.expense,
  String memo = '',
  String book = 'b1',
  String? acc,
}) => Txn(
  id: newId(),
  bookId: book,
  kind: kind,
  amount: amount,
  categoryId: cat.isEmpty ? null : cat,
  accountId: acc,
  occurredAt: DateTime(2026, 12, 3, 9),
  memo: memo,
);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('batas aman per hari', () {
    test('anggaran per kategori tidak dipakai sebagai batas menyeluruh', () {
      final food = Budget(
        id: 'x',
        name: 'Makan',
        limit: 1500000,
        items: [BudgetItem('makan', 1500000)],
      );
      expect(overallMonthlyBudget([food], null), isNull);
      // Tanpa anggaran menyeluruh, batas aman memakai pemasukan: gaji 8 jt,
      // sewa 3 jt, makan 500 rb => masih ada sisa, bukan 0.
      final txns = [
        _t('gaji', 8000000, kind: TxKind.income),
        _t('sewa', 3000000),
        _t('makan', 500000),
      ];
      final cur = DateRange(DateTime(2026, 12, 1), DateTime(2026, 12, 31));
      final prev = DateRange(DateTime(2026, 11, 1), DateTime(2026, 11, 30));
      final ins = monthInsight(
        txns,
        cur,
        prev,
        DateTime(2026, 12, 3),
        budget: overallMonthlyBudget([food], null),
      );
      expect(ins.safePerDay, greaterThan(0));
    });

    test('anggaran menyeluruh dipakai, anggaran buku lain diabaikan', () {
      final all = Budget(id: 'a', name: 'Bulanan', limit: 5000000);
      final other = Budget(
        id: 'b',
        bookId: 'usaha',
        name: 'Usaha',
        limit: 9000000,
      );
      final weekly = Budget(
        id: 'c',
        name: 'Mingguan',
        limit: 700000,
        cycle: Cycle.week,
      );
      expect(overallMonthlyBudget([all, other, weekly], 'b1'), 5000000);
      expect(overallMonthlyBudget([other], 'usaha'), 9000000);
      // Anggaran semua buku sudah memuat belanja buku usaha.
      expect(overallMonthlyBudget([all, other], null), 5000000);
    });
  });

  group('statistik', () {
    final parents = {'nasi': 'makan'};
    test('irisan "Tanpa kategori" hanya berisi catatan tanpa kategori', () {
      final none = _t('', 10000);
      final food = _t('makan', 20000);
      final rice = _t('nasi', 30000);
      expect(inCategorySlice(none, null, parents), isTrue);
      expect(inCategorySlice(food, null, parents), isFalse);
      expect(inCategorySlice(rice, null, parents), isFalse);
      expect(inCategorySlice(rice, 'makan', parents), isTrue);
      expect(inCategorySlice(food, 'makan', parents), isTrue);
    });

    test('rincian irisan tidak memuat reimburse kantor', () {
      final office = _t('makan', 50000)..reimburse = 1;
      expect(inCategorySlice(office, 'makan', parents), isFalse);
    });

    test(
      'pencarian: kategori induk, akun, transfer, dan jumlah bertitik',
      () async {
        final r = Repository(null);
        await r.upsertAll([
          Category(id: 'makan', name: 'Makanan', kind: TxKind.expense),
          Category(id: 'nasi', name: 'Nasi & lauk', kind: TxKind.expense)
            ..parentId = 'makan',
          Account(id: 'gopay', name: 'GoPay'),
        ]);
        final rice = _t('nasi', 25000, acc: 'gopay');
        expect(txnMatches(r, rice, 'makanan'), isTrue);
        expect(txnMatches(r, rice, 'gopay'), isTrue);
        expect(txnMatches(r, rice, '25.000'), isTrue);
        expect(txnMatches(r, rice, 'Rp25.000'), isTrue);
        expect(txnMatches(r, rice, 'bensin'), isFalse);
        final split = _t('', 40000)
          ..splits = [TxSplit('makan', 30000), TxSplit('x', 10000)];
        expect(txnMatches(r, split, 'makanan'), isTrue);
        final tr = _t('', 100000, kind: TxKind.transfer);
        expect(txnMatches(r, tr, 'transfer'), isTrue);
        expect(txnMatches(r, tr, 'tanpa kategori'), isFalse);
      },
    );
  });

  group('tanggal kendaraan tidak meluap ke bulan berikutnya', () {
    test('servis 6 bulan dari 31 Agustus jatuh di akhir Februari', () {
      final v = Vehicle(
        id: 'v',
        name: 'Motor',
        lastServiceAt: DateTime(2026, 8, 31),
      )..serviceMonths = 6;
      expect(nextServiceDate(v), DateTime(2027, 2, 28));
      expect(addMonths(DateTime(2027, 12, 31), 2), DateTime(2028, 2, 29));
    });

    test('pajak jatuh 29 Februari maju ke 28 Februari tahun depan', () {
      final v = Vehicle(id: 'v', name: 'Mobil', taxDue: DateTime(2028, 2, 29));
      applyVehicleCost(v, VehicleCost.tax, DateTime(2028, 2, 20), null);
      expect(v.taxDue, DateTime(2029, 2, 28));
      final p = Vehicle(
        id: 'p',
        name: 'Mobil',
        plateDue: DateTime(2028, 2, 29),
        taxDue: DateTime(2028, 2, 29),
      );
      applyVehicleCost(p, VehicleCost.plate, DateTime(2028, 2, 20), null);
      expect(p.plateDue, DateTime(2033, 2, 28));
      expect(p.taxDue, DateTime(2029, 2, 28));
    });
  });

  group('penyimpanan kunci Linux', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const ch = MethodChannel('catatku/keyvault');
    String? stored;
    setUp(() {
      stored = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ch, (call) async {
            switch (call.method) {
              case 'read':
                return stored;
              case 'write':
                stored = call.arguments as String;
                return null;
            }
            return null;
          });
    });
    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ch, null),
    );

    test('membaca kunci yang disimpan plugin lama (objek JSON)', () async {
      stored = jsonEncode({'catatku_db_key_v1': 'abc', 'lain': 'x'});
      expect(await LinuxKeyVault().read(), 'abc');
    });

    test('kosong = null; menulis mempertahankan isi lain', () async {
      expect(await LinuxKeyVault().read(), isNull);
      stored = jsonEncode({'lain': 'x'});
      await LinuxKeyVault().write('k1');
      expect(jsonDecode(stored!), {'lain': 'x', 'catatku_db_key_v1': 'k1'});
      expect(await LinuxKeyVault().read(), 'k1');
    });

    test('keyring dibatalkan: galat biasa, bukan aplikasi tertutup', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            ch,
            (call) async =>
                throw PlatformException(code: 'Cancelled', message: 'batal'),
          );
      expect(LinuxKeyVault().read(), throwsA(isA<PlatformException>()));
    });
  });

  testWidgets('impor CSV hasil ekspor Catatku: jam dan buku tetap', (t) async {
    final src = Repository(null);
    await t.runAsync(
      () => src.upsertAll([
        Book(id: 'b1', name: 'Pribadi'),
        Book(id: 'b2', name: 'Usaha'),
        Account(id: 'a1', name: 'Tunai'),
        Category(id: 'c1', name: 'Makanan', kind: TxKind.expense),
        Txn(
          id: 't1',
          bookId: 'b2',
          kind: TxKind.expense,
          amount: 42000,
          categoryId: 'c1',
          accountId: 'a1',
          occurredAt: DateTime(2026, 12, 2, 19, 45),
          memo: 'makan malam',
        ),
      ]),
    );
    final csv = exportCsv(src);
    final dst = Repository(null);
    await t.runAsync(
      () => dst.upsertAll([
        Book(id: 'p', name: 'Pribadi'),
        Book(id: 'u', name: 'Usaha'),
        Account(id: 'a', name: 'Tunai'),
        Category(id: 'm', name: 'Makanan', kind: TxKind.expense),
      ]),
    );
    await t.pumpWidget(
      AppScope(
        repo: dst,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: SingleChildScrollView(child: CsvImportSheet(initial: csv)),
          ),
        ),
      ),
    );
    await t.pump();
    final btn = find.text('Impor 1 transaksi');
    await t.ensureVisible(btn);
    await t.tap(btn);
    await t.pump();
    final got = dst.allTxns.single;
    expect(got.occurredAt, DateTime(2026, 12, 2, 19, 45));
    expect(got.bookId, 'u');
    expect(got.categoryId, 'm');
    expect(got.accountId, 'a');
    expect(got.amount, 42000);
  });
}
