import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';

/// Variasi data untuk uji "Break UI": semuanya masuk akal terjadi di pemakaian
/// nyata (nama panjang, satu huruf, tanpa kategori, nominal miliaran, aksara
/// lain) dan mengikuti batas panjang di formulir aplikasi.
enum FixtureState { demo, worst, empty, one, many }

DateTime _ago(int days, [int hour = 9]) {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day - days, hour, 5);
}

DateTime _ahead(int days) => _ago(-days);

/// Mengisi [r] dengan keadaan [s]. Repository baru sudah berisi data contoh,
/// jadi [FixtureState.demo] tidak mengubah apa pun.
Future<void> applyFixture(Repository r, FixtureState s) async {
  r.settings.extra['onboarded'] = true;
  if (s == FixtureState.demo) return;
  for (final t in [
    tTxns,
    tBudgets,
    tRecurring,
    tGoals,
    tDebts,
    tVehicles,
    tProducts,
    tContacts,
    tInvoices,
    tChallenges,
    tInvestments,
    tWishes,
    tArisans,
    tShopLists,
    tEvents,
    tKas,
    tAssets,
    tTaxYears,
    tRules,
  ]) {
    for (final e in r.all(t).toList()) {
      e.deleted = true;
      await r.upsert(e, notify: false);
    }
  }
  switch (s) {
    case FixtureState.demo || FixtureState.empty:
      break;
    case FixtureState.one:
      await _one(r);
    case FixtureState.many:
      await _many(r);
    case FixtureState.worst:
      await _worst(r);
  }
}

Future<void> _one(Repository r) => r.upsertAll([
  Txn(
    id: 'satu',
    bookId: r.books.first.id,
    kind: TxKind.expense,
    amount: 1,
    categoryId: r.rootsOf(TxKind.expense).first.id,
    accountId: r.accounts.first.id,
    occurredAt: _ago(0),
  ),
  Goal(id: 'g1', name: 'A', target: 1, deadline: _ahead(1)),
  Debt(id: 'd1', person: 'J', amount: 1, due: _ahead(1)),
]);

Future<void> _many(Repository r) {
  final cats = r.rootsOf(TxKind.expense);
  return r.upsertAll([
    for (var i = 0; i < 1500; i++)
      Txn(
        id: 'banyak$i',
        bookId: r.books.first.id,
        kind: TxKind.expense,
        amount: 1000 + i * 37,
        categoryId: cats[i % cats.length].id,
        accountId: r.accounts[i % r.accounts.length].id,
        occurredAt: _ago(i ~/ 4, i % 24),
        memo: i.isEven ? 'Belanja ke-$i' : '',
      ),
  ]);
}

