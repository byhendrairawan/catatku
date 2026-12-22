import 'models.dart';
import 'repository.dart';

/// Palet kategori: 24 nada jernih (dibedakan menurut rona) yang tetap kontras
/// di mode terang dan gelap. 12 nada pertama jangan diubah urutannya: dipakai
/// lewat indeks di beberapa tempat.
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
  0xFFCE2222,
  0xFFCE4422,
  0xFFCEB122,
  0xFFB7CE22,
  0xFF3ECE22,
  0xFF22CE3E,
  0xFF22CE69,
  0xFF22CEC0,
  0xFF2222CE,
  0xFF7822CE,
  0xFFCE22C0,
  0xFFCE228F,
];

/// Kategori utama pengeluaran, urut dari yang paling sering dipakai.
/// Nama lama jangan diganti: dipakai untuk mencocokkan data pengguna lama.
const _expense = [
  ['Makanan', 'food'],
  ['Kopi', 'coffee'],
  ['Belanja', 'cart'],
  ['Transportasi', 'bus'],
  ['Perawatan diri', 'lotus'],
  ['Kebersihan & laundry', 'laundry'],
  ['Internet & Pulsa', 'wifi'],
  ['Langganan', 'app'],
  ['Tagihan', 'receipt'],
  ['Listrik', 'bolt'],
  ['Rumah', 'home'],
  ['Rokok', 'cigarette'],
  ['Biaya bank & admin', 'bank'],
  ['Kesehatan', 'health'],
  ['Hiburan', 'popcorn'],
  ['Pakaian', 'shirt'],
  ['Kendaraan', 'car'],
  ['Sepeda', 'bicycle'],
  ['Olahraga', 'gym'],
  ['Pendidikan', 'edu'],
  ['Anak', 'baby'],
  ['Hewan', 'paw'],
  ['Liburan', 'plane'],
  ['Game', 'game'],
  ['Hadiah', 'gift'],
  ['Sosial', 'people'],
  ['Zakat & sedekah', 'mosque'],
  ['Cicilan', 'credit'],
  ['Asuransi', 'shield'],
  ['Pajak', 'scales'],
  ['Lainnya', 'dots'],
];

/// Warna khas tiap kategori utama bawaan (subkategori ikut warna induknya).
const rootColors = <String, int>{
  'Makanan': 0xFFE8590C,
  'Kopi': 0xFFCE4422,
  'Belanja': 0xFFD6336C,
  'Transportasi': 0xFF1C7ED6,
  'Perawatan diri': 0xFFCE22C0,
  'Kebersihan & laundry': 0xFF22CEC0,
  'Internet & Pulsa': 0xFF0B7285,
  'Langganan': 0xFF7822CE,
  'Tagihan': 0xFF3B5BDB,
  'Listrik': 0xFFF59F00,
  'Rumah': 0xFF0CA678,
  'Rokok': 0xFF495057,
  'Biaya bank & admin': 0xFF2222CE,
  'Kesehatan': 0xFFCE2222,
  'Hiburan': 0xFFAE3EC9,
  'Pakaian': 0xFFCE228F,
  'Kendaraan': 0xFF3B5BDB,
  'Sepeda': 0xFF3ECE22,
  'Olahraga': 0xFF22CE69,
  'Pendidikan': 0xFF7048E8,
  'Anak': 0xFFCEB122,
  'Hewan': 0xFFB7CE22,
  'Liburan': 0xFF22CE3E,
  'Game': 0xFF7048E8,
  'Hadiah': 0xFFC2255C,
  'Sosial': 0xFFE8590C,
  'Zakat & sedekah': 0xFF5C940D,
  'Cicilan': 0xFFC2255C,
  'Asuransi': 0xFF0B7285,
  'Pajak': 0xFF495057,
  'Lainnya': 0xFF495057,
  // pendapatan
  'Gaji': 0xFF0CA678,
  'Bonus': 0xFFF59F00,
  'Bonus penjualan': 0xFFCE4422,
  'Komisi': 0xFF7048E8,
  'THR': 0xFFD6336C,
  'Lembur': 0xFF1C7ED6,
  'Penjualan': 0xFFE8590C,
  'Investasi': 0xFF22CE69,
  'Sampingan': 0xFF0B7285,
  'Reimburse': 0xFF3B5BDB,
  'Kiriman/uang saku': 0xFFCEB122,
  'Beasiswa': 0xFF7822CE,
  'Bunga & cashback': 0xFF22CEC0,
};

int colorFor(String name, int i) =>
    rootColors[name] ?? palette[i % palette.length];

