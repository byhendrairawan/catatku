// Fitur v1.71: aturan otomatis, notifikasi bank langsung tercatat, barang di
// struk, dan catat suara.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/statement_ops.dart' as ops;
import 'package:catatku/domain/auto_rule.dart';
import 'package:catatku/domain/bank_notice.dart';
import 'package:catatku/domain/habits.dart';
import 'package:catatku/domain/receipt.dart';
import 'package:catatku/domain/spoken.dart';
import 'package:catatku/domain/statement.dart';
import 'package:catatku/domain/telegram_inbox.dart';
import 'package:catatku/platform/voice.dart';
import 'package:catatku/ui/sheets/bank_sheet.dart';
import 'package:catatku/ui/sheets/items_sheet.dart';
import 'package:catatku/ui/sheets/rule_sheet.dart';
import 'package:catatku/ui/sheets/txn_detail.dart';
import 'package:catatku/ui/sheets/txn_editor.dart';
import 'package:catatku/ui/sheets/voice_sheet.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  r.settings.onboarded = true;
  await r.removeSamples();
  for (final a in r.accounts.toList()) {
    await r.remove(a);
  }
  await r.upsertAll([
    Account(id: 'bca', name: 'BCA Tabungan', extra: {'main': true}),
    Account(id: 'gopay', name: 'GoPay'),
    Account(id: 'tunai', name: 'Tunai'),
  ]);
  return r;
}

Category _cat(Repository r, String name) =>
    r.allCategories.firstWhere((c) => c.name == name && !c.deleted);

Txn _t(
  Repository r,
  int amount, {
  TxKind kind = TxKind.expense,
  DateTime? at,
  String memo = '',
  String? cat,
  String wallet = 'bca',
}) => Txn(
  id: newId(),
  bookId: r.defaultBookId,
  kind: kind,
  amount: amount,
  categoryId: cat,
  accountId: wallet,
  occurredAt: at ?? DateTime.now(),
  memo: memo,
);

final _shot = GlobalKey();

Future<void> _pump(
  WidgetTester t,
  Repository r,
  Widget child, {
  double height = 1500,
}) async {
  t.view.physicalSize = Size(400, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    AppScope(
      repo: r,
      child: RepaintBoundary(
        key: _shot,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          home: Scaffold(body: child),
        ),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 300));
}

/// Basis data berjalan di waktu nyata, animasinya di waktu tes.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 200));
  }
}

