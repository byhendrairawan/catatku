import 'models.dart';
import 'repository.dart';

/// Palet kategori: nada jernih yang tetap kontras di mode terang dan gelap.
const palette = [
  0xFFE8590C,
  0xFFD6336C,
  0xFF0CA678,
  0xFF1C7ED6,
  0xFF7048E8,
  0xFFF59F00,
  0xFFAE3EC9,
  0xFF5C940D,
  0xFF0B7285,
  0xFFC2255C,
  0xFF3B5BDB,
  0xFF495057,
];

const _expense = [
  ['Makanan', 'food'],
  ['Belanja', 'cart'],
  ['Transportasi', 'bus'],
  ['Rumah', 'home'],
  ['Tagihan', 'receipt'],
  ['Listrik', 'bolt'],
  ['Hiburan', 'popcorn'],
  ['Kesehatan', 'health'],
  ['Pakaian', 'shirt'],
  ['Pendidikan', 'edu'],
  ['Internet & Pulsa', 'wifi'],
  ['Kopi', 'coffee'],
  ['Liburan', 'plane'],
  ['Anak', 'baby'],
  ['Hewan', 'paw'],
  ['Olahraga', 'gym'],
  ['Kendaraan', 'car'],
  ['Game', 'game'],
  ['Hadiah', 'gift'],
  ['Zakat & sedekah', 'mosque'],
  ['Cicilan', 'credit'],
  ['Asuransi', 'shield'],
  ['Pajak', 'scales'],
  ['Sosial', 'people'],
  ['Lainnya', 'dots'],
];

/// Subkategori bawaan (khas kebutuhan sehari-hari di Indonesia), per kategori utama.
const subcategories = <String, List<List<String>>>{
  'Makanan': [
    ['Nasi & lauk', 'food'],
    ['Minuman & es', 'drink'],
    ['Jajan & camilan', 'snack'],
    ['Air galon', 'galon'],
    ['Bahan masak', 'cook'],
  ],
  'Transportasi': [
    ['Bensin', 'fuel'],
    ['Parkir', 'parking'],
    ['Tol', 'toll'],
    ['Ojek online', 'motor'],
    ['Angkutan umum', 'train'],
  ],
  'Kendaraan': [
    ['Servis', 'tools'],
    ['Ganti part', 'tire'],
    ['Pajak kendaraan', 'scales'],
    ['Cuci', 'water'],
  ],
  'Rumah': [
    ['Sewa kos/kontrakan', 'home'],
    ['Gas LPG', 'gas'],
    ['Perabot', 'sofa'],
  ],
  'Tagihan': [
    ['PDAM', 'water'],
    ['BPJS', 'shield'],
    ['Iuran RT', 'people'],
  ],
  'Internet & Pulsa': [
    ['Pulsa', 'phone'],
    ['Paket data', 'wifi'],
    ['WiFi rumah', 'wifi'],
  ],
  'Pendidikan': [
    ['SPP/UKT', 'student'],
    ['Uang semester', 'edu'],
    ['Buku & ATK', 'bookopen'],
    ['Kursus', 'teach'],
    ['Fotokopi & print', 'print'],
  ],
  'Kesehatan': [
    ['Obat', 'pill'],
    ['Dokter', 'doctor'],
    ['Vitamin', 'aid'],
  ],
  'Belanja': [
    ['Kebutuhan harian', 'cart'],
    ['Online shop', 'package'],
    ['Elektronik', 'phone'],
  ],
  'Sosial': [
    ['Kondangan', 'party'],
    ['Arisan', 'coins'],
    ['Sumbangan', 'charity'],
  ],
};
const _income = [
  ['Gaji', 'brief'],
  ['Bonus', 'coins'],
  ['Bonus penjualan', 'shop'],
  ['Komisi', 'percent'],
  ['THR', 'gift'],
  ['Lembur', 'clock'],
  ['Penjualan', 'store'],
  ['Investasi', 'trend'],
  ['Sampingan', 'wallet'],
  ['Hadiah', 'gift'],
  ['Reimburse', 'receipt'],
  ['Kiriman/uang saku', 'handcoins'],
  ['Beasiswa', 'edu'],
  ['Lainnya', 'dots'],
];

