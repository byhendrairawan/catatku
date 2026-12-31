// Riwayat dompet, mencocokkan saldo, impor dari aplikasi lain, dan pintasan.
import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/csv_import.dart';
import 'package:catatku/domain/csv_text.dart' show parseCsv;
import 'package:catatku/domain/reconcile.dart';
import 'package:catatku/ui/sheets/csv_export.dart' show exportCsv;
import 'package:catatku/ui/sheets/wallet_sheet.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../fixtures/surfaces.dart' show loadAppFonts;

final _now = DateTime.now();
DateTime _ago(int days, [int hour = 9]) =>
    DateTime(_now.year, _now.month, _now.day - days, hour);

Txn _t(
  String id,
  int amount, {
  TxKind kind = TxKind.expense,
  String account = 'a',
  String? to,
  int days = 5,
  String memo = '',
}) => Txn(
  id: id,
  bookId: 'b',
  kind: kind,
  amount: amount,
  accountId: account,
  toAccountId: to,
  categoryId: kind == TxKind.transfer ? null : 'x-${kind.name}',
  occurredAt: _ago(days),
  memo: memo,
);

Future<Repository> _repo([List<Entity> more = const []]) async {
  final r = Repository(null);
  await r.upsertAll([
    Book(id: 'b', name: 'Pribadi'),
    Account(id: 'a', name: 'BCA', initialBalance: 1000000),
    Account(id: 'c', name: 'Tunai'),
    Category(id: 'x-expense', name: 'Lainnya'),
    Category(id: 'x-income', name: 'Lainnya', kind: TxKind.income),
    ...more,
  ]);
  return r;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  group('riwayat dompet', () {
    test('saldo akhir hari runtut sampai saldo awal', () async {
      final r = await _repo([
        _t('1', 100000, days: 3),
        _t('2', 500000, kind: TxKind.income, days: 2),
        _t('3', 200000, kind: TxKind.transfer, to: 'c', days: 2),
        _t('4', 50000, account: 'c', days: 1),
        _t('5', 70000, days: 1),
      ]);
      final days = walletDays(r, r.account('a')!);
      expect([for (final d in days) d.close], [1130000, 1200000, 900000]);
      expect(days.first.close, r.balanceOf(r.account('a')!));
      expect(
        [for (final d in walletDays(r, r.account('c')!)) d.close],
        [150000, 200000],
      );
    });
  });

  group('mencocokkan saldo', () {
    test('selisih dicatat sebagai pengeluaran dan bisa dibatalkan', () async {
      final r = await _repo([_t('1', 100000)]);
      final a = r.account('a')!;
      final undo = await reconcile(r, a, 850000);
      expect(r.balanceOf(r.account('a')!), 850000);
      final added = r.allTxns.first;
      expect((added.kind, added.amount), (TxKind.expense, 50000));
      expect(added.categoryId, 'x-expense');
      expect(driftSince(r, r.account('a')!), 0);
      await undo();
      expect(r.balanceOf(r.account('a')!), 900000);
      expect(r.allTxns.length, 1);
      expect(lastChecked(r.account('a')!), isNull);
    });

    test('membetulkan saldo saja tidak menambah catatan', () async {
      final r = await _repo([_t('1', 100000)]);
      final undo = await reconcile(
        r,
        r.account('a')!,
        1200000,
        fix: GapFix.shift,
      );
      expect(r.balanceOf(r.account('a')!), 1200000);
      expect(r.allTxns.length, 1);
      await undo();
      expect(r.account('a')!.initialBalance, 1000000);
    });

    test('kartu kredit: tagihan lebih besar berarti ada belanja', () async {
      final card = Account(
        id: 'k',
        name: 'Kartu',
        type: AccountType.liability,
        initialBalance: -300000,
      );
      final r = await _repo([card]);
      await reconcile(r, card, -450000);
      expect(r.balanceOf(r.account('k')!), -450000);
      expect(r.allTxns.single.kind, TxKind.expense);
      expect(r.allTxns.single.amount, 150000);
    });

    test('tetap cocok setelah disimpan ulang dari data mentah', () async {
      final r = await _repo([_t('1', 100000)]);
      await reconcile(r, r.account('a')!, 800000);
      final b = Repository(null);
      await b.upsertAll([
        Account.fromJson(r.account('a')!.toJson()),
        for (final t in r.allTxns) Txn.fromJson(t.toJson()),
      ]);
      expect(driftSince(b, b.account('a')!), 0);
    });

    test('catatan lama yang berubah ketahuan, yang baru tidak', () async {
      final r = await _repo([_t('1', 100000)]);
      await reconcile(r, r.account('a')!, 900000, now: _ago(2));
      await r.upsert(_t('2', 30000, days: 1));
      expect(driftSince(r, r.account('a')!), 0);
      await r.upsert(_t('3', 25000, days: 4));
      expect(driftSince(r, r.account('a')!), -25000);
    });

    test('catatan bertanggal nanti tidak dianggap selisih', () async {
      final r = await _repo([_t('1', 100000), _t('2', 400000, days: -3)]);
      await reconcile(r, r.account('a')!, 900000);
      expect(r.allTxns.length, 2);
      expect(r.balanceOf(r.account('a')!), 500000);
      expect(driftSince(r, r.account('a')!), 0);
    });
  });

  group('sebab selisih', () {
    Future<List<(HintKind, String)>> hints(int real, List<Entity> l) async {
      final r = await _repo(l);
      final a = r.account('a')!;
      return [
        for (final h in gapHints(r, a, real - r.balanceToday(a), _now))
          (h.kind, h.txn.id),
      ];
    }

    test('tercatat dua kali didahulukan', () async {
      final got = await hints(1000000, [
        _t('lama', 50000, days: 9),
        _t('1', 50000, memo: 'kopi', days: 3),
        _t('2', 50000, memo: 'kopi', days: 3),
        _t('3', 50000, kind: TxKind.income, days: 2),
        _t('4', 50000, kind: TxKind.income, days: 1),
      ]);
      expect({got[0].$2, got[1].$2}, {'1', '2'});
      expect(got[2], (HintKind.extra, 'lama'));
    });

    test('nol kurang, nol lebih, tertukar, dan salah dompet', () async {
      // Tercatat 25.000, seharusnya 250.000.
      expect(await hints(750000, [_t('1', 25000)]), [
        (HintKind.zeroShort, '1'),
      ]);
      // Tercatat 400.000, seharusnya 40.000.
      expect(await hints(960000, [_t('1', 400000)]), [
        (HintKind.zeroOver, '1'),
      ]);
      // Pemasukan 75.000 tercatat sebagai pengeluaran.
      expect(await hints(1075000, [_t('1', 75000)]), [(HintKind.flipped, '1')]);
      expect(await hints(935000, [_t('1', 65000, account: 'c')]), [
        (HintKind.elsewhere, '1'),
      ]);
      expect(await hints(1000000, [_t('1', 65000, account: 'c')]), isEmpty);
    });

    test('membetulkan yang ditunjuk memang menutup selisihnya', () async {
      final r = await _repo([_t('1', 25000)]);
      final a = r.account('a')!;
      final t = gapHints(r, a, 750000 - r.balanceOf(a), _now).single.txn;
      await r.upsert(t..amount *= 10);
      expect(r.balanceOf(a), 750000);
    });
  });

  group('impor dari aplikasi lain', () {
    CsvResult read(
      Repository r,
      String csv,
      CsvColumns c, {
      bool create = true,
    }) => readCsv(
      r,
      parseCsv(csv),
      c,
      header: true,
      accountId: 'a',
      create: create,
    );
    const cols = CsvColumns(
      date: 0,
      kind: 1,
      category: 2,
      account: 3,
      toAccount: 4,
      amount: 5,
      memo: 6,
    );

    test('ekspor Money Manager: Exp., Income, dan kolom subkategori', () async {
      final r = await _repo();
      final x = read(
        r,
        'Period,Accounts,Category,Subcategory,Note,Income/Expense,Amount\n'
        '2026-12-01,GoPay,Food,Coffee,kopi,Exp.,25000\n'
        '2026-12-02,BCA,Salary,,gaji,Income,5000000',
        const CsvColumns(
          date: 0,
          account: 1,
          category: 2,
          subcategory: 3,
          memo: 4,
          kind: 5,
          amount: 6,
        ),
      );
      expect([for (final t in x.txns) t.kind], [TxKind.expense, TxKind.income]);
      expect(
        [for (final c in x.categories) c.name],
        ['Food', 'Coffee', 'Salary'],
      );
    });

    test('dompet, kategori, dan subkategori baru dibuat sekali', () async {
      final r = await _repo();
      final x = read(
        r,
        'Date,Type,Category,Account,To,Amount,Note\n'
        '2026-12-01,Expense,Food > Coffee,GoPay,,25000,a\n'
        '2026-12-02,Expense,Food > Coffee,gopay,,20000,b\n'
        '2026-12-03,Expense,Food,BCA,,90000,c\n'
        '2026-12-04,Income,Salary,BCA,,5000000,d',
        cols,
      );
      expect([for (final a in x.accounts) a.name], ['GoPay']);
      expect(x.accounts.single.kind, 'ewallet');
      expect(
        [for (final c in x.categories) c.name],
        ['Food', 'Coffee', 'Salary'],
      );
      expect(x.categories[1].parentId, x.categories[0].id);
      expect(x.txns[2].accountId, 'a');
      expect(x.skipped, 0);
      // Hanya yang dipakai yang disimpan.
      expect(
        x.entitiesFor([x.txns.last]).whereType<Category>().single.name,
        'Salary',
      );
      await r.upsertAll(x.entitiesFor(x.txns));
      expect(r.byPath(TxKind.expense, 'Food/Coffee')!.name, 'Coffee');
    });

    test('tanpa membuat baru, masuk ke dompet pilihan', () async {
      final r = await _repo();
      final x = read(
        r,
        'Date,Type,Category,Account,To,Amount,Note\n'
        '2026-12-01,Expense,Food,GoPay,,25000,a',
        cols,
        create: false,
      );
      expect([...x.accounts, ...x.categories], isEmpty);
      expect(x.txns.single.accountId, 'a');
      expect(x.txns.single.categoryId, 'x-expense');
    });

    test('nomor rekening tidak dijadikan dompet', () async {
      final r = await _repo();
      final x = read(
        r,
        'Date,Type,Category,Account,To,Amount,Note\n'
        '2026-12-01,,,1234567890,,-25000,a',
        cols,
      );
      expect(x.accounts, isEmpty);
      expect(x.txns.single.accountId, 'a');
    });

    test('transfer satu baris dan dua baris', () async {
      final r = await _repo();
      final x = read(
        r,
        'Date,Type,Category,Account,To,Amount,Note\n'
        '2026-12-01,Transfer,,BCA,Tunai,100000,\n'
        '2026-12-02,Transfer Out,,BCA,,70000,\n'
        '2026-12-02,Transfer In,,Tunai,,70000,\n'
        '2026-12-03,Transfer Out,,BCA,,55000,',
        cols,
      );
      expect(
        [for (final t in x.txns) (t.kind, t.accountId, t.toAccountId)],
        [(TxKind.transfer, 'a', 'c'), (TxKind.transfer, 'a', 'c')],
      );
      expect(x.skipped, 1);
    });

    test('tanggal gaya Amerika dibaca sama di seluruh berkas', () async {
      expect(monthFirst(['12/05/2026', '12/25/2026']), isTrue);
      expect(monthFirst(['12/05/2026', '25/12/2026']), isFalse);
      expect(monthFirst(['12/05/2026']), isFalse);
      final r = await _repo();
      final x = read(
        r,
        'Date,Type,Category,Account,To,Amount,Note\n'
        '12/05/2026,Expense,,BCA,,1000,\n'
        '12/25/2026,Expense,,BCA,,1000,',
        cols,
      );
      expect(
        [for (final t in x.txns) (t.occurredAt.month, t.occurredAt.day)],
        [(12, 5), (12, 25)],
      );
    });

    test('ekspor Catatku kembali utuh di aplikasi kosong', () async {
      final r = await _repo([
        Category(id: 's', name: 'Kopi')..parentId = 'x-expense',
        _t('1', 100000, memo: 'makan'),
        _t('2', 20000)..categoryId = 's',
        _t('3', 200000, kind: TxKind.transfer, to: 'c'),
        _t('4', 900000, kind: TxKind.income),
      ]);
      final empty = Repository(null);
      await empty.upsert(Book(id: 'b', name: 'Pribadi'));
      final x = readCsv(
        empty,
        parseCsv(exportCsv(r)),
        const CsvColumns(
          date: 0,
          time: 1,
          kind: 2,
          category: 3,
          account: 4,
          toAccount: 5,
          amount: 6,
          book: 7,
          memo: 8,
        ),
        header: true,
        create: true,
      );
      await empty.upsertAll(x.entitiesFor(x.txns));
      int balance(Repository r, String n) {
        final a = r.accounts.firstWhere((a) => a.name == n);
        return r.balanceOf(a) - a.initialBalance;
      }

      for (final n in ['BCA', 'Tunai']) {
        expect(balance(empty, n), balance(r, n), reason: n);
      }
      expect(x.skipped, 0);
    });
  });

  testWidgets('alur mencocokkan lewat layar', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final r = await _repo([_t('1', 100000, memo: 'servis')]);
    await t.pumpWidget(
      AppScope(
        repo: r,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => openWallet(c, r.account('a')!),
                child: const Text('buka'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('buka'));
    await t.pumpAndSettle();
    expect(find.text('Belum pernah dicocokkan'), findsOneWidget);
    await t.tap(find.text('Cocokkan saldo'));
    await t.pumpAndSettle();
    // Nol juga jawaban yang sah.
    await t.enterText(find.byType(TextField), '0');
    await t.pumpAndSettle();
    expect(find.text('Catat sebagai pengeluaran'), findsOneWidget);
    await t.enterText(find.byType(TextField), '1000000');
    await t.pumpAndSettle();
    expect(find.textContaining('Tanpa catatan ini'), findsOneWidget);
    await t.enterText(find.byType(TextField), '900000');
    await t.pumpAndSettle();
    await t.tap(find.text('Sudah sama, tandai cocok'));
    await t.pumpAndSettle();
    expect(find.text('Dicocokkan hari ini'), findsOneWidget);
    expect(r.allTxns.length, 1);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle(const Duration(seconds: 6));
  });
}