Future<void> _worst(Repository r) async {
  final book = Book(
    id: 'w-book',
    name: 'Keluarga Besar Aleksandra Wiśniewska-K.', // batas formulir 40
    sort: -1,
  );
  final shop = Book(
    id: 'w-shop',
    name: 'Toko Kelontong & Sembako Barokah Jaya',
    icon: 'shop',
    sort: 99,
  )..business = true;
  shop.setShop(
    phone: '+62 812-3456-7890 / 0274-1234567',
    address: 'Jl. Raya Yogyakarta–Magelang KM 12,5 No. 128B, Kec. Tempel, Kabupaten Sleman, Daerah Istimewa Yogyakarta 55552',
  );
  final cat = Category(
    id: 'w-cat',
    name: 'Perlengkapan & peralatan rumah', // 30
    icon: 'sofa',
    color: 0xFFE8590C,
    sort: -1,
  );
  final sub = Category(
    id: 'w-sub',
    name: 'Benachrichtigungseinstellungen', // 30, tanpa spasi
    icon: 'tools',
    color: 0xFFE8590C,
  )..parentId = cat.id;
  final salary = Category(
    id: 'w-inc',
    name: 'Tunjangan hari raya & bonus',
    icon: 'gift',
    color: 0xFF2F9E44,
    kind: TxKind.income,
    sort: -1,
  );
  final a1 = Account(
    id: 'w-a1',
    name: 'Rekening bersama BCA Tahapan X', // 30
    initialBalance: 12345678900,
    sort: -3,
  )..kind = 'bank';
  final a9 =
      Account(
          id: 'w-a9',
          name: 'Stockbit Sekuritas Digital RDN', // 30
          initialBalance: 12345678900,
          sort: 9,
        )
        ..kind = 'investment'
        ..buyFee = 0.155
        ..sellFee = 99.999;
  final a2 = Account(id: 'w-a2', name: 'J', initialBalance: -4250000, sort: -2);
  final a3 =
      Account(
          id: 'w-a3',
          name: 'Kartu Kredit Mandiri Signature',
          type: AccountType.liability,
          initialBalance: -187500000,
          sort: -1,
        )
        ..kind = 'credit'
        ..creditLimit =
            150000000 // terpakai di atas limit
        ..statementDay = 31
        ..dueDay = 15;
  await r.upsertAll([book, shop, cat, sub, salary, a1, a2, a3, a9]);

  Txn tx(
    String id,
    int amount, {
    TxKind kind = TxKind.expense,
    String? category,
    String? account = 'w-a1',
    String? to,
    String memo = '',
    int days = 0,
    int reimburse = 0,
    bool star = false,
  }) => Txn(
    id: id,
    bookId: book.id,
    kind: kind,
    amount: amount,
    categoryId: category,
    accountId: account,
    toAccountId: to,
    occurredAt: _ago(days),
    memo: memo,
    reimburse: reimburse,
    bookmarked: star,
  );
  await r.upsertAll([
    tx(
        'w1',
        1284750000,
        category: sub.id,
        star: true,
        reimburse: 1,
        memo: 'Pelunasan uang muka rumah di Perumahan Griya Asri Kencana Blok C12 No. 7, dibayar lewat notaris #rumah #kpr', // <120
      )
      ..attachment = 'struk.jpg'
      ..reimburseFrom = 'PT Maju Bersama Sejahtera Abadi Nusantara',
    tx('w1c', 984750000, kind: TxKind.income, memo: 'Cicilan penggantian')
      ..reimburseOf = 'w1',
    tx('w2', 1, category: cat.id, memo: 'J'),
    tx('w3', 45000, account: null), // tanpa kategori & akun
    tx(
      'w4',
      9876543210,
      kind: TxKind.income,
      category: salary.id,
      memo: 'Đặng Thị Ngọc Hân 🦊 نور الهدى 王秀英',
    ),
    tx('w5', 750000000, kind: TxKind.transfer, to: 'w-a3'),
    tx(
      'w6',
      350000,
      category: cat.id,
      reimburse: 2,
      memo:
          'https://example.com/pesanan/9f8e7d6c5b4a?tab=rincian&status=selesai',
      days: 1,
    )..setFx('USD', 21.499999),
    tx('w7', 1250000, category: cat.id, memo: 'Bulanan', days: 1)
      ..splits = [TxSplit(cat.id, 1000000), TxSplit(sub.id, 250000)],
    tx(
      'w8',
      64000,
      category: cat.id,
      days: 2,
      memo: '#a #liburan-keluarga-besar-akhir-tahun #kantor #urgent #q4 #2026',
    ),
    tx('w9', 512345678, category: cat.id, days: 40),
    tx('w10', 3200000000, kind: TxKind.income, category: salary.id, days: 40),
    Budget(
      id: 'w-b1',
      name: 'Belanja rumah tangga bulanan keluarga besar',
      limit: 5000000,
      items: [BudgetItem(cat.id, 1000000), BudgetItem(sub.id, 1)],
    )..extra['rollover'] = true,
    Budget(id: 'w-b2', name: 'B', limit: 0),
    Goal(
      id: 'w-g1',
      name: 'Umrah sekeluarga plus Turki dan Dubai Desember 2027',
      target: 1250000000,
      saved: 1249999999,
      deadline: _ahead(900),
    ),
    Goal(id: 'w-g2', name: 'HP', target: 100, saved: 142, deadline: _ago(12)),
    Goal(
      id: 'w-g4',
      name: 'Nabung 52 minggu untuk mudik sekeluarga besar',
      target: 50000 * 1378,
      saved: 50000 * 3,
      extra: {
        'weeks': {
          'step': 50000,
          'start': ymd(_ago(40)),
          'shape': 'up',
          'done': [0, 1],
        },
        'receh': {'to': 10000, 'since': ymd(_ago(30)), 'taken': 0},
        'surat': 'Supaya bisa pulang bersama.',
      },
    ),
    Goal(
      id: 'w-g5',
      name: 'Laptop baru untuk pekerjaan sampingan',
      target: 12500000,
      saved: 12500000,
      extra: {
        'surat':
            'Untuk aku yang membaca ini: kamu berhasil menahan diri. '
            'Pakai laptop ini baik-baik, dan jangan lupa istirahat.',
      },
    ),
    Goal(id: 'w-g3', name: '🏠', target: 9750000000),
    Debt(
        id: 'w-d1',
        person: 'Aleksandra Wiśniewska-Kowalczyk Montgomery III',
        amount: 2147483647,
        paid: 1,
        due: _ago(400),
        memo: 'Cicilan KPR rumah subsidi tahap dua, lewat bank penyalur',
      )
      ..tenor = 240
      ..installment = 8947848
      ..payDay = 31,
    Debt(
      id: 'w-d2',
      person: 'J',
      kind: DebtKind.lend,
      amount: 1,
      due: _ahead(1),
    ),
    RecurringRule(
      id: 'w-r1',
      bookId: book.id,
      amount: 125000000,
      categoryId: sub.id,
      accountId: a1.id,
      frequency: Frequency.year,
      nextDate: _ahead(3),
      memo: 'Uang kuliah tunggal semester genap Universitas Gadjah Mada',
    )..every = 2,
    RecurringRule(id: 'w-r2', bookId: book.id, amount: 1, nextDate: _ahead(1)),
    Vehicle(
      id: 'w-v1',
      name: 'Mitsubishi Xpander Ultimate CVT 2024',
      kind: VehicleKind.car,
      plate: 'AB 1234 WXY',
      odometer: 1284567,
      taxDue: _ago(200),
      plateDue: _ahead(1500),
      lastServiceAt: _ago(500),
      lastServiceKm: 1200000,
    ),
    Vehicle(id: 'w-v2', name: 'X'),
    Challenge(
      id: 'w-c1',
      kind: ChallengeKind.catcap,
      title: 'Perlengkapan & peralatan rumah maksimal Rp1.000.000 seminggu',
      start: _ago(1),
      days: 7,
      amount: 1000000,
      categoryId: cat.id,
    ),
    Arisan(
      id: 'a-w1',
      name: 'Arisan ibu-ibu RT 05 RW 12 Perumahan Griya Asri Sejahtera',
      amount: 123456789012,
      members: ['Aku', for (var i = 1; i < 12; i++) 'Bu Sri Wahyuningsih $i'],
      winners: [0, 3, 5],
      startDate: _ago(90),
    ),
    ShopList(
      id: 'w-s1',
      name: 'Belanja bulanan di pasar induk untuk warung dan rumah ibu',
      items: [
        ShopItem(
          'Beras pandan wangi kemasan dua puluh lima kilogram merek Rojolele',
          price: 123456789012,
          done: true,
        ),
        ShopItem('X'),
        for (var i = 0; i < 20; i++) ShopItem('Barang $i', price: 1000 * i),
      ],
      prices: {
        'minyak goreng kemasan pouch dua liter isi ulang hemat': 45000,
        'telur': 28000,
      },
    ),
    EventPlan(
      id: 'w-e1',
      name: 'Pernikahan Raden Ayu Kusumaningrum di Gedung Serbaguna Lama',
      icon: 'heart',
      date: _ahead(75),
      items: [
        EventItem('0', 'Katering prasmanan untuk seribu dua ratus tamu', 1),
        EventItem('1', 'X', 123456789012345),
        EventItem('2', 'Rias & busana', 0),
      ],
    ),
    UserProfile(
      name: 'Raden Mas Wiryohadikusumo Sastronegoro W',
      birth: DateTime(1900),
      gender: Gender.female,
    ),
    Kas(
      id: 'w-k1',
      name: 'Kas paguyuban warga RT 05 RW 12 Perumahan Griya Asri Sejahtera',
      dues: 1234567890,
      opening: 123456789012,
      members: [
        for (var i = 0; i < 40; i++)
          KasMember(i, 'Ibu Sri Wahyuningsih Kusumawardani $i'),
      ],
      paid: {
        ymd(DateTime.now()).substring(0, 7): {0, 1, 2},
      },
      entries: [
        KasEntry(
          _ago(3),
          -98765432109,
          'Perbaikan gapura dan lampu jalan sepanjang gang utama warga',
        ),
        KasEntry(_ago(2), 5, 'X'),
      ],
    ),
    Wish(
      id: 'w-w1',
      name: 'Sepeda gunung karbon suspensi penuh warna hijau zamrud edisi',
      price: 123456789012345,
      waitDays: 30,
    ),
    Wish(id: 'w-w2', name: 'X', price: 1, createdAt: _ago(40)),
    Wish(
      id: 'w-w3',
      name: 'Kamera mirrorless lengkap dengan tiga lensa dan tas kulitnya',
      price: 98765432109,
      status: WishStatus.skipped,
      decidedAt: _ago(1),
    ),
    OwnedAsset(
      id: 'w-h1',
      name: 'Laptop kerja 16 inci layar OLED edisi ulang tahun perusahaan',
      kind: 'laptop',
      cost: 123456789012345,
      boughtAt: _ago(700),
      residual: 12345678901234,
      debtId: 'w-d1',
      vehicleId: 'w-v1',
      appraisals: [PricePoint(_ago(20), 98765432109876)],
      note: 'Nomor seri C02XK1ABCDEF, garansi sampai akhir tahun depan',
      extra: {
        'warranty': '2030-12-31',
        'tax_info': {'Bukti kepemilikan': 'Faktur pembelian ' * 5},
      },
    ),
    for (var y = 0; y < 2; y++)
      TaxYear(
        year: DateTime.now().year - y,
        ptkp: 'K/I/3',
        figures: {
          for (final f in ['gross', 'withheld', 'free', 'other', 'zakat'])
            f: 123456789012345,
        },
      ),
    OwnedAsset(id: 'w-h2', name: 'X', kind: 'phone', cost: 1),
    OwnedAsset(
      id: 'w-h3',
      name: 'Sawah warisan keluarga besar di Kecamatan Kalasan',
      kind: 'land',
      cost: 9876543210,
      boughtAt: DateTime(1985),
      trend: AssetTrend.rising,
      growth: 7.25,
    ),
    OwnedAsset(
      id: 'w-h4',
      name: 'Sepeda motor lama peninggalan kakek dari kampung',
      kind: 'motor',
      cost: 15000000,
      boughtAt: _ago(3000),
      endedAt: _ago(30),
      soldFor: 9876543210,
    ),
    Investment(
      id: 'w-n1',
      name: 'Logam Mulia Antam Certieye 100 gram (LM)',
      trades: [
        InvestTrade(
          id: 'w-n1a',
          kind: TradeKind.buy,
          at: _ago(200),
          qty: 1284.12345678,
          amount: 1987654321,
          fee: 12500000,
          note: 'Butik emas Logam Mulia Pulo Gadung, antre dari subuh',
        ),
        InvestTrade(
          id: 'w-n1b',
          kind: TradeKind.sell,
          at: _ago(3),
          qty: 0.00000001,
          amount: 1,
        ),
      ],
      prices: [PricePoint(_ago(0), 2987654.4321)],
      note: 'Kotak penyimpanan bank nomor 128B, kunci dipegang berdua',
    ),
    Investment(
        id: 'w-n3',
        name: 'Vanguard Total World Stock ETF (Bartholomew)',
        kind: 'foreign',
        trades: [
          InvestTrade(
            id: 'w-n3a',
            kind: TradeKind.buy,
            at: _ago(400),
            qty: 12345.6789,
            amount: 98765432100,
            fee: 123456789,
            fx: 15123.45,
          ),
          InvestTrade(
            id: 'w-n3b',
            kind: TradeKind.split,
            at: _ago(90),
            amount: 0,
            ratio: 12.3456,
          ),
          InvestTrade(
            id: 'w-n3c',
            kind: TradeKind.bonus,
            at: _ago(60),
            qty: 1234.5678,
            amount: 0,
            note: 'Dividen berupa saham dari laba tahun buku yang lalu',
          ),
        ],
        prices: [PricePoint(_ago(45), 1234567.89, fx: 17654.32)],
      )
      ..code = 'VTWAXVTWAXVT'
      ..currency = 'USD'
      ..accountId = 'w-a9'
      ..planAmount = 9876543210
      ..planDay = 31
      ..priceHigh = 1000000.12345
      ..priceLow = 1.00000001,
    Investment(
        id: 'w-n2',
        name: 'X',
        kind: 'deposit',
        due: _ahead(1),
        trades: [
          InvestTrade(
            id: 'w-n2a',
            kind: TradeKind.buy,
            at: _ago(90),
            qty: 9876543210,
            amount: 9876543210,
          ),
          InvestTrade(
            id: 'w-n2b',
            kind: TradeKind.income,
            at: _ago(1),
            amount: 123456789,
          ),
        ],
        prices: [PricePoint(_ago(1), 0.5)],
      )
      ..rate = 12.345
      ..taxPct = 20
      ..payEvery = 1
      ..rollMonths = 1,
    Product(
      id: 'w-p1',
      bookId: shop.id,
      name: 'Beras Pandan Wangi Premium Cianjur 25 kg (karung biru)',
      sku: 'BRS-PDW-CJR-25KG-KRG-BIRU',
      price: 412500,
      cost: 398000,
      stock: -12.5,
      minStock: 10,
      unit: 'karung',
    ),
    Product(id: 'w-p2', bookId: shop.id, name: 'Es', price: 1, stock: 1284567),
    Contact(
      id: 'w-k1',
      bookId: shop.id,
      name: 'CV Bartholomew Fitzgerald Northwind Industries Indonesia',
      phone: '+62 812-3456-7890-1234',
      address: 'Jl. Raya Yogyakarta–Magelang KM 12,5',
    ),
    Invoice(
      id: 'w-i1',
      bookId: shop.id,
      number: 'INV/2026/12/BAROKAH/000128',
      contactId: 'w-k1',
      date: _ago(1),
      due: _ago(0),
      lines: [
        InvoiceLine(
          productId: 'w-p1',
          name: 'Beras Pandan Wangi Premium Cianjur 25 kg (karung biru)',
          qty: 1250.5,
          price: 412500,
          cost: 398000,
        ),
      ],
      discount: 1,
      shipping: 2500000,
      paid: 100,
    ),
    Invoice(
      id: 'w-i2',
      bookId: shop.id,
      kind: InvoiceKind.purchase,
      number: '1',
      date: _ago(0),
      lines: [InvoiceLine(name: 'Es', price: 1)],
    ),
  ]);
  r.settings.selectedBookId = null;
}
