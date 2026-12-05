import 'models.dart';
import 'repository.dart';

const palette = [0xFFFFD9A8, 0xFFFFC4BD, 0xFFC8ECD9, 0xFFBFE1F6, 0xFFE3D3FB, 0xFFFDE59A, 0xFFFFCFE6, 0xFFD4F0B8, 0xFFB8ECE7, 0xFFF8D2B0];

const _expense = [
  ['Makanan', 'food'], ['Belanja', 'cart'], ['Transportasi', 'bus'], ['Rumah', 'home'], ['Tagihan', 'receipt'], ['Listrik', 'bolt'],
  ['Hiburan', 'film'], ['Kesehatan', 'health'], ['Pakaian', 'shirt'], ['Pendidikan', 'edu'], ['Pulsa & Data', 'wifi'], ['Kopi', 'coffee'],
  ['Liburan', 'plane'], ['Anak', 'baby'], ['Hewan', 'paw'], ['Olahraga', 'gym'], ['Kendaraan', 'car'], ['Game', 'game'], ['Hadiah', 'gift'], ['Lainnya', 'dots'],
];
const _income = [['Gaji', 'brief'], ['Bonus', 'coins'], ['Investasi', 'trend'], ['Hadiah', 'gift'], ['Sampingan', 'wallet'], ['Lainnya', 'dots']];

/// Isi data bawaan untuk pengguna baru. [withSamples] menambahkan catatan contoh yang bisa dihapus.
Future<void> seedDefaults(Repository repo, {bool withSamples = false}) async {
  final list = <Entity>[];
  final personal = Book(id: newId(), name: 'Pribadi', icon: 'book', color: palette[0]);
  list.add(personal);
  var i = 0;
  final cats = <String, Category>{};
  for (final c in _expense) {
    final cat = Category(id: newId(), name: c[0], icon: c[1], color: palette[i % palette.length], kind: TxKind.expense, sort: i);
    cats['e:${c[0]}'] = cat;
    list.add(cat);
    i++;
  }
  for (final c in _income) {
    final cat = Category(id: newId(), name: c[0], icon: c[1], color: palette[i % palette.length], kind: TxKind.income, sort: i);
    cats['i:${c[0]}'] = cat;
    list.add(cat);
    i++;
  }
  final cash = Account(id: newId(), name: 'Uang tunai', icon: 'cash', color: palette[0], sort: 0);
  final bank = Account(id: newId(), name: 'Kartu bank', icon: 'card', color: palette[3], sort: 1);
  final save = Account(id: newId(), name: 'Tabungan', icon: 'piggy', color: palette[2], sort: 2);
  list.addAll([cash, bank, save]);

  if (withSamples) {
    final s = {'sample': true};
    final trip = Book(id: newId(), name: 'Liburan', icon: 'plane', color: palette[3], sort: 1);
    final credit = Account(id: newId(), name: 'Kartu kredit', icon: 'card', color: palette[1], type: AccountType.liability, initialBalance: -850000, sort: 3);
    cash.initialBalance = 3500000;
    bank.initialBalance = 4200000;
    save.initialBalance = 12000000;
    list.addAll([trip, credit]);
    final now = DateTime.now();
    DateTime at(int daysAgo, int h, int m) => DateTime(now.year, now.month, now.day - daysAgo, h, m);
    const picks = [
      ['Makanan', 25000, 'Nasi padang'], ['Kopi', 22000, 'Es kopi susu'], ['Transportasi', 15000, 'Ojek ke kantor'], ['Makanan', 38000, 'Makan malam'],
      ['Belanja', 87000, 'Belanja mingguan'], ['Pulsa & Data', 55000, 'Paket data'], ['Hiburan', 50000, 'Nonton'], ['Kesehatan', 42000, 'Vitamin'],
    ];
    for (var d = 0; d < 40; d++) {
      final n = 1 + (d * 7 % 3);
      for (var k = 0; k < n; k++) {
        final p = picks[(d * 3 + k) % picks.length];
        list.add(Txn(
            id: newId(), bookId: personal.id, kind: TxKind.expense, amount: (p[1] as int) + ((d + k) % 4) * 3000, categoryId: cats['e:${p[0]}']!.id,
            accountId: k.isOdd ? bank.id : cash.id, occurredAt: at(d, 8 + k * 5, (d * 13) % 60), memo: p[2] as String, extra: {...s}));
      }
    }
    list.addAll([
      Txn(id: newId(), bookId: personal.id, kind: TxKind.income, amount: 8500000, categoryId: cats['i:Gaji']!.id, accountId: bank.id, occurredAt: DateTime(now.year, now.month, 1, 9), memo: 'Gaji bulanan', extra: {...s}),
      Txn(id: newId(), bookId: personal.id, kind: TxKind.income, amount: 8500000, categoryId: cats['i:Gaji']!.id, accountId: bank.id, occurredAt: DateTime(now.year, now.month - 1, 1, 9), memo: 'Gaji bulanan', extra: {...s}),
      Txn(id: newId(), bookId: personal.id, kind: TxKind.income, amount: 750000, categoryId: cats['i:Sampingan']!.id, accountId: bank.id, occurredAt: at(3, 15, 0), memo: 'Proyek desain', bookmarked: true, extra: {...s}),
      Txn(id: newId(), bookId: personal.id, kind: TxKind.expense, amount: 320000, categoryId: cats['e:Transportasi']!.id, accountId: credit.id, occurredAt: at(2, 7, 30), memo: 'Tiket kereta dinas', reimburse: 1, extra: {...s}),
      Txn(id: newId(), bookId: personal.id, kind: TxKind.transfer, amount: 1000000, accountId: bank.id, toAccountId: save.id, occurredAt: at(1, 20, 0), memo: 'Isi tabungan', extra: {...s}),
      Txn(id: newId(), bookId: trip.id, kind: TxKind.expense, amount: 450000, categoryId: cats['e:Liburan']!.id, accountId: cash.id, occurredAt: at(4, 14, 0), memo: 'Penginapan', extra: {...s}),
    ]);
    list.addAll([
      Budget(id: newId(), name: 'Makan & minum', cycle: Cycle.month, limit: 1500000, items: [BudgetItem(cats['e:Makanan']!.id, 1000000), BudgetItem(cats['e:Kopi']!.id, 300000)], extra: {...s}),
      Budget(id: newId(), name: 'Uang saku harian', cycle: Cycle.day, limit: 100000, extra: {...s}),
      Budget(id: newId(), name: 'Hiburan & belanja', cycle: Cycle.week, limit: 400000, items: [BudgetItem(cats['e:Hiburan']!.id, 150000), BudgetItem(cats['e:Belanja']!.id, 250000)], extra: {...s}),
      RecurringRule(id: newId(), bookId: personal.id, amount: 1250000, categoryId: cats['e:Tagihan']!.id, accountId: bank.id, nextDate: DateTime(now.year, now.month + 1, 5), memo: 'Sewa kos', extra: {...s}),
    ]);
  }
  await repo.upsertAll(list);
}