/// Menambahkan kategori & subkategori bawaan yang baru bagi pengguna lama, tanpa duplikat.
Future<void> migrateCategories(Repository repo) async {
  final all = repo.allCategories;
  String key(TxKind k, String? parent, String name) =>
      '${k.name}:${parent ?? ''}:${name.toLowerCase()}';
  final have = <String, Category>{
    for (final c in all) key(c.kind, c.parentId, c.name): c,
  };
  final add = <Category>[];
  var i = all.length;
  Category ensure(TxKind kind, List<String> c, {Category? parent}) {
    final k = key(kind, parent?.id, c[0]);
    final found = have[k];
    if (found != null) return found;
    final cat = Category(
      id: newId(),
      name: c[0],
      icon: c[1],
      color: parent?.color ?? palette[i % palette.length],
      kind: kind,
      sort: i++,
    )..parentId = parent?.id;
    have[k] = cat;
    add.add(cat);
    return cat;
  }

  for (final (list, kind) in [
    (_expense, TxKind.expense),
    (_income, TxKind.income),
  ]) {
    for (final c in list) {
      final root = ensure(kind, c);
      if (root.deleted) continue;
      for (final sub in subcategories[c[0]] ?? const <List<String>>[]) {
        ensure(kind, sub, parent: root);
      }
    }
  }
  if (add.isNotEmpty) await repo.upsertAll(add);
}

