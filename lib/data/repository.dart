import 'dart:async';

import 'package:material_ui/material_ui.dart' show ChangeNotifier;
import 'package:sembast/sembast.dart';
import 'package:uuid/uuid.dart';

import '../domain/calc.dart';
import 'models.dart';
import 'seed.dart';

const tBooks = 'books', tAccounts = 'accounts', tCategories = 'categories', tTxns = 'transactions', tBudgets = 'budgets', tRecurring = 'recurring_rules';

/// Urutan tabel mengikuti foreign key (dipakai saat sinkron).
const syncTables = [tBooks, tAccounts, tCategories, tRecurring, tTxns, tBudgets];

Entity entityFromJson(String table, Json j) => switch (table) {
      tBooks => Book.fromJson(j),
      tAccounts => Account.fromJson(j),
      tCategories => Category.fromJson(j),
      tTxns => Txn.fromJson(j),
      tBudgets => Budget.fromJson(j),
      tRecurring => RecurringRule.fromJson(j),
      _ => throw ArgumentError(table),
    };

String tableOf(Entity e) => switch (e) {
      Book() => tBooks,
      Account() => tAccounts,
      Category() => tCategories,
      Txn() => tTxns,
      Budget() => tBudgets,
      RecurringRule() => tRecurring,
      _ => throw ArgumentError(e.runtimeType.toString()),
    };

const _uuid = Uuid();
String newId() => _uuid.v4();

/// Sumber data tunggal aplikasi: data di memori + tersimpan di sembast (offline-first).
class Repository extends ChangeNotifier {
  Repository(this._db);

  final Database? _db; // null = hanya memori (dipakai di tes)
  final Map<String, Map<String, Entity>> _data = {for (final t in syncTables) t: {}};
  Settings settings = Settings();
  final _settingsStore = StoreRef<String, Object?>('meta');

  /// Dipanggil setiap ada perubahan lokal (dipakai SyncService untuk mendorong data).
  void Function()? onLocalChange;

  static Future<Repository> open(Future<Database> Function() opener) async {
    final repo = Repository(await opener());
    await repo._load();
    return repo;
  }

  Future<void> _load() async {
    final db = _db!;
    for (final t in syncTables) {
      final recs = await stringMapStoreFactory.store(t).find(db);
      for (final r in recs) {
        _data[t]![r.key] = entityFromJson(t, Map<String, dynamic>.from(r.value));
      }
    }
    settings = Settings.fromJson((await _settingsStore.record('settings').get(db)) as Json?);
    if (_data[tBooks]!.isEmpty) {
      await seedDefaults(this, withSamples: true);
    }
    runRecurring();
  }

  // ---------- akses (hasil di-cache sampai ada perubahan, supaya build tetap ringan)
  final Map<String, Object> _memo = {};
  T _m<T extends Object>(String k, T Function() f) => _memo.putIfAbsent(k, f) as T;
  void _invalidate() => _memo.clear();

  Iterable<T> _live<T extends Entity>(String t) => _data[t]!.values.where((e) => !e.deleted).cast<T>();
  List<Book> get books => _m('books', () => _live<Book>(tBooks).toList()..sort((a, b) => a.sort.compareTo(b.sort)));
  List<Book> get activeBooks => _m('activeBooks', () => books.where((b) => !b.archived).toList());
  List<Account> get accounts => _m('accounts', () => _live<Account>(tAccounts).toList()..sort((a, b) => a.sort.compareTo(b.sort)));
  List<Category> get categories => _m('categories', () => _live<Category>(tCategories).toList()..sort((a, b) => a.sort.compareTo(b.sort)));
  List<Category> categoriesOf(TxKind k) => _m('cat:${k.name}', () => categories.where((c) => c.kind == k).toList());
  List<Txn> get allTxns => _m('allTxns', () => _live<Txn>(tTxns).toList()..sort((a, b) => b.occurredAt.compareTo(a.occurredAt)));
  List<Budget> get budgets => _m('budgets', () => _live<Budget>(tBudgets).toList());
  List<RecurringRule> get recurring => _m('recurring', () => _live<RecurringRule>(tRecurring).toList());