/// Gambar layar untuk diperiksa mata, hanya bila SHOTS diisi nama folder.
Future<void> _save(WidgetTester t, String name) async {
  final dir = Platform.environment['SHOTS'];
  if (dir == null) return;
  await t.runAsync(() async {
    final b =
        _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await b.toImage();
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

/// Pengenal suara tiruan: ucapannya datang begitu mulai mendengarkan.
class _FakeVoice extends Voice {
  _FakeVoice(this.says, {this.error});
  final List<String> says;
  final VoiceError? error;
  void Function()? _end;
  int starts = 0;

  @override
  Future<void> start({
    required void Function(String text) onText,
    required void Function() onEnd,
    required void Function(VoiceError e) onError,
  }) async {
    starts++;
    _end = onEnd;
    if (error != null) {
      onError(error!);
      return onEnd();
    }
    onText(says.removeAt(0));
  }

  @override
  Future<void> stop() async => _end?.call();
  @override
  Future<void> cancel() async => _end = null;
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

  group('aturan otomatis', () {
    test('kata utuh, frasa terpanjang menang, yang dihapus dilewati', () async {
      final r = await _repo();
      final shop = _cat(r, 'Belanja'), food = _cat(r, 'Makanan');
      await r.upsertAll([
        AutoRule(
          id: 'a',
          match: 'indomaret, alfamart',
          categoryId: shop.id,
          accountId: 'gopay',
          tag: 'rumah',
        ),
        AutoRule(id: 'b', match: 'indomaret point', categoryId: food.id),
        AutoRule(id: 'c', match: 'tol', accountId: 'tunai'),
      ]);
      const e = TxKind.expense;
      expect(ruleFor(r, e, 'Belanja di INDOMARET')?.id, 'a');
      expect(ruleFor(r, e, 'kopi Indomaret  Point')?.id, 'b');
      expect(ruleFor(r, e, 'botol minum'), isNull);
      expect(ruleFor(r, TxKind.income, 'indomaret'), isNull);
      expect(guessCategory(r, e, 'indomaret'), shop.id);
      expect(usualAccount(r, e, shop.id, memo: 'indomaret'), 'gopay');
      expect(ruleMemo(r, e, 'indomaret'), 'indomaret #rumah');
      expect(ruleMemo(r, e, 'indomaret #rumah'), 'indomaret #rumah');
      // Dompet yang sudah dihapus tidak dipakai lagi.
      await r.remove(r.account('gopay')!);
      expect(ruleWallet(r, e, 'indomaret'), isNull);
      expect(cleanTag(' #Rumah Tangga! '), 'rumah-tangga');
    });

    test('berlaku untuk impor mutasi dan kiriman Telegram', () async {
      final r = await _repo();
      final fun = _cat(r, 'Hiburan');
      await r.upsert(
        AutoRule(
          id: 'a',
          match: 'warung bude',
          categoryId: fun.id,
          accountId: 'tunai',
          tag: 'malam',
        ),
      );
      final t = txnsFromText(r, 'x', {'text': 'warung bude 20rb'}).single;
      expect(t.categoryId, fun.id);
      expect(t.accountId, 'tunai');
      expect(t.memo, 'warung bude #malam');
      final item = ops.ImportItem(
        StatementRow(
          date: DateTime(2026, 12),
          amount: -20000,
          raw: 'QRIS WARUNG BUDE 0123',
        ),
        'ref',
        'Pembayaran QRIS',
      );
      expect(ops.guessCategory(r, item), fun.id);
    });

    test('diterapkan ke catatan lama dan bisa dibatalkan', () async {
      final r = await _repo();
      final shop = _cat(r, 'Belanja'), other = _cat(r, 'Hiburan');
      final a = _t(r, 1000, memo: 'indomaret', cat: other.id);
      final b = _t(r, 2000, memo: 'indomaret', cat: other.id);
      final split = _t(r, 3000, memo: 'indomaret', cat: other.id)
        ..splits = [TxSplit(shop.id, 1000), TxSplit(other.id, 2000)];
      await r.upsertAll([a, b, split]);
      final rule = AutoRule(
        id: 'a',
        match: 'indomaret',
        categoryId: shop.id,
        accountId: 'tunai',
        tag: 'rumah',
      );
      final list = ruleTargets(r, rule);
      expect({for (final t in list) t.id}, {a.id, b.id});
      final undo = await applyRule(r, rule, list);
      expect(r.txn(a.id)!.categoryId, shop.id);
      expect(r.txn(a.id)!.memo, 'indomaret #rumah');
      expect(r.txn(a.id)!.accountId, 'bca');
      expect(ruleTargets(r, rule), isEmpty);
      // Yang sudah diubah lagi sejak itu tidak ikut dikembalikan.
      await r.upsert(r.txn(b.id)!..memo = 'lain');
      await undo();
      expect(r.txn(a.id)!.categoryId, other.id);
      expect(r.txn(a.id)!.memo, 'indomaret');
      expect(r.txn(b.id)!.memo, 'lain');
    });

    test('tersimpan utuh', () {
      final x = AutoRule(
        id: 'a',
        match: 'gojek',
        kind: TxKind.income,
        categoryId: 'c',
        accountId: 'd',
        tag: 't',
      );
      final y = entityFromJson(tRules, x.toJson()) as AutoRule;
      expect(y.toJson(), x.toJson());
      expect(tableOf(y), tRules);
    });

    testWidgets('dibuat dari lembarnya', (t) async {
      final r = (await t.runAsync(_repo))!;
      final shop = _cat(r, 'Belanja');
      await t.runAsync(
        () => r.upsertAll([
          AutoRule(
            id: 'lama',
            match: 'gojek, gocar',
            categoryId: _cat(r, 'Transportasi').id,
            accountId: 'gopay',
          ),
          _t(r, 9000, memo: 'indomaret', cat: _cat(r, 'Hiburan').id),
        ]),
      );
      await _pump(t, r, const RulesSheet(), height: 800);
      expect(find.text('masuk Transportasi, dompet GoPay'), findsOneWidget);
      await _save(t, 'aturan');
      await t.tap(find.text('Aturan baru'));
      await _settle(t);
      await t.tap(find.text('Simpan'));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Isi kata yang dicari'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'Indomaret');
      await t.enterText(find.byType(TextField).last, 'rumah');
      await t.tap(find.text('Tidak ditentukan'));
      await _settle(t);
      await t.enterText(find.byType(TextField).last, 'Belanja');
      await _settle(t);
      await t.tap(find.text('Belanja').last);
      await _settle(t);
      await _save(t, 'aturan-baru');
      await t.tap(find.text('Simpan'));
      await _settle(t);
      await t.tap(find.text('Terapkan'));
      await _settle(t);
      final rule = r.autoRules.firstWhere((x) => x.match == 'indomaret');
      expect(rule.categoryId, shop.id);
      expect(rule.tag, 'rumah');
      expect(r.allTxns.single.categoryId, shop.id);
      expect(r.allTxns.single.memo, 'indomaret #rumah');
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('mengisi dompet dan tag di layar catat', (t) async {
      final r = (await t.runAsync(_repo))!;
      final shop = _cat(r, 'Belanja');
      await t.runAsync(
        () => r.upsert(
          AutoRule(
            id: 'a',
            match: 'indomaret',
            categoryId: shop.id,
            accountId: 'gopay',
            tag: 'rumah',
          ),
        ),
      );
      Txn? saved;
      await _pump(
        t,
        r,
        TxnEditor(
          preset: _t(r, 5000)..accountId = null,
          onSaved: (x) => saved = x,
        ),
      );
      await t.enterText(find.byType(TextField).last, 'indomaret');
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.text('Simpan').first);
      await _settle(t);
      expect(saved?.accountId, 'gopay');
      expect(saved?.categoryId, shop.id);
      expect(saved?.memo, 'indomaret #rumah');
      await t.pump(const Duration(seconds: 8));
    });
  });

  group('notifikasi bank otomatis', () {
    final at = DateTime.now().subtract(const Duration(hours: 1));
    Future<List<Txn>> send(Repository r, List<(String, String)> list) =>
        takeBankNotices(
          r,
          take: () async => [
            for (final (app, text) in list) (app: app, text: text, at: at),
          ],
        );

    Future<Repository> ready() async {
      final r = await _repo();
      await r.upsert(
        _t(
          r,
          1,
          memo: 'Kopi Tuku',
          cat: _cat(r, 'Makanan').id,
          at: DateTime.now().subtract(const Duration(days: 9)),
        ),
      );
      r.settings
        ..bankOn = true
        ..bankTrusted = {'com.bca', 'com.bca.mybca.omni.android'};
      return r;
    }

    const paid = 'Pembayaran QRIS Rp 25.000 ke KOPI TUKU berhasil';

    test('yang jelas dicatat, gandanya menunggu', () async {
      final r = await ready();
      final saved = await send(r, [
        ('com.bca', paid),
        ('com.bca.mybca.omni.android', paid),
      ]);
      expect(saved.single.amount, 25000);
      expect(saved.single.accountId, 'bca');
      expect(r.settings.bankDone.single.txn, saved.single.id);
      expect(r.settings.bankInbox.single.amount, 25000);
    });

    test('yang meragukan tetap bertanya', () async {
      final r = await ready();
      final n = r.allTxns.length;
      // Kategori belum dikenal, dua nominal, isi saldo, dan bank lain.
      expect(
        await send(r, [
          ('com.bca', 'Transfer ke ZXQ berhasil Rp 31.000'),
          (
            'com.bca',
            'Pembayaran QRIS Rp 25.000 ke KOPI TUKU berhasil dari Rp 30.000',
          ),
          ('com.bca', 'Top up GoPay Rp 50.000 berhasil'),
          ('id.dana', paid),
        ]),
        isEmpty,
      );
      expect(r.allTxns.length, n);
      expect(r.settings.bankInbox.length, 4);
    });

    test('pindah uang antar dompet sendiri tidak dicatat dua arah', () async {
      final r = await ready();
      final saved = await send(r, [
        ('com.bca', 'Pembayaran Rp 70.000 ke KOPI TUKU berhasil'),
        ('com.gojek.gopay', 'Kamu menerima Rp 70.000 dari BCA'),
      ]);
      expect(saved, isEmpty);
      expect(r.settings.bankInbox.length, 2);
    });

    testWidgets('bisa dibatalkan dan diatur per bank', (t) async {
      final r = (await t.runAsync(ready))!;
      await t.runAsync(
        () => send(r, [
          ('com.bca', paid),
          ('id.dana', 'Pembayaran Rp 12.000 ke KOPI TUKU berhasil'),
        ]),
      );
      await _pump(t, r, const BankInboxSheet());
      await _settle(t);
      expect(find.text('Baru dicatat otomatis'), findsOneWidget);
      await _save(t, 'bank');
      await t.tap(find.text('Batalkan'));
      await _settle(t);
      expect(r.settings.bankDone, isEmpty);
      expect(r.settings.bankInbox.length, 2);
      expect(r.allTxns.where((x) => x.amount == 25000), isEmpty);
      await t.ensureVisible(find.text('BCA mobile').last);
      await t.tap(find.text('BCA mobile').last);
      await _settle(t);
      expect(r.settings.bankTrusted.contains('com.bca'), isFalse);
      await t.pump(const Duration(seconds: 8));
    });

    test('GoPay dengan dua id dipercaya bersama', () {
      expect(sameApp('com.gojek.app'), {'com.gojek.app', 'com.gojek.gopay'});
    });
  });

  group('barang di struk', () {
    const market = '''
INDOMARET
JL. RAYA BOGOR KM 25  JAKARTA 13750
NPWP: 01.337.994.6-092.000
28.12.26-10:15  2.1.23  KASIR ANI
INDOMIE GORENG  5  3,100  15,500
SUSU UHT 1L  1  19,900  19,900
DISC SUSU  (2,000)
SABUN MANDI 85G  2  4.500  9.000
SUBTOTAL  42,400
TOTAL  42,400
TUNAI  50,000
KEMBALI  7,600''';
    const resto = '''
WARUNG BU SRI
Meja 4
2 Nasi Goreng  50.000
Es Teh Manis
3 x 5.000  15.000
Kerupuk  2.000
Pajak 10%  6.700
Total  73.700''';

    test('minimarket: jumlah, potongan, dan baris kepala', () {
      final x = parseReceiptItems(market, total: 42400);
      expect(
        [for (final i in x) (i.name, i.qty, i.price)],
        [
          ('INDOMIE GORENG', 5.0, 15500),
          ('SUSU UHT 1L', 1.0, 17900),
          ('SABUN MANDI 85G', 2.0, 9000),
        ],
      );
      expect(x.first.unit, 3100);
    });

    test('restoran: nama dan harga di baris berbeda', () {
      final x = parseReceiptItems(resto, total: 73700);
      expect(
        [for (final i in x) (i.name, i.qty, i.price)],
        [
          ('Nasi Goreng', 2.0, 50000),
          ('Es Teh Manis', 3.0, 15000),
          ('Kerupuk', 1.0, 2000),
        ],
      );
      expect(parseReceiptItems('Terima kasih\nTotal 20.000'), isEmpty);
    });

    test('dibagi per kategori, jumlahnya selalu pas', () {
      final items = [
        BoughtItem('a', 10000, categoryId: 'x'),
        BoughtItem('b', 10000, categoryId: 'y'),
        BoughtItem('c', 10000),
      ];
      final s = splitItems(items, 33333, 'z');
      expect({for (final p in s) p.categoryId}, {'x', 'y', 'z'});
      expect(s.fold(0, (a, p) => a + p.amount), 33333);
      expect(splitItems(items.take(1).toList(), 5000, 'x'), isEmpty);
    });

    test('kategori diingat, harga masuk Daftar belanja', () async {
      final r = await _repo();
      final care = _cat(r, 'Hiburan');
      await r.upsert(
        _t(r, 9000)
          ..items = [BoughtItem('Sabun Mandi', 9000, categoryId: care.id)],
      );
      final items = [BoughtItem('SABUN MANDI', 10000, qty: 2)];
      guessItems(r, items);
      expect(items.single.categoryId, care.id);
      final list = learnPrices(r, items)!;
      expect(list.name, 'Belanja');
      await r.upsert(list);
      expect(knownPrices(r)['sabun mandi'], 5000);
      expect(r.allTxns.single.items.single.name, 'Sabun Mandi');
    });

    testWidgets('diperiksa, dibetulkan, lalu dibagi', (t) async {
      final r = (await t.runAsync(_repo))!;
      final food = _cat(r, 'Makanan'), shop = _cat(r, 'Belanja');
      final items = parseReceiptItems(market, total: 42400);
      items[0].categoryId = food.id;
      ItemsResult? res;
      await _pump(
        t,
        r,
        Builder(
          builder: (c) => TextButton(
            onPressed: () async => res = await reviewItems(
              c,
              items: items,
              total: 42400,
              category: shop.id,
            ),
            child: const Text('buka'),
          ),
        ),
        height: 900,
      );
      await t.tap(find.text('buka'));
      await _settle(t);
      await _save(t, 'barang');
      await t.tap(find.text('SUSU UHT 1L'));
      await _settle(t);
      await t.enterText(find.byType(TextField).first, 'Susu UHT');
      await t.tap(find.text('Simpan'));
      await _settle(t);
      await t.tap(find.text('Ingat harganya untuk Daftar belanja'));
      await t.pump();
      await t.tap(find.text('Bagi ke 2 kategori'));
      await _settle(t);
      expect(res!.items[1].name, 'Susu UHT');
      expect(items[1].name, 'SUSU UHT 1L');
      expect(res!.splits.fold(0, (a, s) => a + s.amount), 42400);
      expect(r.shopLists.single.prices['indomie goreng'], 3100);

      final x = _t(r, 42400, cat: shop.id, memo: 'INDOMARET')
        ..items = res!.items
        ..splits = res!.splits;
      await t.runAsync(() => r.upsert(x));
      await _pump(t, r, TxnDetail(id: x.id), height: 1000);
      await _settle(t);
      expect(find.text('3 barang'), findsOneWidget);
      expect(find.text('INDOMIE GORENG 5×'), findsOneWidget);
      await _save(t, 'detail');
      await t.pump(const Duration(seconds: 8));
    });
  });

  group('catat suara', () {
    test('angka dari kata', () {
      const cases = {
        'makan siang dua puluh lima ribu': 'makan siang 25000',
        'satu juta dua ratus ribu kos': '1200000 kos',
        'satu setengah juta': '1500000',
        'setengah juta': '500000',
        'dua juta setengah': '2500000',
        'seribu lima ratus': '1500',
        'dua belas ribu lima ratus': '12500',
        '1 juta 500 ribu gaji': '1500000 gaji',
        '1,5 juta': '1500000',
        'goceng parkir': '5000 parkir',
        'Rp25.000 makan': '25.000 makan',
        // Bukan nominal.
        'warung lima saudara 20 ribu': 'warung lima saudara 20000',
        'beli dua kopi': 'beli dua kopi',
      };
      for (final e in cases.entries) {
        expect(spokenDigits(e.key), e.value, reason: e.key);
      }
    });

    test('beberapa transaksi, dompet, dan hari', () async {
      final r = await _repo();
      final now = DateTime(2026, 12, 28, 9);
      List<(int, String, String?, int)> say(String s) => [
        for (final t in txnsFromSpeech(r, s, now: now))
          (t.amount, t.memo, t.accountId, t.occurredAt.day),
      ];
      expect(say('makan siang dua puluh lima ribu bensin lima puluh ribu'), [
        (25000, 'makan siang', 'bca', 28),
        (50000, 'bensin', 'bca', 28),
      ]);
      expect(say('makan 25 ribu pakai gopay bensin 50 ribu pakai tunai'), [
        (25000, 'makan', 'gopay', 28),
        (50000, 'bensin', 'tunai', 28),
      ]);
      expect(say('kemarin makan 20 ribu, hari ini bensin 50 ribu'), [
        (20000, 'makan', 'bca', 27),
        (50000, 'bensin', 'bca', 28),
      ]);
      expect(say('sate, es teh, dan nasi 50 ribu'), [
        (50000, 'sate, es teh, dan nasi', 'bca', 28),
      ]);
      expect(say('halo apa kabar'), isEmpty);
      final pay = txnsFromSpeech(r, 'gaji masuk 8 juta ke BCA', now: now);
      expect(pay.single.kind, TxKind.income);
      expect(pay.single.accountId, 'bca');
    });

    testWidgets('didengar, diperiksa, disimpan, lalu dibatalkan', (t) async {
      final r = (await t.runAsync(_repo))!;
      final voice = _FakeVoice([
        'makan siang dua puluh lima ribu pakai gopay bensin 50 ribu',
        'parkir dua ribu',
      ]);
      Voice.instance = voice;
      addTearDown(() => Voice.instance = Voice());
      await _pump(
        t,
        r,
        Builder(
          builder: (c) => TextButton(
            onPressed: () => openVoice(c),
            child: const Text('buka'),
          ),
        ),
        height: 900,
      );
      await t.tap(find.text('buka'));
      await _settle(t);
      await t.tap(find.bySemanticsLabel('Mulai bicara'));
      await _settle(t);
      expect(find.textContaining('Mendengarkan'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('Selesai bicara'));
      await _settle(t);
      await _save(t, 'suara');
      // Bensin dibuang; ucapan berikutnya menambah, tidak menghidupkannya lagi.
      await t.tap(find.byTooltip('Buang').last);
      await _settle(t);
      await t.tap(find.bySemanticsLabel('Mulai bicara'));
      await _settle(t);
      await t.tap(find.bySemanticsLabel('Selesai bicara'));
      await _settle(t);
      await t.tap(find.text('Simpan 2 catatan'));
      await _settle(t);
      expect({for (final x in r.allTxns) x.memo}, {'makan siang', 'parkir'});
      await t.tap(find.text('Batalkan'));
      await _settle(t);
      expect(r.allTxns, isEmpty);
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('tanpa izin mikrofon tetap bisa mengetik', (t) async {
      final r = (await t.runAsync(_repo))!;
      Voice.instance = _FakeVoice([], error: VoiceError.denied);
      addTearDown(() => Voice.instance = Voice());
      await _pump(t, r, const VoiceSheet(), height: 900);
      await t.tap(find.bySemanticsLabel('Mulai bicara'));
      await _settle(t);
      expect(find.textContaining('belum diizinkan'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'kopi 18 ribu');
      await t.pump();
      expect(find.textContaining('Simpan Rp'), findsOneWidget);
      await t.pump(const Duration(seconds: 8));
    });
  });
}