/// Isi data bawaan untuk pengguna baru. [withSamples] menambahkan catatan contoh yang bisa dihapus.
Future<void> seedDefaults(Repository repo, {bool withSamples = false}) async {
  final list = <Entity>[];
  final personal = Book(
    id: newId(),
    name: 'Pribadi',
    icon: 'book',
    color: palette[0],
  );
  list.add(personal);
  var i = 0;
  final cats = <String, Category>{};
  for (final c in _expense) {
    final cat = Category(
      id: newId(),
      name: c[0],
      icon: c[1],
      color: palette[i % palette.length],
      kind: TxKind.expense,
      sort: i,
    );
    cats['e:${c[0]}'] = cat;
    list.add(cat);
    i++;
    for (final sub in subcategories[c[0]] ?? const <List<String>>[]) {
      final sc = Category(
        id: newId(),
        name: sub[0],
        icon: sub[1],
        color: cat.color,
        kind: TxKind.expense,
        sort: i++,
      )..parentId = cat.id;
      cats['e:${c[0]}/${sub[0]}'] = sc;
      list.add(sc);
    }
  }
  for (final c in _income) {
    final cat = Category(
      id: newId(),
      name: c[0],
      icon: c[1],
      color: palette[i % palette.length],
      kind: TxKind.income,
      sort: i,
    );
    cats['i:${c[0]}'] = cat;
    list.add(cat);
    i++;
  }
  final cash = Account(
    id: newId(),
    name: 'Uang tunai',
    icon: 'cash',
    color: palette[0],
    sort: 0,
  )..kind = 'cash';
  final bank = Account(
    id: newId(),
    name: 'Rekening bank',
    icon: 'bank',
    color: 0xFF0060AF,
    sort: 1,
  )..kind = 'bank';
  final save = Account(
    id: newId(),
    name: 'E-wallet',
    icon: 'ewallet',
    color: 0xFF00AED6,
    sort: 2,
  )..kind = 'ewallet';
  list.addAll([cash, bank, save]);

  if (withSamples) {
    final s = {'sample': true};
    final trip = Book(
      id: newId(),
      name: 'Liburan',
      icon: 'plane',
      color: palette[3],
      sort: 1,
    );
    final credit =
        Account(
            id: newId(),
            name: 'Kartu kredit',
            icon: 'credit',
            color: 0xFF343A40,
            type: AccountType.liability,
            initialBalance: -850000,
            sort: 3,
          )
          ..kind = 'credit'
          ..creditLimit = 10000000
          ..statementDay = 20
          ..dueDay = 5;
    cash.initialBalance = 3500000;
    bank.initialBalance = 4200000;
    save.initialBalance = 850000;
    for (final a in [cash, bank, save, credit]) {
      a.extra['sample_balance'] = true;
    }
    list.addAll([trip, credit]);
    final now = DateTime.now();
    DateTime at(int daysAgo, int h, int m) =>
        DateTime(now.year, now.month, now.day - daysAgo, h, m);
    const picks = [
      ['Makanan/Nasi & lauk', 25000, 'Nasi padang'],
      ['Kopi', 22000, 'Es kopi susu'],
      ['Transportasi/Ojek online', 15000, 'Ojek ke kantor'],
      ['Makanan', 38000, 'Makan malam'],
      ['Belanja/Kebutuhan harian', 87000, 'Belanja mingguan'],
      ['Internet & Pulsa/Paket data', 55000, 'Paket data'],
      ['Hiburan', 50000, 'Nonton'],
      ['Kesehatan/Vitamin', 42000, 'Vitamin'],
    ];
    for (var d = 0; d < 40; d++) {
      final n = 1 + (d * 7 % 3);
      for (var k = 0; k < n; k++) {
        final p = picks[(d * 3 + k) % picks.length];
        list.add(
          Txn(
            id: newId(),
            bookId: personal.id,
            kind: TxKind.expense,
            amount: (p[1] as int) + ((d + k) % 4) * 3000,
            categoryId: cats['e:${p[0]}']!.id,
            accountId: k.isOdd ? bank.id : cash.id,
            occurredAt: at(d, 8 + k * 5, (d * 13) % 60),
            memo: p[2] as String,
            extra: {...s},
          ),
        );
      }
    }
    list.addAll([
      Txn(
        id: newId(),
        bookId: personal.id,
        kind: TxKind.income,
        amount: 8500000,
        categoryId: cats['i:Gaji']!.id,
        accountId: bank.id,
        occurredAt: DateTime(now.year, now.month, 1, 9),
        memo: 'Gaji bulanan',
        extra: {...s},
      ),
      Txn(
        id: newId(),
        bookId: personal.id,
        kind: TxKind.income,
        amount: 8500000,
        categoryId: cats['i:Gaji']!.id,
        accountId: bank.id,
        occurredAt: DateTime(now.year, now.month - 1, 1, 9),
        memo: 'Gaji bulanan',
        extra: {...s},
      ),
      Txn(
        id: newId(),
        bookId: personal.id,
        kind: TxKind.income,
        amount: 750000,
        categoryId: cats['i:Sampingan']!.id,
        accountId: bank.id,
        occurredAt: at(3, 15, 0),
        memo: 'Proyek desain',
        bookmarked: true,
        extra: {...s},
      ),
      Txn(
        id: newId(),
        bookId: personal.id,
        kind: TxKind.expense,
        amount: 320000,
        categoryId: cats['e:Transportasi']!.id,
        accountId: credit.id,
        occurredAt: at(2, 7, 30),
        memo: 'Tiket kereta dinas',
        reimburse: 1,
        extra: {...s},
      ),
      Txn(
        id: newId(),
        bookId: personal.id,
        kind: TxKind.transfer,
        amount: 1000000,
        accountId: bank.id,
        toAccountId: save.id,
        occurredAt: at(1, 20, 0),
        memo: 'Isi tabungan',
        extra: {...s},
      ),
      for (final (days, path, amt, memo, km) in [
        (2, 'Transportasi/Bensin', 30000, 'Isi pertalite', 18420),
        (9, 'Transportasi/Bensin', 28000, 'Isi pertalite', 18210),
        (16, 'Transportasi/Bensin', 30000, 'Isi pertalite', 17990),
        (50, 'Kendaraan/Servis', 185000, 'Servis rutin + ganti oli', 16600),
        (50, 'Kendaraan/Ganti part', 95000, 'Kampas rem depan', 16600),
      ])
        Txn(
            id: newId(),
            bookId: personal.id,
            kind: TxKind.expense,
            amount: amt,
            categoryId: cats['e:$path']!.id,
            accountId: cash.id,
            occurredAt: at(days, 17, 10),
            memo: memo,
            extra: {...s},
          )
          ..vehicleId = 'sample-vario'
          ..km = km,
      Txn(
        id: newId(),
        bookId: trip.id,
        kind: TxKind.expense,
        amount: 450000,
        categoryId: cats['e:Liburan']!.id,
        accountId: cash.id,
        occurredAt: at(4, 14, 0),
        memo: 'Penginapan',
        extra: {...s},
      ),
    ]);
    list.addAll([
      Budget(
        id: newId(),
        name: 'Makan & minum',
        cycle: Cycle.month,
        limit: 1500000,
        items: [
          BudgetItem(cats['e:Makanan']!.id, 1000000),
          BudgetItem(cats['e:Kopi']!.id, 300000),
        ],
        extra: {...s},
      ),
      Budget(
        id: newId(),
        name: 'Uang saku harian',
        cycle: Cycle.day,
        limit: 100000,
        extra: {...s},
      ),
      Budget(
        id: newId(),
        name: 'Hiburan & belanja',
        cycle: Cycle.week,
        limit: 400000,
        items: [
          BudgetItem(cats['e:Hiburan']!.id, 150000),
          BudgetItem(cats['e:Belanja']!.id, 250000),
        ],
        extra: {...s},
      ),
      RecurringRule(
        id: newId(),
        bookId: personal.id,
        amount: 1250000,
        categoryId: cats['e:Rumah/Sewa kos/kontrakan']!.id,
        accountId: bank.id,
        nextDate: DateTime(now.year, now.month + 1, 5),
        memo: 'Sewa kos',
        extra: {...s},
      ),
      RecurringRule(
        id: newId(),
        bookId: personal.id,
        amount: 330000,
        categoryId: cats['e:Internet & Pulsa']!.id,
        accountId: bank.id,
        nextDate: DateTime(now.year, now.month, now.day + 3),
        memo: 'Internet rumah',
        extra: {...s},
      ),
      RecurringRule(
        id: newId(),
        bookId: personal.id,
        amount: 65000,
        categoryId: cats['e:Hiburan']!.id,
        accountId: credit.id,
        nextDate: DateTime(now.year, now.month, now.day + 8),
        memo: 'Langganan streaming',
        extra: {...s},
      ),
      RecurringRule(
        id: newId(),
        bookId: personal.id,
        amount: 450000,
        categoryId: cats['e:Listrik']!.id,
        accountId: bank.id,
        nextDate: DateTime(now.year, now.month, now.day + 12),
        memo: 'Token listrik',
        extra: {...s},
      ),
      Goal(
        id: newId(),
        name: 'Dana darurat',
        icon: 'shield',
        color: palette[2],
        target: 25000000,
        saved: 9500000,
        deadline: DateTime(now.year + 1, 6, 30),
        deposits: [
          GoalDeposit(now.subtract(const Duration(days: 20)), 9500000),
        ],
        sort: 0,
        extra: {...s},
      ),
      Goal(
        id: newId(),
        name: 'Liburan ke Bali',
        icon: 'plane',
        color: palette[3],
        target: 8000000,
        saved: 3200000,
        deadline: DateTime(now.year + 1, 3, 1),
        deposits: [
          GoalDeposit(now.subtract(const Duration(days: 10)), 3200000),
        ],
        sort: 1,
        extra: {...s},
      ),
      Goal(
        id: newId(),
        name: 'Laptop baru',
        icon: 'phone',
        color: palette[4],
        target: 15000000,
        saved: 15000000,
        sort: 2,
        extra: {...s},
      ),
      Vehicle(
        id: 'sample-vario',
        name: 'Vario 125',
        plate: 'DD 4821 KQ',
        color: 0xFF1C7ED6,
        odometer: 18450,
        taxDue: DateTime(now.year, now.month, now.day + 19),
        plateDue: DateTime(now.year + 3, 4, 12),
        lastServiceAt: DateTime(now.year, now.month - 1, now.day - 20),
        lastServiceKm: 16600,
        debtId: 'sample-kredit',
        extra: {...s},
      ),
      Debt(
          id: 'sample-kredit',
          person: 'Leasing motor',
          amount: 36 * 980000,
          paid: 12 * 980000,
          startDate: DateTime(now.year - 1, now.month - 1, 5),
          memo: 'Vario 125',
          extra: {...s},
        )
        ..tenor = 36
        ..installment = 980000
        ..payDay = 5,
      Debt(
        id: newId(),
        person: 'Raka',
        kind: DebtKind.lend,
        amount: 500000,
        paid: 200000,
        due: DateTime(now.year, now.month, now.day + 9),
        memo: 'Patungan konser',
        extra: {...s},
      ),
    ]);
  }
  await repo.upsertAll(list);
}