  /// Transaksi pada buku yang dipilih (atau semua buku), terbaru di atas.
  List<Txn> get txns {
    final sel = settings.selectedBookId;
    return _m('txns:$sel', () => allTxns.where((t) => sel == null || t.bookId == sel).toList());
  }

  Book? book(String? id) => _data[tBooks]![id] as Book?;
  Account? account(String? id) => _data[tAccounts]![id] as Account?;
  Category? category(String? id) => _data[tCategories]![id] as Category?;
  Entity? byId(String table, String id) => _data[table]![id];
  Iterable<Entity> dirtyOf(String table) => _data[table]!.values.where((e) => e.dirty);
  bool get hasDirty => syncTables.any((t) => dirtyOf(t).isNotEmpty);

  int balanceOf(Account a) => _m('bal:${a.id}', () => accountBalance(a, allTxns));

  // ---------- perubahan lokal
  Future<void> upsert(Entity e, {bool notify = true}) async {
    e.updatedAt = DateTime.now().toUtc();
    e.dirty = true;
    await _put(tableOf(e), e);
    if (notify) _changed();
  }

  Future<void> upsertAll(Iterable<Entity> list) async {
    for (final e in list) {
      await upsert(e, notify: false);
    }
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
    if (db != null) await stringMapStoreFactory.store(table).record(e.id).put(db, e.toJson());
  }

  void _changed() {
    notifyListeners();
    onLocalChange?.call();
  }

  Future<void> saveSettings() async {
    _invalidate();
    final db = _db;
    if (db != null) await _settingsStore.record('settings').put(db, settings.toJson());
    notifyListeners();
  }

  // ---------- dipakai sinkronisasi
  /// Terapkan baris dari server. Mengembalikan true bila data lokal berubah.
  Future<bool> applyRemote(String table, Json row) async {
    final remoteAt = DateTime.parse(row['updated_at']).toUtc();
    final local = _data[table]![row['id']];
    if (!shouldAcceptRemote(local, remoteAt)) return false;
    final e = entityFromJson(table, {...row, 'dirty': false});
    await _put(table, e);
    return true;
  }

  Future<void> markClean(String table, String id, DateTime serverUpdatedAt, DateTime sentUpdatedAt) async {
    final e = _data[table]![id];
    if (e == null) return;
    // Jika diubah lagi selama pengiriman, biarkan tetap dirty.
    if (e.updatedAt.isAfter(sentUpdatedAt)) return;
    e.dirty = false;
    e.updatedAt = serverUpdatedAt;
    await _put(table, e);
  }

  void notifyRemote() => notifyListeners();

  /// Hapus seluruh data lokal (mis. sebelum menarik data akun dari server).
  Future<void> clearAll() async {
    for (final t in syncTables) {
      _data[t]!.clear();
      _invalidate();
      final db = _db;
      if (db != null) await stringMapStoreFactory.store(t).delete(db);
    }
    settings.lastPull = {};
    settings.selectedBookId = null;
    await saveSettings();
  }

  /// Hanya berisi data bawaan/contoh, belum ada catatan buatan pengguna.
  bool get isPristine => allTxns.every((t) => t.extra['sample'] == true);

  // ---------- fitur
  int runRecurring() {
    final created = <Txn>[];
    for (final r in recurring) {
      final before = r.nextDate;
      final due = dueRecurring(r, DateTime.now(), newId);
      if (due.isNotEmpty || r.nextDate != before) {
        created.addAll(due);
        upsert(r, notify: false);
      }
    }
    if (created.isNotEmpty) upsertAll(created);
    return created.length;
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
    for (final r in recurring.where((r) => r.extra['sample'] == true)) {
      r.deleted = true;
      list.add(r);
    }
    for (final a in accounts) {
      if (a.initialBalance != 0) {
        a.initialBalance = 0;
        list.add(a);
      }
    }
    await upsertAll(list);
  }

  bool get hasSamples => allTxns.any((t) => t.extra['sample'] == true);
}
