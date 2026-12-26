import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/patungan_ops.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/txn_links.dart';
import 'package:catatku/domain/patungan.dart';
import 'package:catatku/ui/sheets/reimburse_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<Repository> _repo({int amount = 20000, String? from}) async {
  final r = Repository(null);
  await r.upsertAll([
    Book(id: 'b', name: 'Pribadi'),
    Account(id: 'bca', name: 'BCA', initialBalance: 100000),
    Account(id: 'kas', name: 'Kas', initialBalance: 0),
    Txn(
      id: 'e',
      bookId: 'b',
      kind: TxKind.expense,
      amount: amount,
      accountId: 'bca',
      occurredAt: DateTime(2026, 12, 1),
      memo: 'parkir',
      reimburse: 1,
    )..reimburseFrom = from,
  ]);
  return r;
}

Txn _e(Repository r) => r.txn('e')!;
int _bal(Repository r) =>
    r.balanceOf(r.account('bca')!) + r.balanceOf(r.account('kas')!);

Future<Txn> _edit(Repository r, Txn t, void Function(Txn) change) async {
  final d = Txn.fromJson(t.toJson());
  change(d);
  await r.upsert(d);
  await syncReimburseAfterEdit(r, d, before: t);
  return d;
}

void main() {
  test('dicicil: sisa berkurang, lunas setelah semuanya masuk', () async {
    final r = await _repo(from: ' Kantor ');
    expect(_e(r).reimburseFrom, 'Kantor');
    final a = await settleReimburse(r, _e(r), 'kas', amount: 10000);
    expect((_e(r).reimburse, r.reimburseLeft(_e(r))), (1, 10000));
    expect(a.memo, 'Cicilan penggantian dari Kantor: parkir');
    expect(a.personal, isFalse);
    expect(_bal(r), 90000);
    // Cicilan kedua sama besar tetap catatan tersendiri.
    await settleReimburse(r, _e(r), 'bca', amount: 10000);
    expect((_e(r).reimburse, r.reimburseLeft(_e(r))), (2, 0));
    expect(r.reimbursementsOf('e'), hasLength(2));
    expect(_bal(r), 100000);
    await settleReimburse(r, _e(r), 'kas');
    expect(r.reimbursementsOf('e'), hasLength(2));
  });

  test('tidak bisa melebihi sisanya', () async {
    final r = await _repo();
    await settleReimburse(r, _e(r), 'kas', amount: 15000);
    final x = await settleReimburse(r, _e(r), 'kas', amount: 99000);
    expect((x.amount, _e(r).reimburse), (5000, 2));
  });

  test('cicilan yang sama dari dua perangkat tidak dobel', () async {
    final a = await _repo(), b = await _repo();
    final x = await settleReimburse(a, _e(a), 'kas', amount: 5000);
    final y = await settleReimburse(b, _e(b), 'kas', amount: 5000);
    final z = await settleReimburse(b, _e(b), 'kas', amount: 7000);
    expect(x.id, y.id);
    expect(z.id, isNot(y.id));
  });

  test('hapus satu cicilan mengembalikan sisanya, bisa dibatalkan', () async {
    final r = await _repo();
    final a = await settleReimburse(r, _e(r), 'kas', amount: 8000);
    await settleReimburse(r, _e(r), 'kas');
    final snap = await deleteTxnLinked(r, a);
    expect((_e(r).reimburse, r.reimburseLeft(_e(r))), (1, 8000));
    await restoreTxns(r, snap);
    expect(_e(r).reimburse, 2);
  });

  test('Tempat sampah: cicilan kembali bersama pengeluarannya', () async {
    final r = await _repo();
    final wrong = await settleReimburse(r, _e(r), 'kas', amount: 3000);
    await deleteTxnLinked(r, wrong);
    await settleReimburse(r, _e(r), 'kas', amount: 5000);
    await settleReimburse(r, _e(r), 'kas', amount: 6000);
    await deleteTxnLinked(r, _e(r));
    expect(r.allTxns, isEmpty);
    expect(_bal(r), 100000);
    // Yang dihapus sendiri sebelumnya tidak ikut kembali.
    await restoreFromTrash(r, _e(r));
    expect(r.reimbursementsOf('e'), hasLength(2));
    expect((_e(r).reimburse, r.reimburseLeft(_e(r))), (1, 9000));
    // Dikembalikan sendiri: dihitung lagi.
    await restoreFromTrash(r, r.txn(wrong.id)!);
    expect(r.reimburseLeft(_e(r)), 6000);
  });

  test('mengembalikan satu cicilan membawa pasangannya', () async {
    final r = await _repo();
    final a = await settleReimburse(r, _e(r), 'kas', amount: 5000);
    await settleReimburse(r, _e(r), 'kas');
    await deleteTxnLinked(r, _e(r));
    await restoreFromTrash(r, r.txn(a.id)!);
    expect(r.allTxns, hasLength(3));
    expect(_e(r).reimburse, 2);
    await deleteTxnLinked(r, _e(r));
    expect(await purgeTxns(r, [r.txn(a.id)!]), 3);
  });

  test('catatan versi lama yang lunas sekaligus tetap kembali', () async {
    final r = await _repo();
    final x = await settleReimburse(r, _e(r), 'kas');
    await r.upsertAll([_e(r)..deleted = true, x..deleted = true]);
    await restoreFromTrash(r, _e(r));
    expect(r.reimbursementsOf('e'), hasLength(1));
    expect(_e(r).reimburse, 2);
  });

  test('ubah jumlah pengeluaran atau cicilan menghitung ulang', () async {
    final r = await _repo();
    await settleReimburse(r, _e(r), 'kas', amount: 10000);
    await _edit(r, _e(r), (t) => t.memo = 'tol');
    expect(r.reimbursementsOf('e'), hasLength(1));
    final b = await settleReimburse(r, _e(r), 'kas');
    await _edit(r, _e(r), (t) => t.amount = 25000);
    expect((_e(r).reimburse, r.reimburseLeft(_e(r))), (1, 5000));
    await _edit(r, r.txn(b.id)!, (t) => t.amount = 15000);
    expect(_e(r).reimburse, 2);
    await _edit(r, r.txn(b.id)!, (t) => t.kind = TxKind.expense);
    expect(r.txn(b.id)!.reimburseOf, isNull);
    expect(r.reimburseLeft(_e(r)), 15000);
    await _edit(r, _e(r), (t) => t.reimburse = 0);
    expect(r.reimbursementsOf('e'), isEmpty);
  });

  test('lunas tanpa uang masuk (catatan lama) tidak punya sisa', () async {
    final r = await _repo();
    await r.upsert(_e(r)..reimburse = 2);
    expect(r.reimburseLeft(_e(r)), 0);
  });

  test('nama pengganti: patungan, saran, dan kelompok', () async {
    final r = await _repo(from: 'Kantor');
    await savePatungan(
      r,
      const Patungan(people: ['Saya', 'Budi'], total: 50000),
      title: 'Bakso',
      accountId: 'bca',
      categoryId: null,
    );
    await r.upsert(
      Txn(
        id: 'x',
        bookId: 'b',
        kind: TxKind.expense,
        amount: 1000,
        occurredAt: DateTime(2026),
        reimburse: 1,
      )..reimburseFrom = 'kantor',
    );
    expect(r.reimbursePayers, ['Budi', 'Kantor']);
    final g = reimburseByPayer(r.allTxns.where((t) => t.reimburse == 1));
    expect(
      [for (final (n, l) in g) (n, l.length)],
      [('Budi', 1), ('Kantor', 2)],
    );
  });

  Future<void> show(
    WidgetTester t,
    Repository r,
    void Function(BuildContext) open,
  ) async {
    t.view.physicalSize = const Size(390, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      AppScope(
        repo: r,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => open(c),
                child: const Text('buka'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('buka'));
    await t.pumpAndSettle();
  }

  testWidgets('lembar bayar: 20 ribu dibayar 10 ribu', (t) async {
    final r = await _repo(from: 'Kantor');
    await show(t, r, (c) => openReimbursePay(c, _e(r)));
    await t.enterText(find.byType(TextField).first, '30000');
    await t.tap(find.text('Simpan'));
    await t.pump();
    expect(r.reimbursementsOf('e'), isEmpty);
    await t.enterText(find.byType(TextField).first, '10000');
    await t.pump();
    expect(find.textContaining('masih sisa'), findsOneWidget);
    await t.tap(find.text('Simpan'));
    await t.pumpAndSettle();
    expect((_e(r).reimburse, r.reimburseLeft(_e(r))), (1, 10000));
  });

  testWidgets('memilih siapa yang mengganti', (t) async {
    final r = await _repo(from: 'Bu Rina');
    ({bool on, String? from})? got;
    await show(t, r, (c) async => got = await askReimbursePayer(c));
    expect(find.text('Bukan reimburse'), findsNothing);
    await t.tap(find.text('Bu Rina'));
    await t.pumpAndSettle();
    expect(got, (on: true, from: 'Bu Rina'));
  });
}