/// Subkategori bawaan (khas kebutuhan sehari-hari di Indonesia), per kategori utama.
const subcategories = <String, List<List<String>>>{
  'Makanan': [
    ['Nasi & lauk', 'food'],
    ['Minuman & es', 'drink'],
    ['Jajan & camilan', 'snack'],
    ['Air galon', 'galon'],
    ['Bahan masak', 'cook'],
    ['Beras', 'rice'],
    ['Sayur & buah', 'veggie'],
    ['Daging, ikan & telur', 'fish'],
    ['Roti & kue', 'bread'],
    ['Pesan antar', 'scooter'],
    ['Makan di restoran', 'bowl'],
  ],
  'Kopi': [
    ['Kopi kafe', 'coffee'],
    ['Kopi sachet & bubuk', 'coffeebean'],
    ['Teh & susu', 'drink'],
  ],
  'Belanja': [
    ['Kebutuhan harian', 'cart'],
    ['Online shop', 'package'],
    ['Elektronik', 'phone'],
    ['Peralatan rumah tangga', 'basket'],
    ['Gadget & aksesoris', 'headphones'],
  ],
  'Transportasi': [
    ['Bensin', 'fuel'],
    ['Parkir', 'parking'],
    ['Tol', 'toll'],
    ['Ojek online', 'ojek'],
    ['Angkutan umum', 'train'],
    ['Taksi', 'taxi'],
    ['Tiket bus & kereta', 'ticket'],
  ],
  'Perawatan diri': [
    ['Potong rambut', 'cut'],
    ['Sabun mandi', 'shower'],
    ['Sampo', 'bath'],
    ['Sikat gigi', 'tooth'],
    ['Pasta gigi', 'tooth'],
    ['Sabun muka', 'dropper'],
    ['Deodoran', 'spray'],
    ['Parfum', 'spray'],
    ['Skincare', 'lotus'],
    ['Kosmetik', 'cosmetic'],
    ['Alat cukur', 'cut'],
  ],
  'Kebersihan & laundry': [
    ['Laundry', 'laundry'],
    ['Sabun cuci', 'basket'],
    ['Sabun cuci piring', 'water'],
    ['Pewangi & pembersih', 'spray'],
    ['Tisu', 'tissue'],
    ['Alat kebersihan', 'broom'],
  ],
  'Internet & Pulsa': [
    ['Pulsa', 'phone'],
    ['Paket data', 'signal'],
    ['WiFi rumah', 'wifi'],
  ],
  'Langganan': [
    ['Langganan aplikasi', 'app'],
    ['Langganan AI', 'robot'],
    ['Streaming film', 'stream'],
    ['Streaming musik', 'headphones'],
    ['Penyimpanan cloud', 'cloud'],
    ['Langganan berita', 'newspaper'],
  ],
  'Tagihan': [
    ['PDAM', 'water'],
    ['BPJS', 'shield'],
    ['Iuran RT', 'people'],
    ['Iuran sampah & keamanan', 'broom'],
  ],
  'Listrik': [
    ['Token listrik', 'token'],
    ['Listrik pascabayar', 'receipt'],
  ],
  'Rumah': [
    ['Sewa kos/kontrakan', 'home'],
    ['Gas LPG', 'gas'],
    ['Perabot', 'sofa'],
    ['Perbaikan rumah', 'hammer'],
    ['Lampu & listrik', 'lamp'],
  ],
  'Rokok': [
    ['Vape & liquid', 'cloud'],
    ['Korek', 'fire'],
  ],
  'Biaya bank & admin': [
    ['Biaya transfer', 'swap'],
    ['Biaya admin bulanan', 'bank'],
    ['Tarik tunai', 'withdraw'],
    ['Biaya top up', 'ewallet'],
    ['Bunga & denda', 'percent'],
    ['Meterai', 'stamp'],
  ],
  'Kesehatan': [
    ['Obat', 'pill'],
    ['Dokter', 'doctor'],
    ['Vitamin', 'aid'],
    ['Rumah sakit', 'hospital'],
    ['Dokter gigi', 'tooth'],
    ['Kacamata', 'glasses'],
  ],
  'Hiburan': [
    ['Tiket masuk & wisata', 'ticket'],
    ['Bioskop', 'film'],
    ['Konser & acara', 'mic'],
    ['Hobi', 'palette'],
    ['Karaoke', 'mic'],
  ],
  'Pakaian': [
    ['Baju & celana', 'shirt'],
    ['Sepatu & sandal', 'sneaker'],
    ['Tas & aksesoris', 'handbag'],
    ['Jahit & permak', 'hanger'],
  ],
  'Kendaraan': [
    ['Servis', 'tools'],
    ['Ganti part', 'tire'],
    ['Ganti oli', 'oil'],
    ['Pajak kendaraan', 'scales'],
    ['Cuci', 'water'],
  ],
  'Sepeda': [
    ['Beli sepeda', 'bicycle'],
    ['Servis sepeda', 'tools'],
    ['Part & aksesoris sepeda', 'tire'],
  ],
  'Olahraga': [
    ['Langganan gym', 'gym'],
    ['Sewa lapangan', 'soccer'],
    ['Perlengkapan olahraga', 'sneaker'],
    ['Renang', 'swim'],
  ],
  'Pendidikan': [
    ['SPP/UKT', 'student'],
    ['Uang semester', 'edu'],
    ['Buku & ATK', 'bookopen'],
    ['Kursus', 'teach'],
    ['Fotokopi & print', 'print'],
  ],
  'Anak': [
    ['Popok', 'baby'],
    ['Susu anak', 'drink'],
    ['Mainan', 'toy'],
    ['Uang jajan anak', 'coins'],
  ],
  'Hewan': [
    ['Makanan hewan', 'bone'],
    ['Dokter hewan', 'doctor'],
    ['Pasir & perlengkapan', 'cat'],
  ],
  'Liburan': [
    ['Hotel & penginapan', 'bed'],
    ['Tiket perjalanan', 'plane'],
    ['Oleh-oleh', 'gift'],
  ],
  'Game': [
    ['Top up game', 'coins'],
    ['Beli game', 'game'],
  ],
  'Hadiah': [
    ['Kado', 'gift'],
    ['Traktir', 'food'],
  ],
  'Sosial': [
    ['Kondangan', 'amplop'],
    ['Arisan', 'arisan'],
    ['Sumbangan', 'charity'],
  ],
  'Zakat & sedekah': [
    ['Zakat', 'mosque'],
    ['Infak & sedekah', 'charity'],
    ['Kurban', 'cow'],
  ],
  'Cicilan': [
    ['Paylater', 'paylater'],
    ['Cicilan HP & elektronik', 'phone'],
    ['Cicilan kendaraan', 'motor'],
    ['KPR', 'home'],
  ],
  'Asuransi': [
    ['Asuransi kesehatan', 'health'],
    ['Asuransi jiwa', 'heart'],
    ['Asuransi kendaraan', 'car'],
  ],
  'Pajak': [
    ['PBB', 'home'],
    ['Pajak penghasilan', 'invoice'],
  ],
};
const _income = [
  ['Gaji', 'brief'],
  ['Bonus', 'coins'],
  ['Bonus penjualan', 'shop'],
  ['Komisi', 'percent'],
  ['THR', 'ketupat'],
  ['Lembur', 'clock'],
  ['Penjualan', 'store'],
  ['Investasi', 'trend'],
  ['Sampingan', 'wallet'],
  ['Hadiah', 'gift'],
  ['Reimburse', 'receipt'],
  ['Kiriman/uang saku', 'handcoins'],
  ['Beasiswa', 'edu'],
  ['Bunga & cashback', 'percent'],
  ['Lainnya', 'dots'],
];

