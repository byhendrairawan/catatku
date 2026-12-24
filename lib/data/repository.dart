import 'dart:async';

import 'package:material_ui/material_ui.dart' show ChangeNotifier;
import 'package:sembast/sembast.dart';
import 'package:uuid/uuid.dart';

import '../domain/calc.dart';
import 'models.dart';
import 'seed.dart';

const tBooks = 'books',
    tAccounts = 'accounts',
    tCategories = 'categories',
    tTxns = 'transactions',
    tBudgets = 'budgets',
    tRecurring = 'recurring_rules',
    tGoals = 'goals',
    tDebts = 'debts',
    tVehicles = 'vehicles',
    tProducts = 'products',
    tContacts = 'contacts',
    tInvoices = 'invoices',
    tChallenges = 'challenges',
    tInvestments = 'investments',
    tWishes = 'wishes',
    tArisans = 'arisans',
    tShopLists = 'shop_lists',
    tEvents = 'events',
    tKas = 'kas';

/// Semua tabel lokal (dipakai saat memuat, mencadangkan, dan memulihkan).
const dataTables = [
  tBooks,
  tAccounts,
  tCategories,
  tRecurring,
  tTxns,
  tBudgets,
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
];

Entity entityFromJson(String table, Json j) => switch (table) {
  tBooks => Book.fromJson(j),
  tAccounts => Account.fromJson(j),
  tCategories => Category.fromJson(j),
  tTxns => Txn.fromJson(j),
  tBudgets => Budget.fromJson(j),
  tRecurring => RecurringRule.fromJson(j),
  tGoals => Goal.fromJson(j),
  tDebts => Debt.fromJson(j),
  tVehicles => Vehicle.fromJson(j),
  tProducts => Product.fromJson(j),
  tContacts => Contact.fromJson(j),
  tInvoices => Invoice.fromJson(j),
  tChallenges => Challenge.fromJson(j),
  tInvestments => Investment.fromJson(j),
  tWishes => Wish.fromJson(j),
  tArisans => Arisan.fromJson(j),
  tShopLists => ShopList.fromJson(j),
  tEvents => EventPlan.fromJson(j),
  tKas => Kas.fromJson(j),
  _ => throw ArgumentError(table),
};

String tableOf(Entity e) => switch (e) {
  Book() => tBooks,
  Account() => tAccounts,
  Category() => tCategories,
  Txn() => tTxns,
  Budget() => tBudgets,
  RecurringRule() => tRecurring,
  Goal() => tGoals,
  Debt() => tDebts,
  Vehicle() => tVehicles,
  Product() => tProducts,
  Contact() => tContacts,
  Invoice() => tInvoices,
  Challenge() => tChallenges,
  Investment() => tInvestments,
  Wish() => tWishes,
  Arisan() => tArisans,
  ShopList() => tShopLists,
  EventPlan() => tEvents,
  Kas() => tKas,
  _ => throw ArgumentError(e.runtimeType.toString()),
};

const _uuid = Uuid();
String newId() => _uuid.v4();

/// Sumber data tunggal aplikasi: data di memori + tersimpan di sembast (offline-first).
class Repository extends ChangeNotifier {
  Repository(this._db);

  final Database? _db; // null = hanya memori (dipakai di tes)
  final Map<String, Map<String, Entity>> _data = {
    for (final t in dataTables) t: {},
  };
  Settings settings = Settings();
  final _settingsStore = StoreRef<String, Object?>('meta');

  static Future<Repository> open(Future<Database> Function() opener) async {
    final repo = Repository(await opener());
    await repo._load();
    return repo;
  }

