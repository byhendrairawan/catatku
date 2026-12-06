import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('kategori kembar digabung, catatan & anggaran ikut pindah', () async {
    final r = Repository(null);
    await r.upsertAll([
      Category(id: 'a', name: 'Sosial', kind: TxKind.expense, sort: 1),
      Category(id: 'b', name: 'sosial ', kind: TxKind.expense, sort: 9),
      Category(id: 'a1', name: 'Arisan', kind: TxKind.expense)..parentId = 'a',
      Category(id: 'b1', name: 'Arisan', kind: TxKind.expense)..parentId = 'b',
      Category(id: 'b2', name: 'Kondangan', kind: TxKind.expense)
        ..parentId = 'b',
      Category(id: 'inc', name: 'Sosial', kind: TxKind.income),
      Txn(
        id: 't1',
        bookId: 'x',
        kind: TxKind.expense,
        amount: 100,
        categoryId: 'b1',
        occurredAt: DateTime(2026),
      ),
      Txn(
        id: 't2',
        bookId: 'x',
        kind: TxKind.expense,
        amount: 50,
        categoryId: 'b',
        occurredAt: DateTime(2026),
      )..splits = [TxSplit('b', 20), TxSplit('b2', 30)],
      Budget(
        id: 'g',
        name: 'Sosial',
        limit: 1000,
        items: [BudgetItem('a', 0), BudgetItem('b', 0)],
      ),
    ]);
    expect(await mergeDuplicateCategories(r), 2);
    final exp = r.rootsOf(TxKind.expense);
    expect(exp.map((c) => c.id), ['a']);
    expect(r.childrenOf('a').map((c) => c.id), containsAll(['a1', 'b2']));
    expect(r.childrenOf('a'), hasLength(2));
    final t1 = r.allTxns.firstWhere((t) => t.id == 't1');
    final t2 = r.allTxns.firstWhere((t) => t.id == 't2');
    expect(t1.categoryId, 'a1');
    expect(t2.categoryId, 'a');
    expect(t2.splits.map((s) => s.categoryId), ['a', 'b2']);
    expect(r.budgets.single.items.map((i) => i.categoryId), ['a']);
    // Pendapatan "Sosial" berbeda jenis, tidak ikut digabung.
    expect(r.rootsOf(TxKind.income).map((c) => c.id), ['inc']);
    // Dijalankan lagi tidak mengubah apa-apa.
    expect(await mergeDuplicateCategories(r), 0);
  });

  test('arsip tersimpan di extra', () {
    final t = Txn(
      id: 't',
      bookId: 'x',
      kind: TxKind.expense,
      amount: 1,
      occurredAt: DateTime(2026),
    );
    expect(t.archived, isFalse);
    t.archived = true;
    final back = Txn.fromJson(t.toJson());
    expect(back.archived, isTrue);
    back.archived = false;
    expect(back.extra.containsKey('archived'), isFalse);
  });
}
