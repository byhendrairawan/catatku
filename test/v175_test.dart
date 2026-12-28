// Fitur v1.75: gaji dicicil, kantong di dalam dompet, nomor rekening, kategori
// baru, dan penyimpanan ringkas untuk catatan bertahun-tahun.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/core/icons.dart';
import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/txn_pack.dart';
import 'package:catatku/domain/habits.dart';
import 'package:catatku/domain/note_query.dart';
import 'package:catatku/domain/pocket.dart';
import 'package:catatku/domain/salary.dart';
import 'package:catatku/domain/spoken.dart';
import 'package:catatku/ui/screens/accounts_screen.dart';
import 'package:catatku/ui/sheets/managers.dart';
import 'package:catatku/ui/sheets/pocket_sheet.dart';
import 'package:catatku/ui/sheets/salary_pay_sheet.dart';
import 'package:catatku/ui/sheets/txn_editor.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

Future<Repository> _open(DatabaseFactory f) =>
    Repository.open(() => f.openDatabase('t.db'));

Future<void> _close(DatabaseFactory f) async =>
    (await f.openDatabase('t.db')).close();

Future<Repository> _repo([DatabaseFactory? f]) async {
  final r = await _open(f ?? newDatabaseFactoryMemory());
  r.settings.onboarded = true;
  await r.removeSamples();
  for (final a in r.accounts.toList()) {
    await r.remove(a);
  }
  await r.upsertAll([
    Account(
      id: 'jago',
      name: 'Bank Jago',
      initialBalance: 1000000,
      extra: {'main': true, 'kind': 'bank'},
    ),
    Account(id: 'gopay', name: 'GoPay', extra: {'kind': 'ewallet'}),
    Account(id: 'tunai', name: 'Tunai'),
  ]);
  return r;
}

Salary _gaji() => Salary(
  id: 'g1',
  name: 'Gaji Desember 2026',
  amount: 2000000,
  payer: 'Toko Maju',
  parts: [
    SalaryPart(800000, date: DateTime(2026, 12, 1)),
    SalaryPart(800000, date: DateTime(2026, 12, 15)),
    SalaryPart(400000, date: DateTime(2027, 1, 5)),
  ],
);

Txn _txn(
  Repository r,
  String id,
  int amount, {
  TxKind kind = TxKind.expense,
  String acc = 'jago',
  String? to,
  DateTime? at,
}) => Txn(
  id: id,
  bookId: r.defaultBookId,
  kind: kind,
  amount: amount,
  accountId: acc,
  toAccountId: to,
  occurredAt: at ?? DateTime.now(),
  memo: 'Catatan $id',
);

final _shot = GlobalKey();

