// Buku bersama: bentuk catatan yang dibagikan, kode undangan, dan layarnya.
// Jalur server diuji di test/integration/sync_integration_test.dart.
import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/txn_links.dart';
import 'package:catatku/domain/family.dart';
import 'package:catatku/platform/backup.dart';
import 'package:catatku/platform/shared_book.dart';
import 'package:catatku/platform/sync_core.dart';
import 'package:catatku/ui/sheets/shared_sheet.dart';
import 'package:catatku/ui/sheets/txn_detail.dart';
import 'package:catatku/ui/widgets/txn_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestClient;

const _id = '6f1c2d8e-1b7a-4c0e-9f51-0a8f2b7c9d10';
final _key = 'A' * 43 + '=';

Future<Repository> _repo({bool shared = true}) async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  r.settings.onboarded = true;
  await r.removeSamples();
  await r.upsert(
    Book(id: 'rumah', name: 'Rumah tangga', icon: 'home')
      ..share = shared
          ? BookShare(id: _id, key: _key, name: 'Ani', owner: true)
          : null,
  );
  return r;
}

Json _json(int amount, {String id = 'x1', String cat = 'Makanan'}) => {
  'id': id,
  'kind': 'expense',
  'amount': amount,
  'at': DateTime.now().toUtc().toIso8601String(),
  'memo': 'Belanja pasar',
  'by': 'Budi',
  'cat': cat,
};

Future<Txn> _foreign(Repository r, int amount, {String id = 'x1'}) async {
  final t = foreignTxn(r, r.book('rumah')!, 'budi', _json(amount, id: id));
  await r.putForeign([t]);
  return t;
}

class _Fake extends SharedBooks {
  _Fake(Repository r) : super(SyncCore(r, PostgrestClient('http://x')), 'ani');
  final removed = <String>[];
  @override
  Future<List<SharedMember>> members(Book book) async => [
    (userId: 'ani', name: 'Ani', owner: true, me: true),
    if (!removed.contains('budi'))
      (userId: 'budi', name: 'Budi', owner: false, me: false),
  ];
  @override
  Future<String> invite(Book book) async =>
      SharedInvite(_id, _key, 'token', book.name).code;
  @override
  Future<void> removeMember(Book book, String userId) async =>
      removed.add(userId);
}

