import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/txn_links.dart';
import 'package:flutter_test/flutter_test.dart';

Future<(Repository, Txn)> _setup() async {
  final r = Repository(null);
  final expense = Txn(
    id: 'e1',
    bookId: 'b',
    kind: TxKind.expense,
    amount: 200000,
    categoryId: 'makan',
    accountId: 'pribadi',
    occurredAt: DateTime(2026, 12, 1, 12),
    memo: 'makan klien',
    reimburse: 1,
  );
  await r.upsertAll([
    Book(id: 'b', name: 'Pribadi'),
    Account(id: 'pribadi', name: 'Rekening pribadi', initialBalance: 1000000),
    Account(id: 'kas', name: 'Kas', initialBalance: 0),
    Category(id: 'makan', name: 'Makanan', kind: TxKind.expense),
    Category(id: 'rb', name: 'Reimburse', kind: TxKind.income),
    expense,
  ]);
  return (r, expense);
}

int _bal(Repository r, String id) => r.balanceOf(r.account(id)!);

void main() {
  group('reimburse', () {
    test('diganti: uang masuk tepat sekali ke dompet tujuan', () async {
      final (r, e) = await _setup();
      expect(_bal(r, 'pribadi'), 800000);
      await settleReimburse(r, e, 'pribadi');
      await settleReimburse(r, e, 'kas'); // ditekan dua kali
      final incomes = r.allTxns.where((t) => t.reimburseOf == 'e1').toList();
      expect(incomes, hasLength(1));
      expect(incomes.single.categoryId, 'rb');
      expect(e.reimburse, 2);
      expect(_bal(r, 'pribadi'), 1000000);
      expect(_bal(r, 'kas'), 0);
    });

    test('dua perangkat menandai diganti: id sama, tidak dobel', () async {
      final (a, e) = await _setup();
      final (b, e2) = await _setup();
      final x = await settleReimburse(a, e, 'pribadi');
      final y = await settleReimburse(b, e2, 'pribadi');
      expect(x.id, y.id);
      await a.applyRemote(tTxns, y.toJson()..['updated_at'] = '2100-01-01');
      expect(a.allTxns.where((t) => t.reimburseOf == 'e1'), hasLength(1));
    });

    test(
      'hapus pengeluaran ikut menghapus penggantian, batalkan memulihkan',
      () async {
        final (r, e) = await _setup();
        await settleReimburse(r, e, 'kas');
        expect(_bal(r, 'pribadi') + _bal(r, 'kas'), 1000000);
        final snap = await deleteTxnLinked(r, e);
        expect(r.allTxns, isEmpty);
        expect(_bal(r, 'pribadi'), 1000000);
        expect(_bal(r, 'kas'), 0);
        await restoreTxns(r, snap);
        expect(r.allTxns, hasLength(2));
        expect(r.allTxns.firstWhere((t) => t.id == 'e1').reimburse, 2);
        expect(_bal(r, 'kas'), 200000);
      },
    );

    test('hapus penggantian: pengeluaran kembali menunggu diganti', () async {
      final (r, e) = await _setup();
      final inc = await settleReimburse(r, e, 'kas');
      final snap = await deleteTxnLinked(r, inc);
      final back = r.allTxns.single;
      expect(back.id, 'e1');
      expect(back.reimburse, 1);
      // Bisa ditandai diganti lagi tanpa dobel.
      await settleReimburse(r, back, 'kas');
      expect(r.allTxns.where((t) => t.reimburseOf == 'e1'), hasLength(1));
      await deleteTxnLinked(r, r.allTxns.firstWhere((t) => t.id != 'e1'));
      await restoreTxns(r, snap);
      expect(r.allTxns.firstWhere((t) => t.id == 'e1').reimburse, 2);
    });

    test('ubah jumlah/buku pengeluaran: penggantian ikut', () async {
      final (r, e) = await _setup();
      await settleReimburse(r, e, 'kas');
      final edited = Txn.fromJson(e.toJson())
        ..amount = 250000
        ..bookId = 'b2';
      await r.upsert(edited);
      await syncReimburseAfterEdit(r, edited, before: e);
      final inc = reimburseIncomeOf(r, 'e1')!;
      expect(inc.amount, 250000);
      expect(inc.bookId, 'b2');
      expect(_bal(r, 'pribadi') + _bal(r, 'kas'), 1000000);
    });

    test('pengeluaran diubah jadi pemasukan: penggantian dibatalkan', () async {
      final (r, e) = await _setup();
      await settleReimburse(r, e, 'kas');
      final edited = Txn.fromJson(e.toJson())
        ..kind = TxKind.income
        ..reimburse = 0;
      await r.upsert(edited);
      await syncReimburseAfterEdit(r, edited, before: e);
      expect(reimburseIncomeOf(r, 'e1'), isNull);
    });
  });

  group('pembayaran utang', () {
    test('hapus/ubah transaksi pembayaran menyesuaikan sisa utang', () async {
      final r = Repository(null);
      final d = Debt(
        id: 'd1',
        person: 'Leasing',
        amount: 1000000,
        paid: 300000,
        payments: [GoalDeposit(DateTime(2026, 12, 1), 300000)],
      );
      final pay = Txn(
        id: 'p1',
        bookId: 'b',
        kind: TxKind.expense,
        amount: 300000,
        occurredAt: DateTime(2026, 12, 1),
        extra: {'debt_id': 'd1'},
      );
      await r.upsertAll([d, pay]);
      final edited = Txn.fromJson(pay.toJson())..amount = 350000;
      await r.upsert(edited);
      await syncReimburseAfterEdit(r, edited, before: pay);
      expect(r.debt('d1')!.paid, 350000);
      expect(r.debt('d1')!.payments.single.amount, 350000);
      final snap = await deleteTxnLinked(r, edited);
      expect(r.debt('d1')!.paid, 0);
      expect(r.debt('d1')!.payments, isEmpty);
      expect(r.debt('d1')!.remaining, 1000000);
      await restoreTxns(r, snap);
      expect(r.debt('d1')!.paid, 350000);
      expect(r.allTxns.single.amount, 350000);
    });
  });
}
