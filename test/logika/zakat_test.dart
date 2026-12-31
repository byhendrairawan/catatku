import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/sedekah.dart';
import 'package:catatku/domain/tax_recap.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('z.db'),
  );
  r.settings.onboarded = true;
  await r.removeSamples();
  return r;
}

Category _cat(Repository r, TxKind k, String name) =>
    r.categoriesOf(k).firstWhere((c) => c.name == name);

Txn _t(Repository r, TxKind k, String cat, int v, DateTime at) => Txn(
  id: newId(),
  bookId: r.defaultBookId,
  kind: k,
  amount: v,
  categoryId: _cat(r, k, cat).id,
  accountId: r.accounts.first.id,
  occurredAt: at,
);

void main() {
  test('hanya zakat penghasilan yang mengurangi pajak', () async {
    final r = await _repo();
    await r.upsertAll([
      _t(r, TxKind.income, 'Gaji', 150000000, DateTime(2025, 1, 5)),
      _t(
        r,
        TxKind.expense,
        'Zakat emas & tabungan',
        5000000,
        DateTime(2025, 2, 1),
      ),
      _t(r, TxKind.expense, 'Zakat fitrah', 50000, DateTime(2025, 3, 1)),
      _t(r, TxKind.expense, 'Zakat pertanian', 70000, DateTime(2025, 3, 2)),
      _t(r, TxKind.expense, 'Zakat penghasilan', 300000, DateTime(2025, 4, 1)),
    ]);
    expect(taxRecap(r, 2025, DateTime(2026, 2)).zakat, 300000);
  });

  test('uang arisan dan jual barang bukan penghasilan untuk zakat', () async {
    final r = await _repo();
    final now = DateTime(2026, 12, 20);
    await r.upsertAll([
      _t(r, TxKind.income, 'Gaji', 5000000, DateTime(2026, 12, 2)),
      _t(r, TxKind.income, 'Dapat arisan', 10000000, DateTime(2026, 12, 3)),
      _t(r, TxKind.income, 'Jual barang bekas', 2000000, DateTime(2026, 12, 4)),
    ]);
    final x = sedekahMonth(r, now);
    expect(x.income, 5000000);
    expect(x.yearIncome, 5000000);
  });
}