  Future<void> _load() async {
    final db = _db!;
    for (final t in dataTables) {
      final recs = await stringMapStoreFactory.store(t).find(db);
      for (final r in recs) {
        _data[t]![r.key] = entityFromJson(
          t,
          Map<String, dynamic>.from(r.value),
        );
      }
    }
    settings = Settings.fromJson(
      (await _settingsStore.record('settings').get(db)) as Json?,
    );
    if (_data[tBooks]!.isEmpty) {
      await seedDefaults(this, withSamples: true);
    } else if (settings.extra['catV5'] != true) {
      await migrateCategories(
        this,
        since: settings.extra['catV4'] == true ? 4 : 0,
      );
    }
    if (settings.extra['catV5'] != true) {
      settings.extra['catV4'] = true;
      settings.extra['catV5'] = true;
      await saveSettings();
    }
    await mergeDuplicateCategories(this);
    runRecurring();
    await purgeTombstones();
  }

  // ---------- akses (hasil di-cache sampai ada perubahan, supaya build tetap ringan)
  final Map<String, Object> _memo = {};
  T _m<T extends Object>(String k, T Function() f) =>
      _memo.putIfAbsent(k, f) as T;
  void _invalidate() => _memo.clear();

  /// Pengaturan berubah, catatannya tidak: daftar yang sudah diurutkan dan
  /// saldo tetap dipakai, hanya hitungan layar yang diulang.
  void _invalidateUi() => _memo.removeWhere((k, _) => k.startsWith('ui:'));

  /// Menyimpan hasil hitungan berat (mis. lencana, rangkaian hari) sampai
  /// data berubah. [key] harus memuat semua masukan lain, misalnya tanggal.
  T memo<T extends Object>(String key, T Function() compute) =>
      _m('ui:$key', compute);

  Iterable<T> _live<T extends Entity>(String t) =>
      _data[t]!.values.where((e) => !e.deleted).cast<T>();
  List<Book> get books => _m(
    'books',
    () =>
        _live<Book>(tBooks).toList()..sort((a, b) => a.sort.compareTo(b.sort)),
  );
  List<Book> get activeBooks =>
      _m('activeBooks', () => books.where((b) => !b.archived).toList());
  List<Account> get accounts => _m(
    'accounts',
    () =>
        _live<Account>(tAccounts).toList()
          ..sort((a, b) => a.sort.compareTo(b.sort)),
  );
  List<Category> get categories => _m(
    'categories',
    () =>
        _live<Category>(tCategories).toList()
          ..sort((a, b) => a.sort.compareTo(b.sort)),
  );

  /// Termasuk yang sudah dihapus (untuk migrasi).
  List<Category> get allCategories =>
      _data[tCategories]!.values.cast<Category>().toList();

  /// Kategori utama (tanpa induk) untuk satu jenis.
  List<Category> rootsOf(TxKind k) => _m(
    'roots:${k.name}',
    () => categoriesOf(k)
        .where(
          (c) => c.parentId == null || category(c.parentId)?.deleted != false,
        )
        .toList(),
  );

  /// Kategori utama diikuti subkategorinya (urutan pohon) untuk daftar pilihan.
  List<Category> treeOf(TxKind k) => _m(
    'tree:${k.name}',
    () => [
      for (final c in rootsOf(k)) ...[c, ...childrenOf(c.id)],
    ],
  );

  /// Kategori menurut jalur "Induk/Sub" (nama induk boleh memuat "/"); jatuh ke induk bila sub tidak ada.
  Category? byPath(TxKind k, String path) {
    final roots = rootsOf(k);
    Category? named(Iterable<Category> l, String n) =>
        l.where((c) => c.name.toLowerCase() == n.toLowerCase()).firstOrNull;
    final whole = named(roots, path);
    if (whole != null) return whole;
    final i = path.indexOf('/');
    if (i < 0) return null;
    final root = named(roots, path.substring(0, i));
    if (root == null) return null;
    return named(childrenOf(root.id), path.substring(i + 1)) ?? root;
  }

  /// Buku bawaan untuk catatan baru.
  String get defaultBookId {
    final sel = book(settings.selectedBookId);
    if (sel != null && !sel.deleted && !sel.archived) return sel.id;
    return (activeBooks.isNotEmpty ? activeBooks : books).first.id;
  }

