import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/quick_entry.dart';
import 'package:catatku/domain/profiles.dart';
import 'package:flutter_test/flutter_test.dart';

Category? byName(Repository r, String name, {String? parent}) => r.categories
    .where(
      (c) =>
          c.name == name &&
          (parent == null || r.category(c.parentId)?.name == parent),
    )
    .firstOrNull;

void main() {
  late Repository repo;
  setUp(() async {
    repo = Repository(null);
    await seedDefaults(repo);
  });

  test('kategori bawaan punya subkategori khas Indonesia', () {
    final makan = byName(repo, 'Makanan')!;
    expect(
      repo.childrenOf(makan.id).map((c) => c.name),
      containsAll(['Nasi & lauk', 'Minuman & es', 'Air galon']),
    );
    expect(byName(repo, 'Uang semester', parent: 'Pendidikan'), isNotNull);
    expect(byName(repo, 'Kondangan', parent: 'Sosial'), isNotNull);
    expect(byName(repo, 'Kiriman/uang saku'), isNotNull);
    // daftar kategori utama tidak memuat subkategori
    expect(
      repo.rootsOf(TxKind.expense).any((c) => c.name == 'Nasi & lauk'),
      isFalse,
    );
    final tree = repo.treeOf(TxKind.expense);
    final i = tree.indexOf(makan);
    expect(tree[i + 1].parentId, makan.id);
    final nasi = byName(repo, 'Nasi & lauk')!;
    expect(repo.rootId(nasi.id), makan.id);
    expect(repo.catLabel(nasi.id), 'Makanan › Nasi & lauk');
  });

  test('migrasi menambah subkategori tanpa duplikat', () async {
    final before = repo.allCategories.length;
    await migrateCategories(repo);
    expect(repo.allCategories.length, before);
    final r2 = Repository(null);
    await r2.upsert(Category(id: 'm', name: 'Makanan', kind: TxKind.expense));
    await migrateCategories(r2);
    expect(r2.childrenOf('m').map((c) => c.name), contains('Air galon'));
    expect(r2.categories.where((c) => c.name == 'Makanan'), hasLength(1));
  });

  test('statistik dan anggaran menggabungkan subkategori ke induk', () {
    final makan = byName(repo, 'Makanan')!;
    final nasi = byName(repo, 'Nasi & lauk')!;
    final es = byName(repo, 'Minuman & es')!;
    Txn t(String cat, int a) => Txn(
      id: newId(),
      bookId: 'b',
      kind: TxKind.expense,
      amount: a,
      categoryId: cat,
      accountId: 'a',
      occurredAt: DateTime(2026, 12, 3),
    );
    final txns = [t(nasi.id, 25000), t(es.id, 8000), t(makan.id, 10000)];
    final agg = rollUp(byCategory(txns, TxKind.expense), repo.parentMap);
    expect(agg[makan.id], 43000);
    final b = Budget(
      id: 'b1',
      name: 'Makan',
      limit: 100000,
      items: [BudgetItem(makan.id, 100000)],
    );
    final u = budgetUsage(
      b,
      txns,
      DateTime(2026, 12, 5),
      parents: repo.parentMap,
    );
    expect(u.spent, 43000);
  });

  test('tebak cepat memilih subkategori', () {
    String? cat(String s) =>
        repo.category(parseQuick(s, repo.categories)?.categoryId)?.name;
    expect(cat('nasi padang 25rb'), 'Nasi & lauk');
    expect(cat('galon 20rb'), 'Air galon');
    expect(cat('bensin 30rb'), 'Bensin');
    expect(cat('bayar semester 3jt'), 'Uang semester');
    expect(cat('pajak motor 250rb'), 'Pajak kendaraan');
    expect(cat('es kopi 22rb'), 'Kopi kafe');
    expect(cat('kondangan 100rb'), 'Kondangan');
  });

  test('tagihan setiap 6 bulan', () {
    final d = advance(DateTime(2026, 2, 10), Frequency.month, every: 6);
    expect(d, DateTime(2026, 8, 10));
    final y = advance(DateTime(2026, 3, 1), Frequency.year, every: 5);
    expect(y, DateTime(2031, 3, 1));
  });

  test('profil mahasiswa membuat tagihan, pemasukan, dan anggaran', () async {
    final p = starterProfiles.firstWhere((p) => p.key == 'student');
    final n = await applyStarter(
      repo,
      p,
      p.items,
      amounts: {p.items[1]: 950000},
      now: DateTime(2026, 12, 6),
    );
    expect(n, p.items.length);
    final kos = repo.recurring.firstWhere((x) => x.memo == 'Sewa kos');
    expect(kos.amount, 950000);
    expect(repo.category(kos.categoryId)!.name, 'Sewa kos/kontrakan');
    final ukt = repo.recurring.firstWhere((x) => x.memo.contains('semester'));
    expect(ukt.every, 6);
    expect(
      repo.recurring.firstWhere((x) => x.kind == TxKind.income).categoryId,
      byName(repo, 'Kiriman/uang saku')!.id,
    );
    expect(repo.budgets.single.items, hasLength(2));
    expect(repo.settings.extra['profile'], 'student');
  });

  test('profil usaha membuat buku dan kategori usaha', () async {
    final p = starterProfiles.firstWhere((p) => p.key == 'business');
    await applyStarter(repo, p, p.items);
    expect(repo.books.any((b) => b.name == 'Usaha'), isTrue);
    expect(byName(repo, 'Bahan baku'), isNotNull);
    final sewa = repo.recurring.single;
    expect(repo.book(sewa.bookId)!.name, 'Usaha');
    expect(repo.category(sewa.categoryId)!.name, 'Sewa tempat');
  });
}