Future<void> _pump(WidgetTester t, Repository r, Widget child) async {
  t.view.physicalSize = const Size(420, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    AppScope(
      repo: r,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: Column(children: [Flexible(child: child)]),
        ),
      ),
    ),
  );
  await _settle(t);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));
  tearDown(() => SharedBooks.debugInstance = null);

  test('kode undangan terbaca walau tersalin bersama pesannya', () {
    final code = SharedInvite(_id, _key, 'abc_-=', 'Rumah 🏡').code;
    final i = SharedInvite.parse('Ikut yuk:\n\n$code\nterima kasih')!;
    expect(
      (i.bookId, i.key, i.token, i.title),
      (_id, _key, 'abc_-=', 'Rumah 🏡'),
    );
    expect(SharedInvite.parse(code.substring(0, code.length - 9)), isNull);
    expect(SharedInvite.parse('halo'), isNull);
  });

  test('yang dibagikan tanpa dompet, dan urusan pribadi tidak ikut', () async {
    final r = await _repo();
    final b = r.book('rumah')!;
    Txn n(TxKind kind, {String book = 'rumah'}) => Txn(
      id: newId(),
      bookId: book,
      kind: kind,
      amount: 5000,
      accountId: r.accounts.first.id,
      occurredAt: DateTime.now(),
    );
    expect(sharable(n(TxKind.expense), b), isTrue);
    expect(sharable(n(TxKind.transfer), b), isFalse);
    expect(sharable(n(TxKind.expense, book: 'lain'), b), isFalse);
    final j = sharedJson(r, n(TxKind.expense), 'Ani');
    expect('$j', isNot(contains(r.accounts.first.id)));
  });

  test('catatan anggota lain tidak mengubah uang sendiri', () async {
    final r = await _repo();
    final before = [for (final a in r.accounts) r.balanceOf(a)];
    final t = await _foreign(r, 80000);
    expect(r.category(t.categoryId)?.name, 'Makanan');
    expect(r.allTxns, isEmpty);
    expect([for (final a in r.accounts) r.balanceOf(a)], before);
    expect(r.txnsOfBook('rumah').single.byName, 'Budi');
    expect(spentByPerson(r.txnsOfBook('rumah')), [('Budi', 80000)]);
    expect(trashedTxns(r), isEmpty);
    // Semua buku: tidak ikut. Bukunya dipilih: ikut.
    expect(r.txns, isEmpty);
    r.settings.selectedBookId = 'rumah';
    await r.saveSettings();
    expect(r.txns, hasLength(1));

    await purgeForeign(r, 'rumah');
    expect(r.foreignTxns, isEmpty);
  });

  test('anggaran buku bersama menghitung belanja semua anggota', () async {
    final r = await _repo();
    final b = Budget(id: 'b', name: 'Dapur', limit: 100000, bookId: 'rumah');
    await r.upsert(b);
    await _foreign(r, 30000);
    expect(r.usageOf(b, DateTime.now()).spent, 30000);
  });

  test('isi yang tidak masuk akal ditolak', () async {
    final r = await _repo();
    final b = r.book('rumah')!;
    for (final j in [
      _json(0),
      _json(-5),
      _json(5)..['kind'] = 'transfer',
      _json(5)..remove('at'),
    ]) {
      expect(() => foreignTxn(r, b, 'budi', j), throwsA(anything));
    }
    // Id yang sama dari pembuat lain tidak menimpa catatan sendiri.
    expect(foreignTxn(r, b, 'budi', _json(5)).id, isNot('x1'));
  });

  test(
    'kunci buku tidak ikut cadangan, dan pemulihan tidak memutusnya',
    () async {
      final r = await _repo();
      final file = exportJson(r);
      expect(file, isNot(contains(_key)));
      await r.restoreBackup(parseBackup(file));
      expect(r.book('rumah')!.share?.key, _key);
    },
  );

  testWidgets('anggota, undangan, dan mengeluarkan anggota', (t) async {
    final r = (await t.runAsync(_repo))!;
    await t.runAsync(() => _foreign(r, 80000));
    final fake = _Fake(r);
    SharedBooks.debugInstance = fake;
    await _pump(t, r, const SharedBookSheet('rumah'));
    expect(t.takeException(), isNull);
    expect(find.text('Budi'), findsNWidgets(2));
    await t.tap(find.text('Undang anggota'));
    await _settle(t);
    expect(find.textContaining('CTK1.'), findsOneWidget);
    await t.tap(find.text('Keluarkan'));
    await _settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Keluarkan'));
    await _settle(t);
    expect(fake.removed, ['budi']);
    expect(find.text('Budi'), findsOneWidget);
  });

  testWidgets('tanpa sinkron diarahkan ke Sinkronisasi', (t) async {
    final r = (await t.runAsync(() => _repo(shared: false)))!;
    await _pump(t, r, const SharedBooksSheet());
    expect(find.text('Buka Sinkronisasi'), findsOneWidget);
  });

  testWidgets('catatan anggota lain hanya bisa dilihat', (t) async {
    final r = (await t.runAsync(_repo))!;
    final x = (await t.runAsync(() => _foreign(r, 80000)))!;
    await _pump(
      t,
      r,
      Column(
        children: [
          SwipeTxn(x, child: TxnTile(x)),
          Expanded(child: TxnDetail(id: x.id)),
        ],
      ),
    );
    expect(t.takeException(), isNull);
    expect(find.textContaining('oleh Budi'), findsOneWidget);
    expect(find.text('Dicatat oleh'), findsOneWidget);
    expect(find.text('Ubah'), findsNothing);
    expect(find.text('Hapus'), findsNothing);
    expect(find.byType(Dismissible), findsNothing);
  });
}