Future<void> _pump(
  WidgetTester t,
  Repository r,
  Widget child, {
  double width = 400,
  double height = 900,
  double text = 1,
  Brightness brightness = Brightness.light,
  bool amoled = false,
}) async {
  t.view.physicalSize = Size(width, height) * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    AppScope(
      key: UniqueKey(),
      repo: r,
      child: RepaintBoundary(
        key: _shot,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(brightness, amoled: amoled),
          builder: (c, w) => MediaQuery(
            data: MediaQuery.of(c)
                .copyWith(textScaler: TextScaler.linear(text)),
            child: w!,
          ),
          home: Scaffold(body: SafeArea(child: child)),
        ),
      ),
    ),
  );
  await _settle(t);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _save(WidgetTester t, String name) async {
  final dir = Platform.environment['SHOTS'];
  if (dir == null) return;
  await t.runAsync(() async {
    final b =
        _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await b.toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    for (final (family, files) in [
      (
        'PlusJakartaSans',
        [for (var w = 400; w <= 800; w += 100) 'PlusJakartaSans-$w'],
      ),
      ('PhosphorRegular', ['PhosphorRegular']),
      ('PhosphorBold', ['PhosphorBold']),
      ('PhosphorFill', ['PhosphorFill']),
    ]) {
      final loader = FontLoader(family);
      for (final f in files) {
        final bytes = File('assets/fonts/$f.ttf').readAsBytesSync();
        loader.addFont(Future.value(bytes.buffer.asByteData()));
      }
      await loader.load();
    }
  });

  group('gaji dicicil', () {
    test('2 juta dibayar 800, 800, 400', () async {
      final r = await _repo();
      final s = _gaji();
      await r.upsert(s);
      var st = salaryStateOf(r, s);
      expect((st.paid, st.left, st.percent), (0, 2000000, 0));

      final a = await receiveSalary(r, s, 800000, accountId: 'jago');
      st = salaryStateOf(r, s);
      expect((st.paid, st.left, st.percent), (800000, 1200000, 40));
      expect(st.next!.n, 2);
      expect(r.category(a.categoryId)!.name, 'Gaji');
      expect(r.balanceOf(r.account('jago')!), 1800000);

      final b = await receiveSalary(r, s, 800000, accountId: 'jago');
      expect(b.id, isNot(a.id));
      await receiveSalary(r, s, 400000, accountId: 'jago');
      st = salaryStateOf(r, s);
      expect((st.paid, st.left, st.done), (2000000, 0, true));

      // Cicilan yang dihapus dari Riwayat kembali menjadi sisa.
      await r.remove(b);
      expect(salaryStateOf(r, s).left, 800000);
      // Dicatat lagi: tidak hilang karena memakai id yang sama.
      await receiveSalary(r, s, 800000, accountId: 'jago');
      expect(salaryStateOf(r, s).done, isTrue);

      // Gajinya dihapus, uangnya tetap tercatat.
      await removeSalary(r, s);
      expect(r.salaries, isEmpty);
      expect(r.balanceOf(r.account('jago')!), 3000000);
    });

    test('dibayar tidak sesuai rencana', () {
      final s = _gaji();
      Txn pay(int v) => Txn(
        id: newId(),
        bookId: 'b',
        kind: TxKind.income,
        amount: v,
        occurredAt: DateTime(2026, 12),
      );
      final st = salaryState(s, [pay(1000000)]);
      expect([for (final x in st.steps) x.left], [0, 600000, 400000]);
      final more = salaryState(s, [pay(2100000)]);
      expect((more.left, more.over, more.percent), (0, 100000, 100));
      expect(salaryState(s, [pay(1999999)]).percent, 99);
    });

    test('perkiraan saldo hanya menghitung yang akan datang', () async {
      final r = await _repo();
      await r.upsert(_gaji());
      final now = DateTime(2026, 12, 10);
      final e = salaryEvents(r, now, DateTime(2027, 1, 31));
      expect([for (final x in e) x.amount], [800000, 400000]);
      expect(salaryDue(r, now).single.step.n, 1);
    });

    test('bulan berikutnya', () {
      final n = nextSalary(_gaji());
      expect(n.name, 'Gaji Januari 2027');
      expect(n.parts.last.date, DateTime(2027, 2, 5));
    });

    test('tersimpan utuh dan lolos cadangan', () async {
      final f = newDatabaseFactoryMemory();
      var r = await _repo(f);
      await r.upsert(_gaji());
      await _close(f);
      r = await _open(f);
      final s = r.salaries.single;
      expect(s.toJson()..remove('dirty'), isNotEmpty);
      expect((s.amount, s.parts.length, s.payer), (2000000, 3, 'Toko Maju'));
    });
  });

  group('kantong', () {
    test('membagi saldo tidak mengubah saldo dompet', () async {
      final r = await _repo();
      Account jago() => r.account('jago')!;
      await savePocket(
        r,
        jago(),
        const Pocket(id: 'belanja', name: 'Belanja'),
        300000,
      );
      await savePocket(
        r,
        jago(),
        const Pocket(id: 'darurat', name: 'Dana darurat', target: 2000000),
        500000,
      );
      expect(r.balanceOf(jago()), 1000000);
      expect(mainMoney(r, jago()), 200000);

      await movePocket(r, jago(), 'darurat', 'belanja', 100000);
      await movePocket(r, jago(), null, 'belanja', 50000);
      expect(pocketMoney(r, jago()), {'belanja': 450000, 'darurat': 400000});
      expect(mainMoney(r, jago()), 150000);
      expect(r.balanceOf(jago()), 1000000);
      expect(r.allTxns, isEmpty);

      // Menghapus kantong mengembalikan isinya.
      await removePocket(r, jago(), 'darurat');
      expect(mainMoney(r, jago()), 550000);
    });

    test('catatan mengurangi dan mengisi kantongnya', () async {
      final r = await _repo();
      Account jago() => r.account('jago')!;
      for (final id in ['a', 'b']) {
        await savePocket(r, jago(), Pocket(id: id, name: id), 200000);
      }
      final t = _txn(r, 't', 50000)..pocketId = 'a';
      await r.upsert(t);
      expect(moneyIn(r, jago(), 'a'), 150000);
      expect(mainMoney(r, jago()), 600000);
      await r.upsert(_txn(r, 'in', 70000, kind: TxKind.income)..pocketId = 'b');
      await r.upsert(
        _txn(r, 'tf', 30000, kind: TxKind.transfer, acc: 'gopay', to: 'jago')
          ..toPocketId = 'b',
      );
      expect(moneyIn(r, jago(), 'b'), 300000);
      // Diubah isinya langsung: selisihnya dari kantong utama.
      await savePocket(r, jago(), pocketIn(jago(), 'a')!, 500000);
      expect(moneyIn(r, jago(), 'a'), 500000);
      // Catatan dipindah ke dompet lain tidak lagi mengurangi kantong ini.
      await r.upsert(r.txn('t')!..accountId = 'gopay');
      expect(moneyIn(r, jago(), 'a'), 550000);
      await r.remove(r.txn('in')!);
      expect(moneyIn(r, jago(), 'b'), 230000);
      expect(mainMoney(r, jago()) + 550000 + 230000, r.balanceOf(jago()));
    });
  });

  group('nomor rekening', () {
    test('ditampilkan tersamar', () {
      final a = Account(id: 'x', name: 'BCA', extra: {'kind': 'bank'})
        ..number = '1234 5678-90';
      expect(cleanNumber(a.number), '1234567890');
      expect(a.maskedNumber, '•••• 7890');
      expect(groupNumber('6032981234567890'), '6032 9812 3456 7890');
      a.number = '';
      expect(a.number, anyOf(isNull, isEmpty));
    });
  });

  group('kategori', () {
    test('fee bank dan biaya transfer ada, ikonnya dikenal', () async {
      final r = await _repo();
      Category? find(String n) =>
          r.categories.where((c) => c.name == n).firstOrNull;
      for (final n in [
        'Fee & potongan bank',
        'Biaya transfer',
        'Transfer beda bank',
      ]) {
        expect(r.category(find(n)!.parentId)!.name, 'Biaya bank & admin');
      }
      for (final c in r.categories) {
        expect(appIcons.containsKey(c.icon), isTrue, reason: c.icon);
      }
      final seen = <String>{};
      for (final c in r.categories) {
        expect(
          seen.add('${c.kind}|${c.parentId}|${c.name}'),
          isTrue,
          reason: c.name,
        );
      }
      String? guess(String m) =>
          r.category(guessCategory(r, TxKind.expense, m))?.name;
      expect(guess('fee bank'), 'Fee & potongan bank');
      expect(guess('biaya transfer'), 'Biaya transfer');
    });
  });

  group('catatan bertahun-tahun', () {
    final now = DateTime(2026, 12, 28);
    Txn old(Repository r, int i) => Txn(
      id: 'o$i',
      bookId: r.defaultBookId,
      kind: TxKind.values[i % 3],
      amount: 1000 + i,
      categoryId: r.categories[i % 20].id,
      accountId: 'jago',
      toAccountId: i % 3 == 2 ? 'gopay' : null,
      occurredAt: DateTime(2023, 1 + i % 12, 1 + i % 28, 8, i % 60),
      memo: 'Lama “$i” 🍜',
      bookmarked: i % 7 == 0,
      updatedAt: DateTime.utc(2024, 1, 1, 0, 0, 0, 0, i),
      extra: i % 5 == 0
          ? {
              'tags': ['x', i],
            }
          : null,
    );

    test('bungkus dan buka hasilnya sama persis', () async {
      final r = await _repo();
      final list = [for (var i = 0; i < 60; i++) old(r, i)];
      final back = unpackTxns(packTxns(list));
      expect(
        [for (final t in back) t.toJson()],
        [for (final t in list) t.toJson()],
      );
    });

    test('dirapikan, dibuka lagi, diubah, dan dihapus', () async {
      final f = newDatabaseFactoryMemory();
      var r = await _repo(f);
      await r.upsertAll([
        for (var i = 0; i < 400; i++) old(r, i),
        for (var i = 0; i < 20; i++) _txn(r, 'n$i', 500),
      ], touch: false);
      final sum = r.balanceOf(r.account('jago')!);
      expect(await r.packOld(now: now), 400);
      expect(r.packedCount, 400);
      expect(await r.packOld(now: now), 0);
      Future<void> reopen() async {
        await _close(f);
        r = await _open(f);
      }

      await reopen();
      expect(r.packedCount, 400);
      expect(r.allTxns.length, 420);
      expect(r.balanceOf(r.account('jago')!), sum);
      expect(r.txn('o3')!.toJson(), old(r, 3).toJson()..['dirty'] = true);

      // Catatan lama tetap bisa diubah dan dihapus.
      await r.upsert(r.txn('o3')!..memo = 'Diubah');
      await r.remove(r.txn('o4')!);
      await reopen();
      expect(r.txn('o3')!.memo, 'Diubah');
      expect(r.txn('o4')!.deleted, isTrue);
      expect(r.allTxns.length, 419);
      // Dirapikan lagi: yang lama di paketnya sudah diganti.
      await r.packOld(now: now);
      await reopen();
      expect(r.packedCount, 398);
      expect(r.txn('o3')!.memo, 'Diubah');
      expect(r.txn('o4')!.deleted, isTrue);
      expect(r.allTxns.length, 419);
    });

    test('diubah saat sedang dirapikan', () async {
      final f = newDatabaseFactoryMemory();
      var r = await _repo(f);
      await r.upsertAll([
        for (var i = 0; i < 400; i++) old(r, i),
      ], touch: false);
      final job = r.packOld(now: now);
      await Future<void>.delayed(Duration.zero);
      await r.upsert(r.txn('o0')!..amount = 777);
      await r.upsert(r.txn('o11')!..amount = 888);
      await job;
      await _close(f);
      r = await _open(f);
      expect((r.txn('o0')!.amount, r.txn('o11')!.amount), (777, 888));
      expect(r.allTxns.length, 400);
    });

    test('data yang diganti seluruhnya tidak kembali', () async {
      final f = newDatabaseFactoryMemory();
      var r = await _repo(f);
      await r.upsertAll([
        for (var i = 0; i < 400; i++) old(r, i),
      ], touch: false);
      final job = r.packOld(now: now);
      await Future<void>.delayed(Duration.zero);
      await r.clearAll();
      await job;
      await _close(f);
      r = await _open(f);
      expect(r.packedCount, 0);
      expect(r.txn('o1'), isNull);
    });

    test('paket dari versi yang lebih baru tidak dihapus', () async {
      final f = newDatabaseFactoryMemory();
      var r = await _repo(f);
      await r.upsertAll([
        for (var i = 0; i < 400; i++) old(r, i),
      ], touch: false);
      await r.packOld(now: now);
      await _close(f);
      final store = stringMapStoreFactory.store('catatan_lama');
      var db = await f.openDatabase('t.db');
      await store.record('2023-01').update(db, {'v': 99});
      await db.close();
      r = await _open(f);
      expect(r.allTxns.length, lessThan(400));
      await r.packOld(now: now);
      await _close(f);
      db = await f.openDatabase('t.db');
      expect((await store.record('2023-01').get(db))!['v'], 99);
      await db.close();
    });
  });

  group('perbaikan', () {
    test('nama dompet yang disebut utuh menang', () async {
      final r = await _repo();
      await r.upsertAll([
        Account(id: 'flazz', name: 'Flazz BCA', extra: {'kind': 'emoney'}),
        Account(id: 'bca', name: 'BCA', extra: {'kind': 'bank'}),
      ]);
      expect(walletSaid(r, 'makan pakai bca').id, 'bca');
      expect(walletSaid(r, 'tol pakai flazz bca').id, 'flazz');
      await r.remove(r.account('bca')!);
      await r.upsert(Account(id: 'x', name: 'BCA Tabungan'));
      expect(walletSaid(r, 'makan pakai bca').id, isNull);
    });

    test('rata-rata tidak dibagi bulan sebelum mulai mencatat', () async {
      final r = await _repo();
      await r.upsertAll([
        _txn(r, 'a', 100000, at: DateTime(2026, 11, 5)),
        _txn(r, 'b', 300000, at: DateTime(2026, 12, 5)),
      ]);
      final q = queryFromAi(r, {
        'op': 'average',
        'kind': 'expense',
        'to': '2026-12-31',
      })!;
      final s = runQuery(r, q, (v) => 'Rp$v', now: DateTime(2026, 12, 28));
      expect(s, contains('Rp200000 per bulan (2 bulan)'));
    });
  });

  group('tampilan', () {
    Future<Repository> full() async {
      final r = await _repo();
      final s = _gaji();
      await r.upsert(s);
      await receiveSalary(r, s, 800000, accountId: 'jago');
      final a = r.account('jago')!
        ..number = '1029384756'
        ..initialBalance = 200000;
      await r.upsert(a);
      for (final (id, n, icon, v, target) in [
        ('belanja', 'Belanja bulanan', 'cart', 300000, 0),
        ('tagihan', 'Tagihan', 'receipt', 250000, 0),
        ('darurat', 'Dana darurat', 'aid', 350000, 1000000),
      ]) {
        await savePocket(
          r,
          r.account('jago')!,
          Pocket(id: id, name: n, icon: icon, target: target),
          v,
        );
      }
      return r;
    }

    testWidgets('semua lembar di layar sempit, gelap, dan huruf besar', (
      t,
    ) async {
      final r = (await t.runAsync(full))!;
      final sheets = <String, Widget>{
        'gaji': const SalaryDetail('g1'),
        'daftar-gaji': const SalaryList(),
        'gaji-baru': const SalaryEditor(),
        'kantong': const PocketSheet('jago'),
        'pindah': PocketMoveSheet(r.account('jago')!),
        'kantong-baru': PocketEditor(r.account('jago')!),
        'rekening': AccountEditor(existing: r.account('jago')),
      };
      for (final MapEntry(key: n, value: w) in sheets.entries) {
        final page = SingleChildScrollView(child: w);
        await _pump(t, r, page);
        await _save(t, n);
        await _pump(
          t,
          r,
          page,
          width: 320,
          height: 1200,
          text: 2,
          brightness: Brightness.dark,
          amoled: true,
        );
        await _save(t, '$n-besar');
      }
      for (final dark in [false, true]) {
        await _pump(
          t,
          r,
          const AccountsScreen(),
          height: 1500,
          brightness: dark ? Brightness.dark : Brightness.light,
        );
        await _save(t, dark ? 'dompet-gelap' : 'dompet');
      }
      await _pump(
        t,
        r,
        const AccountsScreen(),
        width: 320,
        height: 1800,
        text: 2,
      );
      await _save(t, 'dompet-besar');
      expect(t.takeException(), isNull);
    });

    testWidgets('memindahkan uang antar kantong', (t) async {
      final r = (await t.runAsync(full))!;
      await _pump(
        t,
        r,
        SingleChildScrollView(child: PocketMoveSheet(r.account('jago')!)),
      );
      await t.enterText(find.byType(TextField).last, '25000');
      await t.tap(find.text('Pindahkan'));
      await _settle(t);
      expect(moneyIn(r, r.account('jago')!, 'belanja'), 325000);
      expect(r.balanceOf(r.account('jago')!), 1000000);
    });

    testWidgets('kantong baru tidak bisa melebihi kantong utama', (t) async {
      final r = (await t.runAsync(full))!;
      await _pump(
        t,
        r,
        SingleChildScrollView(child: PocketEditor(r.account('jago')!)),
      );
      await t.enterText(find.byType(TextField).at(0), 'Liburan');
      await t.enterText(find.byType(TextField).at(1), '150000');
      await t.tap(find.text('Simpan'));
      await _settle(t);
      expect(r.account('jago')!.pockets.length, 3);
      await t.enterText(find.byType(TextField).at(1), '60000');
      await t.tap(find.text('Simpan'));
      await _settle(t);
      expect(r.account('jago')!.pockets.last.name, 'Liburan');
      expect(mainMoney(r, r.account('jago')!), 40000);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('memilih kantong saat mencatat', (t) async {
      final r = (await t.runAsync(full))!;
      await _pump(t, r, const TxnEditor(), height: 1000);
      await _save(t, 'catat');
      await t.tap(find.text(mainPocket));
      await _settle(t);
      await t.tap(find.textContaining('Belanja bulanan,'));
      await _settle(t);
      expect(find.text('Kantong Belanja bulanan'), findsOneWidget);
      await t.tap(find.text('5'));
      await t.tap(find.text('000'));
      await t.tap(find.text('Simpan'));
      await _settle(t);
      expect(moneyIn(r, r.account('jago')!, 'belanja'), 295000);
      await t.pump(const Duration(seconds: 5));
    });
  });
}
