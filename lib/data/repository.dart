import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ChangeNotifier, debugPrint;
import 'package:sembast/sembast.dart';
import 'package:uuid/uuid.dart';

import '../domain/calc.dart';
import 'models.dart';
import 'seed.dart';
import 'txn_pack.dart';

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
    tKas = 'kas',
    tProfile = 'profil',
    tAssets = 'assets',
    tTaxYears = 'spt',
    tRules = 'aturan',
    tSalaries = 'gaji',
    tFreeDays = 'hari_bebas',
    tGoalPhotos = 'foto_target';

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
  tProfile,
  tAssets,
  tTaxYears,
  tRules,
  tSalaries,
  tFreeDays,
  tGoalPhotos,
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
  tProfile => UserProfile.fromJson(j),
  tAssets => OwnedAsset.fromJson(j),
  tTaxYears => TaxYear.fromJson(j),
  tRules => AutoRule.fromJson(j),
  tSalaries => Salary.fromJson(j),
  tFreeDays => FreeDay.fromJson(j),
  tGoalPhotos => GoalPhoto.fromJson(j),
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
  UserProfile() => tProfile,
  OwnedAsset() => tAssets,
  TaxYear() => tTaxYears,
  AutoRule() => tRules,
  Salary() => tSalaries,
  FreeDay() => tFreeDays,
  GoalPhoto() => tGoalPhotos,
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
    await _loadPacks(db);
    for (final t in dataTables) {
      final recs = await stringMapStoreFactory.store(t).find(db);
      for (final r in recs) {
        try {
          final e = entityFromJson(t, Map<String, dynamic>.from(r.value));
          // Baris biasa selalu lebih baru dari isi paketnya.
          _data[t]![r.key] = e;
          if (t == tTxns) _shadowPack(r.key);
        } catch (e) {
          // Satu baris rusak (atau dari versi lebih baru) tidak boleh membuat
          // seluruh aplikasi gagal dibuka. Barisnya dibiarkan di penyimpanan.
          debugPrint('Baris $t/${r.key} dilewati: $e');
        }
      }
    }
    settings = Settings.fromJson(
      (await _settingsStore.record('settings').get(db)) as Json?,
    );
    final log = await _settingsStore.record('errors').get(db);
    if (log is List) {
      errors = [
        for (final e in log)
          if (e is Map) Json.from(e),
      ];
    }
    if (_data[tBooks]!.isEmpty) {
      await seedDefaults(this, withSamples: true);
    } else if (settings.extra['catV10'] != true) {
      await upgradeIcons(this);
      await migrateCategories(
        this,
        since: settings.extra['catV9'] == true
            ? 9
            : settings.extra['catV8'] == true
            ? 8
            : settings.extra['catV7'] == true
            ? 7
            : settings.extra['catV6'] == true
            ? 6
            : settings.extra['catV5'] == true
            ? 5
            : settings.extra['catV4'] == true
            ? 4
            : 0,
      );
    }
    if (settings.extra['catV10'] != true) {
      settings.extra['catV4'] = true;
      settings.extra['catV5'] = true;
      settings.extra['catV6'] = true;
      settings.extra['catV7'] = true;
      settings.extra['catV8'] = true;
      settings.extra['catV9'] = true;
      settings.extra['catV10'] = true;
      await saveSettings();
    }
    await mergeDuplicateCategories(this);
    // Dengan sinkron aktif, tagihan berulang menunggu tarikan pertama: aturannya
    // mungkin sudah diubah atau dihapus di perangkat lain.
    if (settings.extra['vault_key'] == null) runRecurring();
    await purgeTombstones();
  }

  // ---------- catatan lama yang dipadatkan (lihat txn_pack.dart)
  final _packs = stringMapStoreFactory.store('catatan_lama');

  /// Catatan yang isinya ada di paket → nama paketnya.
  final Map<String, String> _packed = {};

  /// Catatan di [_packed] yang juga punya baris biasa, karena diubah setelah
  /// dipadatkan. Baris biasanya yang berlaku.
  final Set<String> _shadowed = {};

  /// Paket yang tidak terbaca (mis. dari versi lebih baru): jangan ditimpa.
  final Set<String> _badPacks = {};
  bool _packing = false;

  /// Banyaknya catatan yang tersimpan padat.
  int get packedCount => _packed.length - _shadowed.length;

  void _shadowPack(String id) {
    if (_packed.containsKey(id)) _shadowed.add(id);
  }

  /// Naik setiap kali seluruh data diganti, untuk membatalkan [packOld] yang
  /// sedang berjalan.
  int _packGen = 0;

  void _forgetPacks() {
    _packGen++;
    _packed.clear();
    _shadowed.clear();
    _badPacks.clear();
  }

  Future<void> _loadPacks(Database db) async {
    for (final rec in await _packs.find(db)) {
      try {
        if (rec.value['v'] != packVersion) throw const FormatException('versi');
        for (final t in unpackTxns(rec.value['z'] as String)) {
          _data[tTxns]![t.id] = t;
          _packed[t.id] = rec.key;
        }
      } catch (e) {
        _badPacks.add(rec.key);
        debugPrint('Paket ${rec.key} dilewati: $e');
      }
    }
  }

  /// Memadatkan catatan yang lebih tua dari setahun dan sudah lama tidak
  /// diubah, sebulan demi sebulan. Semua catatan tetap ada dan bisa dicari
  /// atau diubah seperti biasa. Hasilnya banyaknya catatan yang baru
  /// dipadatkan.
  ///
  /// Paket dan penghapusan baris aslinya satu transaksi, jadi bila aplikasi
  /// tertutup di tengah jalan tidak ada catatan yang hilang.
  Future<int> packOld({DateTime? now, int min = 300}) async {
    final db = _db;
    if (db == null || _packing) return 0;
    _packing = true;
    final gen = _packGen;
    final add = <String>[];
    try {
      final at = now ?? DateTime.now();
      final before = DateTime(at.year - 1, at.month);
      final still = at.toUtc().subtract(const Duration(days: 30));
      // Yang diubah setelah dipadatkan dikeluarkan dari paketnya.
      final months = <String, List<String>>{
        for (final id in _shadowed) ?_packed[id]: [],
      };
      final old = <String, List<String>>{};
      var n = 0;
      for (final t in _data[tTxns]!.values.cast<Txn>()) {
        if (t.deleted ||
            t.foreign ||
            !t.occurredAt.isBefore(before) ||
            !t.updatedAt.isBefore(still) ||
            _packed.containsKey(t.id)) {
          continue;
        }
        final d = t.occurredAt;
        final key = '${d.year}-${d.month.toString().padLeft(2, '0')}';
        if (_badPacks.contains(key)) continue;
        (old[key] ??= []).add(t.id);
        n++;
      }
      // Sedikit catatan tidak perlu dirapikan setiap kali aplikasi dibuka.
      if (n >= min) {
        for (final MapEntry(:key, :value) in old.entries) {
          months[key] = value;
        }
      }
      if (months.isEmpty) return 0;

      final write = <(String, int, String)>[];
      final drop = <String>[];
      for (final MapEntry(:key, value: ids) in months.entries) {
        final had = await _packs.record(key).get(db);
        final all = <Txn>[];
        if (had != null) {
          for (final t in unpackTxns(had['z'] as String)) {
            // Datanya sudah diganti seluruhnya (mis. pulihkan cadangan).
            if (_packed[t.id] != key) continue;
            _shadowed.contains(t.id) ? drop.add(t.id) : all.add(t);
          }
        }
        for (final id in ids) {
          final t = _data[tTxns]![id];
          if (t is! Txn || t.deleted) continue;
          all.add(t);
          add.add(id);
          // Ditandai sebelum ditulis: bila diubah sebelum paketnya tersimpan,
          // baris barunya yang menang (lihat [_shadowPack]).
          _packed[id] = key;
        }
        write.add((key, all.length, all.isEmpty ? '' : packTxns(all)));
        // Beri giliran ke layar di antara dua bulan.
        await Future<void>.delayed(Duration.zero);
      }
      var saved = false;
      await db.transaction((tx) async {
        if (gen != _packGen) return;
        saved = true;
        for (final (key, n, z) in write) {
          n == 0
              ? await _packs.record(key).delete(tx)
              : await _packs.record(key).put(tx, {
                  'v': packVersion,
                  'n': n,
                  'z': z,
                });
        }
        await stringMapStoreFactory
            .store(tTxns)
            .records([
              for (final id in add)
                if (_packed.containsKey(id) && !_shadowed.contains(id)) id,
            ])
            .delete(tx);
      });
      if (!saved) return 0;
      for (final id in drop) {
        _packed.remove(id);
        _shadowed.remove(id);
      }
      return add.length;
    } catch (_) {
      for (final id in add) {
        _packed.remove(id);
        _shadowed.remove(id);
      }
      rethrow;
    } finally {
      _packing = false;
    }
  }

  // ---------- akses (hasil di-cache sampai ada perubahan, supaya build tetap ringan)
  final Map<String, Object> _memo = {};
  T _m<T extends Object>(String k, T Function() f) =>
      _memo.putIfAbsent(k, f) as T;
  void _invalidate() {
    _memo.clear();
    _all = null;
  }

  /// Seperti [_invalidate] setelah [list] disimpan. Daftar semua catatan yang
  /// sudah urut cukup disisipi, tidak disusun ulang: dengan puluhan ribu
  /// catatan, mengurutkannya setiap kali menyimpan terasa tersendat.
  void _invalidateFor(List<(String, Entity)> list) {
    final all = _all;
    final txns = <String, Txn>{
      for (final (_, e) in list)
        if (e is Txn) e.id: e,
    };
    _memo.clear();
    if (all == null || txns.isEmpty) return;
    if (txns.length > 500) {
      _all = null;
      return;
    }
    final add = [
      for (final t in txns.values)
        if (!t.deleted && !t.foreign) t,
    ]..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    final out = <Txn>[];
    var k = 0;
    for (final t in all) {
      if (txns.containsKey(t.id)) continue;
      while (k < add.length && !add[k].occurredAt.isBefore(t.occurredAt)) {
        out.add(add[k++]);
      }
      out.add(t);
    }
    // Daftar baru, karena layar bisa masih memegang yang lama.
    _all = out..addAll(add.skip(k));
  }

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
    final hidden = hiddenBooks;
    if (sel != null &&
        !sel.deleted &&
        !sel.archived &&
        !hidden.contains(sel.id)) {
      return sel.id;
    }
    return (activeBooks.where((b) => !hidden.contains(b.id)).firstOrNull ??
                activeBooks.firstOrNull ??
                books.firstOrNull ??
                _data[tBooks]!.values.firstOrNull)
            ?.id ??
        '';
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

  /// Semua catatan sendiri, terbaru di atas. Milik anggota lain di buku bersama
  /// tidak termasuk (lihat [foreignTxns]).
  List<Txn> get allTxns =>
      _all ??= _live<Txn>(tTxns).where((t) => !t.foreign).toList()
        ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
  List<Txn>? _all;

  /// Catatan anggota lain di buku bersama.
  List<Txn> get foreignTxns => _m(
    'foreignTxns',
    () => _live<Txn>(tTxns).where((t) => t.foreign).toList(),
  );

  /// Seluruh isi buku [id], termasuk catatan anggota lain, terbaru di atas.
  List<Txn> txnsOfBook(String id) => _m('txns:$id', () {
    final others = foreignTxns.where((t) => t.bookId == id);
    final mine = allTxns.where((t) => t.bookId == id);
    if (others.isEmpty) return mine.toList();
    return [...mine, ...others]
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
  });

  /// Menyimpan catatan anggota lain. Tidak pernah dikirim dari perangkat ini.
  Future<void> putForeign(List<Txn> list) async {
    if (list.isEmpty) return;
    await _putAll([for (final t in list) (tTxns, t..dirty = false)]);
    remoteRev++;
    notifyListeners();
  }

  /// Uang penggantian yang sudah masuk untuk reimburse [expenseId], terbaru di
  /// atas. Lebih dari satu bila dicicil.
  List<Txn> reimbursementsOf(String expenseId) =>
      _m('reimbIn', () {
        final out = <String, List<Txn>>{};
        for (final t in allTxns) {
          final of = t.reimburseOf;
          if (of != null && t.kind == TxKind.income) (out[of] ??= []).add(t);
        }
        return out;
      })[expenseId] ??
      const [];

  /// Gaji yang dicicil, terbaru di atas.
  List<Salary> get salaries => _m(
    'salaries',
    () =>
        _live<Salary>(tSalaries).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
  );

  /// Uang gaji [salaryId] yang sudah masuk, terbaru di atas.
  List<Txn> salaryPayments(String salaryId) =>
      _m('salaryIn', () {
        final out = <String, List<Txn>>{};
        for (final t in allTxns) {
          final of = t.salaryId;
          if (of != null && t.kind == TxKind.income) (out[of] ??= []).add(t);
        }
        return out;
      })[salaryId] ??
      const [];

  /// Sisa yang belum diganti dari pengeluaran reimburse [t]. Nol bila sudah
  /// lunas, termasuk catatan lama yang lunas tanpa uang masuk.
  int reimburseLeft(Txn t) {
    if (t.reimburse != 1) return 0;
    final left =
        t.amount - reimbursementsOf(t.id).fold<int>(0, (a, x) => a + x.amount);
    return left < 0 ? 0 : left;
  }

  /// Nama yang pernah dipakai sebagai pengganti reimburse, terbaru di depan.
  List<String> get reimbursePayers => _m('reimbFrom', () {
    final out = <String, String>{};
    for (final t in allTxns) {
      final name = t.reimburseFrom;
      if (name != null) out.putIfAbsent(name.toLowerCase(), () => name);
    }
    return out.values.toList();
  });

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

  /// Semua nota buku ini, termasuk yang dihapus: nomor nota baru tidak boleh
  /// memakai ulang nomor nota yang sudah pernah dibuat.
  List<Invoice> invoicesEverOf(String bookId) => _m(
    'invEver:$bookId',
    () => _data[tInvoices]!.values
        .whereType<Invoice>()
        .where((i) => i.bookId == bookId)
        .toList(),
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

  /// Aturan otomatis, yang terbaru di atas.
  List<AutoRule> get autoRules => _m(
    'rules',
    () =>
        _live<AutoRule>(tRules).toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)),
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

  /// Barang dan properti yang dicatat, menurut nama.
  List<OwnedAsset> get assets => _m(
    'assets',
    () => _live<OwnedAsset>(tAssets).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
  );

  /// Isian SPT tahun [year]; yang belum pernah diisi masih kosong.
  TaxYear taxYear(int year) {
    final t = _data[tTaxYears]![TaxYear.idOf(year)] as TaxYear?;
    return t == null || t.deleted ? TaxYear(year: year) : t;
  }

  OwnedAsset? asset(String? id) => _data[tAssets]![id] as OwnedAsset?;

  /// Hari yang ditandai tidak belanja.
  Set<DateTime> get freeDays =>
      _m('freeDays', () => {for (final d in _live<FreeDay>(tFreeDays)) d.day});

  Future<void> setFreeDay(DateTime day, bool on) async {
    final old = byId(tFreeDays, FreeDay.idOf(day)) as FreeDay?;
    if (!on && (old == null || old.deleted)) return;
    await upsert((old ?? FreeDay(day: day))..deleted = !on);
  }

  /// Foto impian target [goalId], atau null.
  Uint8List? goalPhoto(String goalId) {
    final p = _data[tGoalPhotos]![goalId] as GoalPhoto?;
    return p == null || p.deleted ? null : p.photo;
  }

  Future<void> setGoalPhoto(String goalId, Uint8List? photo) async {
    final old = _data[tGoalPhotos]![goalId] as GoalPhoto?;
    if (photo == null && old == null) return;
    await upsert(
      (old ?? GoalPhoto(id: goalId))
        ..photo = photo
        ..deleted = photo == null,
    );
  }

  /// Profil pemilik catatan, atau null bila belum pernah diisi.
  UserProfile? get profile => _live<UserProfile>(tProfile).firstOrNull;
  Investment? investment(String? id) => _data[tInvestments]![id] as Investment?;
  Vehicle? vehicle(String? id) => _data[tVehicles]![id] as Vehicle?;
  Debt? debt(String? id) => _data[tDebts]![id] as Debt?;

  /// Transaksi pada buku yang dipilih (atau semua buku), terbaru di atas.
  /// Buku berkunci yang sudah dibuka dengan PIN sejak aplikasi terakhir
  /// terkunci. Tidak disimpan.
  final unlockedBooks = <String>{};

  /// Buku berkunci yang belum dibuka.
  Set<String> get hiddenBooks => {
    for (final b in books)
      if (b.locked && !unlockedBooks.contains(b.id)) b.id,
  };

  void unlockBook(String id) {
    if (unlockedBooks.add(id)) redraw();
  }

  /// Dipanggil saat aplikasi terkunci lagi.
  void lockBooks() {
    if (unlockedBooks.isEmpty) return;
    unlockedBooks.clear();
    redraw();
  }

  List<Txn> get txns {
    var sel = settings.selectedBookId;
    // Buku terpilih sudah dihapus (mis. dari perangkat lain): tampilkan semua.
    if (sel != null && book(sel)?.deleted != false) sel = null;
    final hidden = hiddenBooks;
    // Buku berkunci yang belum dibuka: tampil seperti Semua buku tanpa isinya.
    if (sel != null && !hidden.contains(sel)) return txnsOfBook(sel);
    if (hidden.isEmpty) return allTxns;
    return memo(
      'txns:hidden:${hidden.join(',')}',
      () => [
        for (final t in allTxns)
          if (!hidden.contains(t.bookId)) t,
      ],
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

  /// Dompet yang dipakai bila tidak ada petunjuk lain: yang ditandai utama,
  /// selain itu dompet pertama.
  Account? get mainAccount =>
      accounts.where((a) => a.main).firstOrNull ?? accounts.firstOrNull;

  /// Menjadikan [id] satu-satunya dompet utama; null = tidak ada yang ditandai.
  Future<void> setMainAccount(String? id) => upsertAll([
    for (final a in accounts)
      if (a.main != (a.id == id)) a..main = a.id == id,
  ]);

  Book? book(String? id) => _data[tBooks]![id] as Book?;
  Account? account(String? id) => _data[tAccounts]![id] as Account?;
  Category? category(String? id) => _data[tCategories]![id] as Category?;

  /// Kategori [id] yang belum dihapus.
  Category? liveCategory(String? id) {
    final c = category(id);
    return c == null || c.deleted ? null : c;
  }

  /// Isi terbaru dari [e]. Lembar yang terbuka bisa memegang baris lama, karena
  /// sinkron mengganti objeknya; menyimpan baris lama menimpa isi yang baru.
  T live<T extends Entity>(T e) {
    final now = _data[tableOf(e)]![e.id];
    return now is T && !now.deleted ? now : e;
  }

  Entity? byId(String table, String id) => _data[table]![id];
  Iterable<Entity> all(String table) =>
      _data[table]!.values.where((e) => !e.deleted);

  /// Saldo satu akun. Semua akun dihitung dalam sekali lewat lalu disimpan,
  /// jadi menambah dompet tidak membuat aplikasi makin lambat.
  int balanceOf(Account a) =>
      _m('balances', () => accountBalances(accounts, allTxns))[a.id] ??
      _m('bal:${a.id}', () => accountBalance(a, allTxns));

  /// Saldo akhir hari ini, tanpa catatan bertanggal nanti. Dipakai untuk
  /// kekayaan bersih, supaya sama dengan grafiknya.
  int balanceToday(Account a) {
    final n = DateTime.now();
    final tomorrow = DateTime(n.year, n.month, n.day + 1);
    // Terbaru di atas: tanpa catatan nanti, saldonya sama saja.
    if (allTxns.isEmpty || allTxns.first.occurredAt.isBefore(tomorrow)) {
      return balanceOf(a);
    }
    return _m(
          'balances:${ymd(n)}',
          () => accountBalances(
            accounts,
            allTxns.where((t) => t.occurredAt.isBefore(tomorrow)),
          ),
        )[a.id] ??
        0;
  }

  /// Seperti [allBetween], tanpa buku usaha: omzet dan modal dagang bukan
  /// belanja pribadi, sama seperti di Beranda. Bila semua bukunya buku usaha,
  /// semuanya dihitung supaya anggarannya tidak kosong.
  List<Txn> _personalBetween(DateTime from, DateTime to) {
    final list = allBetween(from, to);
    final live = books.where((b) => !b.deleted).toList();
    if (live.every((b) => b.business)) return list;
    final biz = {
      for (final b in live)
        if (b.business) b.id,
    };
    if (biz.isEmpty) return list;
    return [
      for (final t in list)
        if (!biz.contains(t.bookId)) t,
    ];
  }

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
        // Anggaran buku bersama menghitung belanja semua anggotanya.
        b.bookId == null
            ? _personalBetween(prev.start, cur.end)
            : _between(
                txnsOfBook(b.bookId!),
                'book:${b.bookId}',
                prev.start,
                cur.end,
              ),
        now,
        monthStart: s.monthStart,
        weekStart: s.weekStart,
        parents: parentMap,
        since: allTxns.lastOrNull?.occurredAt,
      );
    },
  );

  // ---------- perubahan lokal
  /// Menandai [e] baru saja diubah. Waktunya selalu maju dari versi yang sudah
  /// ada: bila jam perangkat ini tertinggal dari perangkat lain, ubahan di sini
  /// tetap dianggap lebih baru daripada versi yang diubahnya.
  void _stamp(Entity e, DateTime now) {
    var at = now;
    for (final prev in [e.updatedAt, _data[tableOf(e)]![e.id]?.updatedAt]) {
      if (prev != null && !at.isAfter(prev)) {
        at = prev.add(const Duration(milliseconds: 1));
      }
    }
    e.updatedAt = at;
  }

  /// [touch] = false mempertahankan updatedAt (untuk data yang dibuat otomatis).
  Future<void> upsert(Entity e, {bool notify = true, bool touch = true}) async {
    if (touch) _stamp(e, DateTime.now().toUtc());
    e.dirty = true;
    await _put(tableOf(e), e);
    if (notify) _changed();
  }

  Future<void> upsertAll(Iterable<Entity> list, {bool touch = true}) async {
    final all = list.toList();
    final now = DateTime.now().toUtc();
    for (final e in all) {
      if (touch) _stamp(e, now);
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
    if (table == tTxns) _shadowPack(e.id);
    _invalidateFor([(table, e)]);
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
      if (table == tTxns) _shadowPack(e.id);
    }
    _invalidateFor(list);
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
  Future<void> markClean(String table, Map<String, DateTime> sent) =>
      markCleanAll({table: sent});

  /// Seperti [markClean] untuk beberapa tabel sekaligus.
  Future<void> markCleanAll(Map<String, Map<String, DateTime>> sent) async {
    final done = <(String, Entity)>[];
    for (final MapEntry(key: table, value: rows) in sent.entries) {
      for (final MapEntry(key: id, value: at) in rows.entries) {
        final e = _data[table]![id];
        if (e == null || e.updatedAt != at) continue;
        e.dirty = false;
        done.add((table, e));
      }
    }
    await _putAll(done);
  }

  /// Banyaknya data yang belum terkirim ke server.
  int get pending => [
    for (final t in dataTables) _data[t]!.values.where((e) => e.dirty).length,
  ].reduce((a, b) => a + b);

  /// Menerapkan baris dari perangkat lain (menang yang paling baru).
  Future<bool> applyRemote(String table, Json j) =>
      applyRemoteAll([(table, j)]);

  /// Menandai semua data belum terkirim, dan menyimpannya: pengiriman ulang
  /// yang terputus (aplikasi ditutup) harus dilanjutkan saat dibuka lagi.
  Future<void> markAllDirty() async {
    final list = <(String, Entity)>[];
    for (final t in dataTables) {
      for (final e in _data[t]!.values) {
        if (e.dirty) continue;
        e.dirty = true;
        list.add((t, e));
      }
    }
    await _putAll(list);
  }

  /// Rujukan foto struk hanya berlaku di perangkatnya sendiri, jadi milik
  /// perangkat ini yang dipertahankan. Bila foto ikut sinkron, foto yang sudah
  /// diganti atau dilepas di perangkat lain juga dilepas di sini.
  void _keepAttachment(Entity remote, Entity? local) {
    if (remote is! Txn) return;
    // Diubah di perangkat lain sebelum tahu catatannya sudah dibagikan:
    // penandanya dibawa, supaya hapusnya sampai ke anggota lain.
    if (local is Txn) remote.sharedAs ??= local.sharedAs;
    final mine = local is Txn ? local.attachment : null;
    final name = remote.extra['foto'];
    final changed =
        settings.syncPhotos &&
        name is String &&
        local is Txn &&
        name != (local.extra['foto'] ?? '');
    mine == null || changed
        ? remote.extra.remove('attachment')
        : remote.extra['attachment'] = mine;
  }

  /// Foto [t] sudah diambil dari server ke [ref]. Catatannya sendiri tidak
  /// berubah.
  Future<void> keepPhoto(Txn t, String ref) async {
    await _putAll([(tTxns, t..extra['attachment'] = ref)]);
    notifyListeners();
  }

  /// Melupakan rujukan foto struk di [list] tanpa menganggap catatannya diubah:
  /// rujukan foto tidak pernah ikut tersinkron.
  Future<void> dropAttachments(List<Txn> list) =>
      _putAll([for (final t in list) (tTxns, t..extra.remove('attachment'))]);

  /// Naik setiap kali baris dari perangkat lain masuk.
  int remoteRev = 0;

  /// Menerapkan banyak baris sekaligus. Hasilnya true bila ada yang berubah.
  Future<bool> applyRemoteAll(List<(String, Json)> rows) async {
    final win = <String, (String, Entity)>{};
    final resend = <(String, Entity)>[];
    for (final (table, j) in rows) {
      final remote = entityFromJson(table, j);
      final key = '$table/${remote.id}';
      final local = win[key]?.$2 ?? _data[table]![remote.id];
      if (local != null && !remote.updatedAt.isAfter(local.updatedAt)) {
        // Server memegang versi yang lebih lama (tertimpa perangkat lain yang
        // mengirim bersamaan): kirim ulang supaya semua perangkat sama.
        if (local.updatedAt.isAfter(remote.updatedAt) &&
            !local.dirty &&
            !win.containsKey(key)) {
          local.dirty = true;
          resend.add((table, local));
        }
        continue;
      }
      remote.dirty = false;
      _keepAttachment(remote, _data[table]![remote.id]);
      win[key] = (table, remote);
    }
    await _putAll([...resend, ...win.values]);
    if (win.isNotEmpty) remoteRev++;
    return win.isNotEmpty;
  }

  /// Mengganti seluruh isi dengan [rows] dalam satu transaksi (perangkat baru
  /// yang masih berisi data bawaan). Kalau terputus, isi lama tetap utuh.
  Future<void> replaceAll(List<(String, Json)> rows) async {
    final next = <String, (String, Entity)>{};
    for (final (table, j) in rows) {
      final e = entityFromJson(table, j)..dirty = false;
      final have = next['$table/${e.id}']?.$2;
      if (have != null && !e.updatedAt.isAfter(have.updatedAt)) continue;
      _keepAttachment(e, null);
      next['$table/${e.id}'] = (table, e);
    }
    // Profil yang sudah diisi di sini tidak hilang bila akunnya belum punya.
    if (profile case final p? when !next.containsKey('$tProfile/${p.id}')) {
      next['$tProfile/${p.id}'] = (tProfile, p..dirty = true);
    }
    for (final t in dataTables) {
      _data[t]!.clear();
    }
    _forgetPacks();
    for (final (table, e) in next.values) {
      _data[table]![e.id] = e;
    }
    _invalidate();
    final db = _db;
    if (db == null) return;
    final out = [
      for (final (table, e) in next.values) (table, e.id, e.toJson()),
    ];
    await db.transaction((tx) async {
      await _packs.delete(tx);
      for (final t in dataTables) {
        await stringMapStoreFactory.store(t).delete(tx);
      }
      for (final (table, id, json) in out) {
        await stringMapStoreFactory.store(table).record(id).put(tx, json);
      }
    });
  }

  /// Dua perangkat bisa masing-masing menghapus buku yang berbeda sampai tidak
  /// ada yang tersisa. Aplikasi butuh minimal satu, jadi yang terakhir dihapus
  /// dikembalikan (pilihannya sama di semua perangkat).
  Future<void> ensureBook() async {
    if (books.isNotEmpty || _data[tBooks]!.isEmpty) return;
    final last = _data[tBooks]!.values.reduce((a, b) {
      final c = a.updatedAt.compareTo(b.updatedAt);
      return c > 0 || (c == 0 && a.id.compareTo(b.id) > 0) ? a : b;
    });
    await upsert(last..deleted = false);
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
              // Isi paketnya akan muncul lagi; tunggu dirapikan [packOld].
              !_packed.containsKey(e.id) &&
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
      challenges.isEmpty &&
      _data[tContacts]!.isEmpty &&
      _data[tInvoices]!.isEmpty &&
      _data[tProducts]!.isEmpty &&
      _data[tInvestments]!.isEmpty &&
      _data[tWishes]!.isEmpty &&
      _data[tArisans]!.isEmpty &&
      _data[tShopLists]!.isEmpty &&
      _data[tEvents]!.isEmpty &&
      _data[tKas]!.isEmpty &&
      _data[tFreeDays]!.isEmpty &&
      _data[tAssets]!.isEmpty &&
      _data[tTaxYears]!.isEmpty &&
      _data[tRules]!.isEmpty &&
      _data[tSalaries]!.isEmpty;

  /// Ada isian pengguna yang layak dicadangkan. Lebih ketat dari [isPristine]:
  /// dompet, saldo, anggaran, dan tagihan yang diisi sendiri ikut dihitung.
  /// Perangkat seperti ini tidak boleh ditimpa saat sinkron pertama atau saat
  /// memulihkan cadangan, walaupun belum ada catatan transaksi.
  bool get worthBackup => !isPristine || hasOwnSetup;

  /// Dompet, anggaran, atau tagihan buatan pengguna sendiri.
  bool get hasOwnSetup =>
      budgets.any((b) => b.extra['sample'] != true) ||
      recurring.any((x) => x.extra['sample'] != true) ||
      accounts.any(
        (a) =>
            a.extra['own_balance'] == true ||
            (a.extra['sample'] != true && !seedAccountNames.contains(a.name)),
      );

  /// Menghapus semua data lokal.
  Future<void> clearAll({bool notify = true}) async {
    final db = _db;
    for (final t in dataTables) {
      _data[t]!.clear();
      if (db != null) await stringMapStoreFactory.store(t).drop(db);
    }
    if (db != null) await _packs.drop(db);
    _forgetPacks();
    _invalidate();
    if (notify) notifyListeners();
  }

  /// Menghapus semua catatan di perangkat ini lalu mengisi ulang data bawaan.
  /// Pengaturan tampilan dan PIN dipertahankan; data sinkron di server tidak
  /// tersentuh (penghapusan lokal tidak dikirim sebagai perubahan).
  Future<void> wipeLocal() async {
    // Layar baru digambar ulang setelah data bawaan terisi: di antaranya tidak
    // ada buku sama sekali.
    await clearAll(notify: false);
    settings
      ..selectedBookId = null
      ..lastBackup = null;
    userExtras.forEach(settings.extra.remove);
    errors = [];
    await saveErrors();
    await seedDefaults(this);
    await saveSettings();
  }

  /// Isi [Settings.extra] yang merupakan data pengguna atau status sinkron,
  /// bukan pengaturan tampilan. Ikut terhapus oleh [wipeLocal].
  static const userExtras = [
    'vault_key',
    'vault_salt',
    'sync_cursor',
    'sync_cursor_at',
    'sync_tidy',
    'backup_error',
    'sync_tables',
    'sync_skipped',
    'sync_fresh',
    'sync_clean',
    'sync_used',
    'sync_photos',
    'share_cur',
    'photo_day',
    'photo_reset',
    'tg_linked',
    'pos_held',
    'pos_account',
    'pos_float',
    'salary_split',
    'wealth_adults',
    'wealth_people',
    'profile',
    'badges',
    'wonChallenges',
    'notif_shown',
    'budget_shown',
    'snoozed',
    'level_hidden',
    'bank_on',
    'bank_inbox',
    'bank_wallet',
    'bank_auto',
    'bank_done',
    'subs_ignored',
    'txn_draft',
    'bankAccounts',
    // Sambungan ke layanan luar: pemakai berikutnya tidak boleh mewarisinya.
    'gd_refresh',
    'gd_email',
    'gd_folder',
    'gd_photos',
    'gd_error',
    'gd_last',
    'ai_provider',
    'ai_key',
  ];

  // ---------- catatan galat (lihat platform/error_log.dart)
  List<Json> errors = [];

  /// Disimpan tanpa memberi tahu layar: galat saat menggambar tidak boleh
  /// memicu gambar ulang yang menghasilkan galat berikutnya.
  Future<void> saveErrors() async {
    final db = _db;
    if (db != null) await _settingsStore.record('errors').put(db, errors);
  }

  /// Menggambar ulang layar tanpa mengubah data, mis. setelah warna
  /// wallpaper terbaca.
  void redraw() {
    _invalidateUi();
    notifyListeners();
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
        created.addAll(
          due.where(
            (t) =>
                _data[tTxns]![t.id] == null &&
                // Salah satu dompetnya sudah dihapus: memindahkan ke tempat yang
                // tidak ada berarti uangnya hilang.
                (t.kind != TxKind.transfer ||
                    (account(t.accountId)?.deleted == false &&
                        account(t.toAccountId)?.deleted == false)),
          ),
        );
        // Memajukan tanggal bukan ubahan pengguna. Tanpa waktu ubah baru, aturan
        // yang sementara itu diubah atau dihapus di perangkat lain tetap menang.
        upsert(r, notify: false, touch: false);
      }
    }
    for (final t in created) {
      // Buku atau dompet aturannya bisa sudah dihapus di perangkat lain:
      // catatannya tidak boleh ikut hilang dari layar.
      if (book(t.bookId)?.deleted != false) t.bookId = defaultBookId;
      if (account(t.accountId)?.deleted != false) t.accountId = null;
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
        // Yang jenisnya sudah diganti bukan pembayaran nota ini lagi.
        .where(
          (t) =>
              t.invoiceId == inv.id &&
              t.kind ==
                  (inv.kind == InvoiceKind.sale
                      ? TxKind.income
                      : TxKind.expense),
        )
        .fold(0, (a, t) => a + t.amount);
    if (paid == inv.paid) return;
    inv.paid = paid;
    await upsert(inv);
  }

  /// Memulihkan cadangan. Bila perangkat masih berisi data bawaan/contoh saja,
  /// data itu dibersihkan dulu supaya tidak tercampur (akun ganda, saldo contoh).
  /// [drop]: baris yang ditambahkan pemulihan sebelumnya, dihapus lagi saat
  /// pemulihan itu dibatalkan.
  Future<int> restoreBackup(
    List<Entity> list, {
    Iterable<(String, String)> drop = const [],
  }) async {
    // Disimpan sekaligus, supaya tidak ada keadaan setengah jadi (data bawaan
    // sudah hilang, cadangan belum masuk) bila aplikasi tertutup di tengah.
    final ids = {for (final e in list) '${tableOf(e)}/${e.id}'};
    final old = <Entity>[
      if (list.whereType<Book>().any((b) => !b.deleted) && !worthBackup)
        for (final t in dataTables)
          // Profil bukan data bawaan: tetap ada bila cadangannya tidak memuatnya.
          if (t != tProfile)
            for (final e in all(t).toList())
              if (!ids.contains('$t/${e.id}')) e..deleted = true,
      for (final (t, id) in drop)
        if (!ids.contains('$t/$id'))
          if (_data[t]?[id] case final e? when !e.deleted) e..deleted = true,
    ];
    // Status berbagi tidak ada di berkas cadangan: yang di perangkat ini tetap.
    for (final b in list.whereType<Book>()) {
      b.share = book(b.id)?.share;
    }
    await upsertAll([...old, ...list]);
    await ensureBook();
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

  Txn? txn(String id) => _data[tTxns]![id] as Txn?;

  bool get hasSamples => allTxns.any((t) => t.extra['sample'] == true);
}