  /// Nama lengkap kategori, mis. "Makanan › Nasi & lauk".
  String catLabel(String? id) {
    final c = category(id);
    if (c == null) return 'Tanpa kategori';
    final p = category(c.parentId);
    return p == null || p.deleted ? c.name : '${p.name} › ${c.name}';
  }

  /// Subkategori dari [parentId].
  List<Category> childrenOf(String? parentId) => parentId == null
      ? const []
      : _m(
          'kids:$parentId',
          () => categories.where((c) => c.parentId == parentId).toList(),
        );

  /// Kategori utama dari [id] (dirinya sendiri bila bukan subkategori).
  String? rootId(String? id) {
    final c = category(id);
    if (c == null) return id;
    final p = category(c.parentId);
    return p == null || p.deleted ? id : p.id;
  }

  /// Peta subkategori → induk, untuk anggaran.
  Map<String, String> get parentMap => _m(
    'parents',
    () => {
      for (final c in categories)
        if (c.parentId != null) c.id: c.parentId!,
    },
  );

  List<Category> categoriesOf(TxKind k) =>
      _m('cat:${k.name}', () => categories.where((c) => c.kind == k).toList());

  /// Kategori yang paling sering dicatat dalam 60 hari terakhir (paling
  /// banyak 6), untuk pintasan di layar catat.
  List<Category> frequentCategories(TxKind k, {DateTime? now}) {
    final t = now ?? DateTime.now();
    final from = DateTime(t.year, t.month, t.day - 60);
    return _m('freq:${k.name}:$from', () {
      final n = <String, int>{};
      for (final x in allTxns) {
        if (x.occurredAt.isBefore(from)) break; // urut turun
        final c = category(x.categoryId);
        if (x.kind != k || c == null || c.deleted) continue;
        n[c.id] = (n[c.id] ?? 0) + 1;
      }
      final top = n.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      return [for (final e in top.take(6)) category(e.key)!];
    });
  }

  /// Kategori cadangan bila tebakan tidak ada: "Lainnya" (induk) bila ada,
  /// selain itu kategori induk terakhir. Bukan sekadar urutan terakhir, yang
  /// bisa jatuh ke subkategori atau kategori usaha hasil migrasi.
  Category? fallbackCategory(TxKind k) {
    final roots = categoriesOf(k).where((c) => c.parentId == null).toList();
    return roots.where((c) => c.name.toLowerCase() == 'lainnya').firstOrNull ??
        roots.lastOrNull ??
        categoriesOf(k).lastOrNull;
  }