/// Menambahkan kategori & subkategori bawaan yang baru bagi pengguna lama, tanpa duplikat.
/// Nama yang sudah dipakai di tempat lain (mis. pengguna sudah membuat "Rokok"
/// sebagai subkategori) tidak dibuat lagi, dan kategori yang dihapus tidak dihidupkan.
Future<void> migrateCategories(Repository repo) async {
  final all = repo.allCategories;
  String norm(String s) =>
      s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  String key(TxKind k, String? parent, String name) =>
      '${k.name}:${parent ?? ''}:${norm(name)}';
  final have = <String, Category>{
    for (final c in all) key(c.kind, c.parentId, c.name): c,
  };
  // Semua nama per jenis -> kategorinya (untuk mencegah nama kembar di induk lain).
  final names = <String, List<Category>>{};
  for (final c in all) {
    names.putIfAbsent('${c.kind.name}:${norm(c.name)}', () => []).add(c);
  }
  final add = <Category>[];
  var i = all.fold<int>(0, (m, c) => c.sort >= m ? c.sort + 1 : m);
  Category? ensure(TxKind kind, List<String> c, {Category? parent}) {
    final k = key(kind, parent?.id, c[0]);
    final found = have[k];
    if (found != null) return found;
    final same = names['${kind.name}:${norm(c[0])}'] ?? const <Category>[];
    if (same.any((x) => x.id != parent?.id)) return null;
    final cat = Category(
      id: newId(),
      name: c[0],
      icon: c[1],
      color: parent?.color ?? colorFor(c[0], i),
      kind: kind,
      sort: i++,
    )..parentId = parent?.id;
    have[k] = cat;
    names.putIfAbsent('${kind.name}:${norm(c[0])}', () => []).add(cat);
    add.add(cat);
    return cat;
  }

  for (final (list, kind) in [
    (_expense, TxKind.expense),
    (_income, TxKind.income),
  ]) {
    for (final c in list) {
      final root = ensure(kind, c);
      if (root == null || root.deleted) continue;
      if (kind != TxKind.expense) continue;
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
      color: colorFor(c[0], i),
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
      color: colorFor(c[0], i),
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