/// Menggabungkan kategori kembar (jenis, induk, dan nama sama), mis. "Sosial"
/// yang muncul dua kali setelah migrasi atau sinkronisasi dari perangkat lain.
/// Catatan, anggaran, dan tagihan berulang dipindahkan ke kategori yang dipertahankan.
Future<int> mergeDuplicateCategories(Repository repo) async {
  // Urutan pasti (sort, lalu id) supaya semua perangkat memilih kategori yang sama.
  final cats = [...repo.categories]
    ..sort((a, b) {
      final c = a.sort.compareTo(b.sort);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
  final remap = <String, String>{};
  final changed = <String, Entity>{};
  String norm(String s) =>
      s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  // Kategori utama dulu, lalu subkategori (induknya mungkin ikut dipindah).
  for (final roots in [true, false]) {
    final keep = <String, Category>{};
    for (final c in cats.where((c) => (c.parentId == null) == roots)) {
      final parent = remap[c.parentId] ?? c.parentId;
      if (parent != c.parentId) {
        c.parentId = parent;
        changed[c.id] = c;
      }
      final k = '${c.kind.name}:${parent ?? ''}:${norm(c.name)}';
      final first = keep[k];
      if (first == null) {
        keep[k] = c;
      } else {
        remap[c.id] = first.id;
        c.deleted = true;
        changed[c.id] = c;
      }
    }
  }
  if (remap.isEmpty) return 0;
  String? to(String? id) => remap[id] ?? id;
  for (final t in repo.allTxns) {
    var hit = false;
    if (remap.containsKey(t.categoryId)) {
      t.categoryId = to(t.categoryId);
      hit = true;
    }
    final sp = t.splits;
    if (sp.any((x) => remap.containsKey(x.categoryId))) {
      for (final x in sp) {
        x.categoryId = to(x.categoryId)!;
      }
      t.splits = sp;
      hit = true;
    }
    if (hit) changed[t.id] = t;
  }
  for (final b in repo.budgets) {
    if (b.items.any((x) => remap.containsKey(x.categoryId))) {
      final seen = <String>{};
      b.items = [
        for (final x in b.items)
          if (seen.add(to(x.categoryId)!))
            BudgetItem(to(x.categoryId)!, x.limit),
      ];
      changed[b.id] = b;
    }
  }
  for (final rr in repo.recurring) {
    if (remap.containsKey(rr.categoryId)) {
      rr.categoryId = to(rr.categoryId);
      changed[rr.id] = rr;
    }
  }
  await repo.upsertAll(changed.values);
  return remap.length;
}

/// Saldo awal akun ini berasal dari data contoh (bukan diisi pengguna).
/// Data lama belum punya penanda, jadi dikenali dari nilai bawaannya.
bool isSampleBalance(Account a) {
  if (a.extra['sample_balance'] == true) return true;
  if (a.extra['own_balance'] == true) return false;
  return const {3500000, 4200000, 850000, -850000}.contains(a.initialBalance);
}