  List<Txn> get allTxns => _m(
    'allTxns',
    () =>
        _live<Txn>(tTxns).toList()
          ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt)),
  );
  List<Budget> get budgets =>
      _m('budgets', () => _live<Budget>(tBudgets).toList());
  List<RecurringRule> get recurring => _m(
    'recurring',
    () =>
        _live<RecurringRule>(tRecurring).toList()
          ..sort((a, b) => a.nextDate.compareTo(b.nextDate)),
  );
  List<Goal> get goals => _m(
    'goals',
    () =>
        _live<Goal>(tGoals).toList()..sort((a, b) => a.sort.compareTo(b.sort)),
  );
  List<Debt> get debts => _m(
    'debts',
    () => _live<Debt>(tDebts).toList()
      ..sort(
        (a, b) => (a.due ?? DateTime(9999)).compareTo(b.due ?? DateTime(9999)),
      ),
  );

  List<Vehicle> get vehicles => _m(
    'vehicles',
    () =>
        _live<Vehicle>(tVehicles).toList()
          ..sort((a, b) => a.sort.compareTo(b.sort)),
  );
  List<Product> productsOf(String bookId) => _m(
    'prod:$bookId',
    () => _live<Product>(tProducts).where((p) => p.bookId == bookId).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
  );
  List<Contact> contactsOf(String bookId) => _m(
    'cont:$bookId',
    () => _live<Contact>(tContacts).where((c) => c.bookId == bookId).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
  );
  List<Invoice> invoicesOf(String bookId) => _m(
    'inv:$bookId',
    () =>
        _live<Invoice>(tInvoices).where((i) => i.bookId == bookId).toList()
          ..sort((a, b) => b.date.compareTo(a.date)),
  );
  List<Book> get businessBooks =>
      _m('bizBooks', () => activeBooks.where((b) => b.business).toList());
  Product? product(String? id) => _data[tProducts]![id] as Product?;
  Contact? contact(String? id) => _data[tContacts]![id] as Contact?;
  Invoice? invoice(String? id) => _data[tInvoices]![id] as Invoice?;
  List<Challenge> get challenges => _m(
    'challenges',
    () =>
        _live<Challenge>(tChallenges).toList()
          ..sort((a, b) => b.start.compareTo(a.start)),
  );
  List<Investment> get investments => _m(
    'investments',
    () => _live<Investment>(tInvestments).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
  );

  /// Daftar keinginan, yang terbaru di atas.
  List<Wish> get wishes => _m(
    'wishes',
    () =>
        _live<Wish>(tWishes).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
  );
  List<Arisan> get arisans => _m(
    'arisans',
    () =>
        _live<Arisan>(tArisans).toList()
          ..sort((a, b) => b.startDate.compareTo(a.startDate)),
  );
  List<ShopList> get shopLists => _m(
    'shopLists',
    () => _live<ShopList>(tShopLists).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
  );

  /// Acara, yang paling dekat di atas; tanpa tanggal di bawah.
  List<EventPlan> get events => _m(
    'events',
    () => _live<EventPlan>(tEvents).toList()
      ..sort(
        (a, b) =>
            (a.date ?? DateTime(9999)).compareTo(b.date ?? DateTime(9999)),
      ),
  );
  List<Kas> get kasList => _m(
    'kas',
    () => _live<Kas>(tKas).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
  );
  Investment? investment(String? id) => _data[tInvestments]![id] as Investment?;
  Vehicle? vehicle(String? id) => _data[tVehicles]![id] as Vehicle?;
  Debt? debt(String? id) => _data[tDebts]![id] as Debt?;

  /// Transaksi pada buku yang dipilih (atau semua buku), terbaru di atas.
  List<Txn> get txns {
    var sel = settings.selectedBookId;
    // Buku terpilih sudah dihapus (mis. dari perangkat lain): tampilkan semua.
    if (sel != null && book(sel)?.deleted != false) sel = null;
    return _m(
      'txns:$sel',
      () => allTxns.where((t) => sel == null || t.bookId == sel).toList(),
    );
  }

  /// Transaksi buku terpilih dengan tanggal di antara [from] dan [to]
  /// (keduanya tanggal, inklusif). Memakai pencarian biner pada [txns] yang
  /// sudah urut terbaru di atas, jadi tetap ringan walau data puluhan ribu.
  List<Txn> txnsBetween(DateTime from, DateTime to) =>
      _between(txns, 'between:${settings.selectedBookId}', from, to);

  /// Seperti [txnsBetween] untuk semua buku.
  List<Txn> allBetween(DateTime from, DateTime to) =>
      _between(allTxns, 'allBetween', from, to);

  List<Txn> _between(List<Txn> list, String key, DateTime from, DateTime to) {
    final lo = DateTime(from.year, from.month, from.day);
    final hi = DateTime(to.year, to.month, to.day + 1);
    return _m(
      '$key:$lo:$hi',
      () => list.sublist(_firstBefore(list, hi), _firstBefore(list, lo)),
    );
  }

  /// Indeks pertama di [list] (urut turun) yang waktunya sebelum [t].
  static int _firstBefore(List<Txn> list, DateTime t) {
    var lo = 0, hi = list.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (list[mid].occurredAt.isBefore(t)) {
        hi = mid;
      } else {
        lo = mid + 1;
      }
    }
    return lo;
  }

  Book? book(String? id) => _data[tBooks]![id] as Book?;
  Account? account(String? id) => _data[tAccounts]![id] as Account?;
  Category? category(String? id) => _data[tCategories]![id] as Category?;
  Entity? byId(String table, String id) => _data[table]![id];
  Iterable<Entity> all(String table) =>
      _data[table]!.values.where((e) => !e.deleted);

  /// Saldo satu akun. Semua akun dihitung dalam sekali lewat lalu disimpan,
  /// jadi menambah dompet tidak membuat aplikasi makin lambat.
  int balanceOf(Account a) =>
      _m('balances', () => accountBalances(accounts, allTxns))[a.id] ??
      _m('bal:${a.id}', () => accountBalance(a, allTxns));

  /// Pemakaian anggaran [b] pada periode yang memuat [now].
  BudgetUsage usageOf(Budget b, DateTime now) => memo(
    'use:${b.id}:${dayOf(now)}',
    () {
      final s = settings;
      DateRange range(DateTime at) =>
          cycleRange(b, at, monthStart: s.monthStart, weekStart: s.weekStart);
      final cur = range(now);
      // Cukup melihat periode ini, dan periode lalu bila sisanya dibawa.
      final prev = b.rollover && b.cycle != Cycle.custom
          ? range(DateTime(cur.start.year, cur.start.month, cur.start.day - 1))
          : cur;
      return budgetUsage(
        b,
        allBetween(prev.start, cur.end),
        now,
        monthStart: s.monthStart,
        weekStart: s.weekStart,
        parents: parentMap,
        since: allTxns.lastOrNull?.occurredAt,
      );
    },
  );

  // ---------- perubahan lokal
  /// [touch] = false mempertahankan updatedAt (untuk data yang dibuat otomatis).
  Future<void> upsert(Entity e, {bool notify = true, bool touch = true}) async {
    if (touch) e.updatedAt = DateTime.now().toUtc();
    e.dirty = true;
    await _put(tableOf(e), e);
    if (notify) _changed();
  }

  Future<void> upsertAll(Iterable<Entity> list, {bool touch = true}) async {
    final all = list.toList();
    final now = DateTime.now().toUtc();
    for (final e in all) {
      if (touch) e.updatedAt = now;
      e.dirty = true;
    }
    await _putAll([for (final e in all) (tableOf(e), e)]);
    _changed();
  }

  Future<void> remove(Entity e) async {
    e.deleted = true;
    await upsert(e);
  }

  Future<void> _put(String table, Entity e) async {
    _data[table]![e.id] = e;
    _invalidate();
    final db = _db;
    if (db != null) {
      await stringMapStoreFactory.store(table).record(e.id).put(db, e.toJson());
    }
  }

  /// Menyimpan banyak entitas dalam satu transaksi basis data. Jauh lebih
  /// cepat daripada satu per satu (impor, pulihkan cadangan, sinkron), dan
  /// kalau gagal di tengah jalan tidak meninggalkan data yang tersimpan separuh.
  Future<void> _putAll(List<(String, Entity)> list) async {
    if (list.isEmpty) return;
    for (final (table, e) in list) {
      _data[table]![e.id] = e;
    }
    _invalidate();
    final db = _db;
    if (db == null) return;
    // Dibaca sekarang, bukan di dalam transaksi: entitas bisa diubah lagi
    // selagi menunggu giliran menulis.
    final rows = [for (final (table, e) in list) (table, e.id, e.toJson())];
    await db.transaction((tx) async {
      for (final (table, id, json) in rows) {
        await stringMapStoreFactory.store(table).record(id).put(tx, json);
      }
    });
  }

  void _changed() {
    notifyListeners();
    onLocalChange?.call();
  }

  // ---------- sinkronisasi
  /// Dipanggil setiap ada perubahan lokal (untuk menjadwalkan sinkron).
  void Function()? onLocalChange;

  /// Semua entitas satu tabel, termasuk yang terhapus (untuk sinkron).
  List<Entity> allOf(String table) => _data[table]!.values.toList();

  /// Entitas yang belum terkirim ke server.
  List<Entity> dirtyOf(String table) =>
      _data[table]!.values.where((e) => e.dirty).toList();

  /// Menandai entitas sudah terkirim, bila belum diubah lagi sejak dikirim.
  /// [sent] = id → waktu ubah saat dikirim.
  Future<void> markClean(String table, Map<String, DateTime> sent) async {
    final done = <(String, Entity)>[];
    for (final MapEntry(key: id, value: at) in sent.entries) {
      final e = _data[table]![id];
      if (e == null || e.updatedAt != at) continue;
      e.dirty = false;
      done.add((table, e));
    }
    await _putAll(done);
  }

  /// Menerapkan baris dari perangkat lain (menang yang paling baru).
  Future<bool> applyRemote(String table, Json j) =>
      applyRemoteAll([(table, j)]);

  /// Menerapkan banyak baris sekaligus. Hasilnya true bila ada yang berubah.
  Future<bool> applyRemoteAll(List<(String, Json)> rows) async {
    final win = <String, (String, Entity)>{};
    for (final (table, j) in rows) {
      final remote = entityFromJson(table, j);
      final key = '$table/${remote.id}';
      final local = win[key]?.$2 ?? _data[table]![remote.id];
      if (local != null && !remote.updatedAt.isAfter(local.updatedAt)) continue;
      remote.dirty = false;
      win[key] = (table, remote);
    }
    await _putAll(win.values.toList());
    return win.isNotEmpty;
  }

  /// Menghapus permanen catatan yang sudah lama dihapus (tombstone) supaya
  /// basis data tidak terus membesar. Yang dibersihkan hanya transaksi,
  /// anggaran, dan tantangan yang dihapus lebih dari [age] lalu, tidak dirujuk
  /// data lain, dan (bila sinkron pernah dipakai) sudah terkirim ke server.
  /// Transaksi dari aturan berulang dibiarkan agar tidak dibuat ulang.
  Future<int> purgeTombstones({
    Duration age = const Duration(days: 90),
    DateTime? now,
  }) async {
    final cutoff = (now ?? DateTime.now()).toUtc().subtract(age);
    final synced =
        settings.extra['sync_used'] == true ||
        settings.extra['vault_key'] != null;
    final db = _db;
    var n = 0;
    for (final t in const [tTxns, tBudgets, tChallenges]) {
      final gone = [
        for (final e in _data[t]!.values)
          if (e.deleted &&
              e.updatedAt.isBefore(cutoff) &&
              (!synced || !e.dirty) &&
              !(e is Txn && e.recurringId != null))
            e.id,
      ];
      if (gone.isEmpty) continue;
      for (final id in gone) {
        _data[t]!.remove(id);
      }
      if (db != null) {
        await stringMapStoreFactory.store(t).records(gone).delete(db);
      }
      n += gone.length;
    }
    if (n > 0) _invalidate();
    return n;
  }

  /// Memberi tahu UI tanpa memicu sinkron lagi.
  void notifyRemote() => notifyListeners();

  /// Belum ada catatan buatan pengguna (hanya data bawaan/contoh).
  bool get isPristine =>
      !allTxns.any((t) => t.extra['sample'] != true) &&
      goals.every((g) => g.extra['sample'] == true) &&
      debts.every((d) => d.extra['sample'] == true) &&
      vehicles.every((v) => v.extra['sample'] == true) &&
      _data[tInvoices]!.isEmpty &&
      _data[tProducts]!.isEmpty &&
      _data[tInvestments]!.isEmpty &&
      _data[tWishes]!.isEmpty &&
      _data[tArisans]!.isEmpty &&
      _data[tShopLists]!.isEmpty &&
      _data[tEvents]!.isEmpty &&
      _data[tKas]!.isEmpty;

  /// Menghapus semua data lokal (dipakai sebelum menarik data akun ke perangkat baru).
  Future<void> clearAll() async {
    final db = _db;
    for (final t in dataTables) {
      _data[t]!.clear();
      if (db != null) await stringMapStoreFactory.store(t).drop(db);
    }
    _invalidate();
    notifyListeners();
  }

  /// Menghapus semua catatan di perangkat ini lalu mengisi ulang data bawaan.
  /// Pengaturan tampilan dan PIN dipertahankan; data sinkron di server tidak
  /// tersentuh (penghapusan lokal tidak dikirim sebagai perubahan).
  Future<void> wipeLocal() async {
    await clearAll();
    settings
      ..selectedBookId = null
      ..lastBackup = null;
    settings.extra
      ..remove('vault_key')
      ..remove('vault_salt')
      ..remove('sync_cursor');
    await saveSettings();
    await seedDefaults(this);
  }

  Future<void> saveSettings() async {
    _invalidateUi();
    final db = _db;
    if (db != null) {
      await _settingsStore.record('settings').put(db, settings.toJson());
    }
    notifyListeners();
  }

  // ---------- fitur
  int runRecurring() {
    final created = <Txn>[];
    for (final r in recurring) {
      final before = r.nextDate;
      final due = dueRecurring(r, DateTime.now());
      if (due.isNotEmpty || r.nextDate != before) {
        // Id-nya tetap per tanggal: yang sudah ada (mis. sudah dibuat perangkat
        // lain, atau sengaja dihapus/diubah pengguna) tidak dibuat ulang.
        created.addAll(due.where((t) => _data[tTxns]![t.id] == null));
        upsert(r, notify: false);
      }
    }
    if (created.isNotEmpty) upsertAll(created, touch: false);
    return created.length;
  }

  /// Menyamakan jumlah terbayar nota dengan transaksi pembayarannya
  /// (dipanggil setelah transaksi nota diubah, dihapus, atau dikembalikan).
  Future<void> syncInvoicePaid(String? invoiceId) async {
    final inv = invoice(invoiceId);
    if (inv == null || inv.deleted) return;
    final paid = allTxns
        .where((t) => t.invoiceId == inv.id)
        .fold(0, (a, t) => a + t.amount);
    if (paid == inv.paid) return;
    inv.paid = paid;
    await upsert(inv);
  }

  /// Memulihkan cadangan. Bila perangkat masih berisi data bawaan/contoh saja,
  /// data itu dibersihkan dulu supaya tidak tercampur (akun ganda, saldo contoh).
  Future<int> restoreBackup(List<Entity> list) async {
    if (list.whereType<Book>().any((b) => !b.deleted) && isPristine) {
      final old = <Entity>[
        for (final t in dataTables)
          for (final e in all(t).toList()) e..deleted = true,
      ];
      await upsertAll(old);
    }
    await upsertAll(list);
    await mergeDuplicateCategories(this);
    final sel = book(settings.selectedBookId);
    if (settings.selectedBookId != null && (sel == null || sel.deleted)) {
      settings.selectedBookId = null;
      await saveSettings();
    }
    return list.length;
  }

  Future<void> removeSamples() async {
    final list = <Entity>[];
    for (final t in allTxns.where((t) => t.extra['sample'] == true)) {
      t.deleted = true;
      list.add(t);
    }
    for (final b in budgets.where((b) => b.extra['sample'] == true)) {
      b.deleted = true;
      list.add(b);
    }
    for (final e in <Entity>[
      ...recurring,
      ...goals,
      ...debts,
      ...vehicles,
    ].where((e) => e.extra['sample'] == true)) {
      e.deleted = true;
      list.add(e);
    }
    for (final a in accounts) {
      // Hanya saldo awal contoh yang dinolkan; saldo yang diisi pengguna tetap.
      if (a.initialBalance != 0 && isSampleBalance(a)) {
        a.initialBalance = 0;
        a.extra.remove('sample_balance');
        list.add(a);
      }
    }
    await upsertAll(list);
  }

  bool get hasSamples => allTxns.any((t) => t.extra['sample'] == true);
}
