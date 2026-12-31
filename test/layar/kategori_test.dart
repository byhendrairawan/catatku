// v1.18: kategori & subkategori yang lebih lengkap dan rapi, pencarian
// kategori, ikon & warna baru, dan hapus teks catatan dengan Backspace/Delete.
import 'dart:io';

import 'package:catatku/core/icons.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/category_search.dart';
import 'package:catatku/domain/quick_entry.dart';
import 'package:catatku/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' hide Finder;

Category? byName(Repository r, String name, {String? parent}) => r.categories
    .where(
      (c) =>
          c.name == name &&
          (parent == null || r.category(c.parentId)?.name == parent),
    )
    .firstOrNull;

void main() {
  late Repository repo;
  setUp(() async {
    repo = Repository(null);
    await seedDefaults(repo);
  });

  test('kategori yang diminta tersedia di tempat yang rapi', () {
    final want = {
      'Biaya transfer': 'Biaya bank & admin',
      'Air galon': 'Makanan',
      'Gas LPG': 'Rumah',
      'Kopi kafe': 'Kopi',
      'WiFi rumah': 'Internet & Pulsa',
      'Paket data': 'Internet & Pulsa',
      'Pulsa': 'Internet & Pulsa',
      'Langganan aplikasi': 'Langganan',
      'Langganan AI': 'Langganan',
      'Vape & liquid': 'Rokok',
      'Beras': 'Makanan',
      'Beli sepeda': 'Sepeda',
      'Servis sepeda': 'Sepeda',
      'Potong rambut': 'Perawatan diri',
      'Sabun mandi': 'Perawatan diri',
      'Sampo': 'Perawatan diri',
      'Sikat gigi': 'Perawatan diri',
      'Pasta gigi': 'Perawatan diri',
      'Parfum': 'Perawatan diri',
      'Deodoran': 'Perawatan diri',
      'Sabun muka': 'Perawatan diri',
      'Sabun cuci': 'Kebersihan & laundry',
      'Laundry': 'Kebersihan & laundry',
      'Parkir': 'Transportasi',
      'Tiket masuk & wisata': 'Hiburan',
      'Langganan gym': 'Olahraga',
    };
    for (final e in want.entries) {
      expect(byName(repo, e.key, parent: e.value), isNotNull, reason: e.key);
    }
    expect(byName(repo, 'Rokok'), isNotNull);
  });

  test('nama kategori unik per jenis dan semua ikonnya ada', () {
    for (final k in TxKind.values) {
      final names = repo.categoriesOf(k).map((c) => c.name.toLowerCase());
      expect(names.toSet().length, names.length, reason: k.name);
    }
    for (final c in repo.categories) {
      expect(appIcons.containsKey(c.icon), isTrue, reason: c.icon);
    }
    for (final k in categoryIconKeys) {
      expect(appIcons.containsKey(k), isTrue, reason: k);
      expect(File('assets/emoji/$k.webp').existsSync(), isTrue, reason: k);
    }
    expect(categoryIconKeys.length, greaterThanOrEqualTo(150));
    expect(palette.length, 24);
    expect(palette.toSet().length, 24);
    // Kategori utama tidak semuanya berwarna sama.
    final roots = repo.rootsOf(TxKind.expense).map((c) => c.color).toSet();
    expect(roots.length, greaterThan(15));
  });

  test('pengguna lama mendapat kategori baru tanpa duplikat', () async {
    final r = Repository(null);
    // Data versi lama: "Makanan" dengan "Air galon", dan "Rokok" yang
    // sudah dibuat sendiri sebagai subkategori.
    await r.upsertAll([
      Category(id: 'm', name: 'Makanan', kind: TxKind.expense),
      Category(id: 'g', name: 'Air galon', kind: TxKind.expense)
        ..parentId = 'm',
      Category(id: 'rk', name: 'rokok', kind: TxKind.expense)..parentId = 'm',
      Category(id: 'h', name: 'Hiburan', kind: TxKind.expense)..deleted = true,
    ]);
    await migrateCategories(r);
    expect(byName(r, 'Pasta gigi', parent: 'Perawatan diri'), isNotNull);
    expect(
      byName(r, 'Biaya transfer', parent: 'Biaya bank & admin'),
      isNotNull,
    );
    expect(byName(r, 'Beras', parent: 'Makanan'), isNotNull);
    expect(r.childrenOf('m').where((c) => c.name == 'Air galon'), hasLength(1));
    // "Rokok" sudah ada sebagai subkategori: tidak dibuat kategori utama baru.
    expect(
      r.categories.where((c) => c.name.toLowerCase() == 'rokok'),
      hasLength(1),
    );
    // Kategori yang dihapus pengguna tidak dihidupkan lagi.
    expect(r.category('h')!.deleted, isTrue);
    expect(byName(r, 'Bioskop'), isNull);
    // Dijalankan dua kali tetap sama.
    final n = r.allCategories.length;
    await migrateCategories(r);
    expect(r.allCategories.length, n);
    // Pendapatan "Hadiah" tidak ikut mendapat subkategori pengeluaran.
    final hadiahIn = r
        .rootsOf(TxKind.income)
        .firstWhere((c) => c.name == 'Hadiah');
    expect(
      r.childrenOf(hadiahIn.id).map((c) => c.name),
      isNot(contains('Kado')),
    );
  });

  test('kategori iklan: pengguna lama (v5) hanya mendapat yang baru', () async {
    final r = Repository(null);
    await r.upsertAll([
      Category(id: 'n', name: 'Ngopi', kind: TxKind.expense),
      Category(id: 'l', name: 'Lainnya', kind: TxKind.expense, sort: 1),
    ]);
    await migrateCategories(r, since: 5);
    expect(r.rootsOf(TxKind.expense).map((c) => c.name), [
      'Ngopi',
      'Hobi & kerajinan',
      'Iklan & promosi',
      'Pasangan & kencan',
      'Pertanian & ternak',
      'Tak terduga',
      'Lainnya',
    ]);
    for (final n in ['Facebook Ads', 'TikTok Ads', 'Google Ads']) {
      expect(byName(r, n, parent: 'Iklan & promosi'), isNotNull, reason: n);
    }
    // Profil "Usaha" sudah membuat "Iklan & promosi": dipakai, bukan digandakan.
    final u = Repository(null);
    await u.upsert(
      Category(id: 'i', name: 'Iklan & promosi', kind: TxKind.expense),
    );
    await migrateCategories(u, since: 5);
    expect(
      u.rootsOf(TxKind.expense).where((c) => c.name == 'Iklan & promosi'),
      hasLength(1),
    );
    expect(u.childrenOf('i'), hasLength(13));
  });

  test('membuka data v1.45 menambah kategori iklan sekali saja', () async {
    final f = newDatabaseFactoryMemory();
    late Database db;
    Future<Repository> open() =>
        Repository.open(() async => db = await f.openDatabase('v5.db'));
    var r = await open();
    await r.removeSamples();
    final ads = r.categories.where(
      (c) =>
          c.name == 'Iklan & promosi' ||
          r.category(c.parentId)?.name == 'Iklan & promosi',
    );
    // Tiru data v1.45: kategorinya belum ada, penandanya baru catV5.
    await db.transaction((tx) async {
      for (final c in ads) {
        await stringMapStoreFactory.store('categories').record(c.id).delete(tx);
      }
    });
    r.settings.extra
      ..remove('catV6')
      ..remove('catV7')
      ..remove('catV8')
      ..remove('catV9')
      ..remove('catV10');
    await r.saveSettings();
    await db.close();
    r = await open();
    expect(byName(r, 'TikTok Ads', parent: 'Iklan & promosi'), isNotNull);
    expect(r.settings.extra['catV6'], isTrue);
    // Yang dihapus pengguna tidak muncul lagi saat dibuka berikutnya.
    await r.remove(byName(r, 'YouTube Ads')!);
    await db.close();
    r = await open();
    expect(byName(r, 'YouTube Ads'), isNull);
    expect(byName(r, 'TikTok Ads'), isNotNull);
  });

  test('membuka data v1.49 menambah "Kasih teman" sekali saja', () async {
    final f = newDatabaseFactoryMemory();
    late Database db;
    Future<Repository> open() =>
        Repository.open(() async => db = await f.openDatabase('v6.db'));
    var r = await open();
    await r.removeSamples();
    final id = byName(r, 'Kasih teman', parent: 'Sosial')!.id;
    // Tiru data v1.49: kategorinya belum ada, penandanya baru catV6.
    await stringMapStoreFactory.store('categories').record(id).delete(db);
    r.settings.extra
      ..remove('catV7')
      ..remove('catV8')
      ..remove('catV9')
      ..remove('catV10');
    // Kategori lama yang sudah diganti namanya tidak boleh muncul lagi.
    await r.upsert(byName(r, 'Sumbangan')!..name = 'Donasi');
    await r.saveSettings();
    final before = r.categories.length - 1;
    await db.close();
    r = await open();
    expect(byName(r, 'Kasih teman', parent: 'Sosial'), isNotNull);
    expect(byName(r, 'Sumbangan'), isNull);
    expect(r.categories.length, before + 1);
    expect(r.settings.extra['catV7'], isTrue);
    // Dihapus pengguna: tidak muncul lagi saat dibuka berikutnya.
    await r.remove(byName(r, 'Kasih teman')!);
    await db.close();
    r = await open();
    expect(byName(r, 'Kasih teman'), isNull);
  });

  test('pencarian kategori memakai nama, induk, dan kata kunci', () {
    String? first(String q, [TxKind k = TxKind.expense]) => searchCategories(
      repo.categoriesOf(k),
      q,
      parentOf: (c) => repo.category(c.parentId),
    ).firstOrNull?.name;
    expect(first('odol'), 'Pasta gigi');
    expect(first('galon'), 'Air galon');
    expect(first('wifi'), 'WiFi rumah');
    expect(first('karcis'), 'Parkir');
    expect(first('gym'), 'Langganan gym');
    expect(first('teman'), 'Kasih teman');
    expect(first('fee transfer'), 'Biaya transfer');
    expect(first('chatgpt'), 'Langganan AI');
    expect(first('sabun mandi'), 'Sabun mandi');
    expect(first('Rokok'), 'Rokok');
    expect(first('sepeda'), 'Sepeda');
    expect(first('gaji', TxKind.income), 'Gaji');
    expect(first(''), isNull);
    expect(first('zzzz'), isNull);
    // Mengetik nama induk juga menampilkan subkategorinya.
    final kopi = searchCategories(
      repo.categoriesOf(TxKind.expense),
      'kopi',
      parentOf: (c) => repo.category(c.parentId),
    ).map((c) => c.name);
    expect(kopi.first, 'Kopi');
    expect(kopi, containsAll(['Kopi kafe', 'Kopi sachet & bubuk']));
  });

  test('catat cepat mengenali kategori baru', () {
    QuickParse p(String s) => parseQuick(s, repo.categories)!;
    String? cat(String s) => repo.category(p(s).categoryId)?.name;
    expect(p('fee transfer 6500').kind, TxKind.expense);
    expect(cat('fee transfer 6500'), 'Biaya transfer');
    expect(cat('beli galon 20rb'), 'Air galon');
    expect(cat('beli gas 22rb'), 'Gas LPG');
    expect(cat('odol 12rb'), 'Pasta gigi');
    expect(cat('servis sepeda 50rb'), 'Servis sepeda');
    expect(cat('langganan wifi 300rb'), 'WiFi rumah');
    expect(cat('rokok 30rb'), 'Rokok');
    expect(cat('potong rambut 35rb'), 'Potong rambut');
    expect(cat('laundry 40rb'), 'Laundry');
    expect(cat('karcis parkir 5rb'), 'Parkir');
    expect(cat('tiket masuk 25rb'), 'Tiket masuk & wisata');
    expect(cat('chatgpt 330rb'), 'Langganan AI');
    expect(cat('beras 5kg 75rb'), 'Beras');
    expect(cat('deterjen 25rb'), 'Sabun cuci');
    expect(cat('gaji 5jt'), 'Gaji');
    expect(cat('facebook ads 500rb'), 'Facebook Ads');
    expect(cat('top up fb ads 500rb'), 'Facebook Ads');
    expect(cat('iklan ig 100rb'), 'Instagram Ads');
    expect(cat('top up tiktok ads 200rb'), 'TikTok Ads');
    expect(cat('bayar google ads 1jt'), 'Google Ads');
    expect(cat('iklan shopee 50rb'), 'Shopee Ads');
    expect(cat('cetak spanduk 150rb'), 'Spanduk & brosur');
    expect(cat('top up iklan 50rb'), 'Iklan lainnya');
    expect(cat('ads 50rb'), 'Iklan lainnya');
    expect(cat('iklan koran 75rb'), 'Iklan lainnya');
    expect(cat('promosi toko 75rb'), 'Iklan & promosi');
    for (final s in [
      'kasih teman 50rb',
      'ngasih uang ke teman 100rb',
      'transfer ke teman 200rb',
      'bantu kawan 75rb',
    ]) {
      expect(cat(s), 'Kasih teman', reason: s);
      expect(p(s).kind, TxKind.expense, reason: s);
    }
    // Meminjamkan, mentraktir, dan diberi bukan "Kasih teman".
    expect(cat('pinjamin teman 50rb'), isNull);
    expect(cat('kasih pinjam teman 50rb'), isNull);
    expect(cat('dikasih teman 50rb'), isNull);
    expect(cat('traktir teman 80rb'), 'Traktir');
    // Belanja dan penghasilan yang mirip tidak ikut pindah.
    expect(cat('shopee 50rb'), 'Online shop');
    expect(cat('tiktok shop 50rb'), 'Online shop');
    expect(cat('youtube premium 59rb'), 'Streaming film');
    expect(cat('adsense 500rb'), 'Konten & afiliasi');
    expect(cat('endorse 500rb'), 'Konten & afiliasi');
  });

  group('layar catat', () {
    setUpAll(() async {
      await initializeDateFormatting('id_ID');
      Future<void> load(String family, List<String> files) async {
        final l = FontLoader(family);
        for (final f in files) {
          final b = File('assets/fonts/$f').readAsBytesSync();
          l.addFont(Future.value(ByteData.sublistView(b)));
        }
        await l.load();
      }

      await load('Figtree', [
        for (final w in [400, 500, 600, 700]) 'Figtree-$w.ttf',
      ]);
      for (final f in ['Regular', 'Bold', 'Fill']) {
        await load('Phosphor$f', ['Phosphor$f.ttf']);
      }
    });

    for (final size in [const Size(390, 844), const Size(1366, 900)]) {
      testWidgets('Backspace/Delete di catatan & cari kategori $size', (
        t,
      ) async {
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final r = (await t.runAsync(
          () => Repository.open(
            () => newDatabaseFactoryMemory().openDatabase('k.db'),
          ),
        ))!;
        r.settings.onboarded = true;
        await t.runAsync(r.removeSamples);
        await t.pumpWidget(CatatkuApp(repo: r));
        await t.pump(const Duration(seconds: 1));
        Future<void> settle() async {
          for (var i = 0; i < 6; i++) {
            await t.pump(const Duration(milliseconds: 250));
          }
        }

        final fab = find.bySemanticsLabel('Catat transaksi');
        await t.tap(
          fab.evaluate().isNotEmpty ? fab.first : find.text('Catat transaksi'),
        );
        // Di HP tombol + membuka menu kipas dulu: pilih Pengeluaran.
        await t.pump();
        await t.pump();
        await t.pump(const Duration(milliseconds: 700));
        final fan = find.text('Pengeluaran');
        if (fan.evaluate().isNotEmpty) await t.tap(fan.last);
        await settle();

        // Jumlah 25 lewat keyboard fisik.
        await t.sendKeyEvent(LogicalKeyboardKey.digit2);
        await t.sendKeyEvent(LogicalKeyboardKey.digit5);
        await t.pump();

        // Catatan salah ketik lalu dihapus dengan Backspace dan Delete.
        final memo = find.widgetWithText(TextField, 'Catatan…');
        await t.tap(memo);
        await t.enterText(memo, 'odoll');
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.backspace);
        await t.pump();
        final ctl = t.widget<TextField>(memo).controller!;
        expect(ctl.text, 'odol');
        ctl.selection = const TextSelection.collapsed(offset: 0);
        await t.sendKeyEvent(LogicalKeyboardKey.delete);
        await t.pump();
        expect(ctl.text, 'dol');
        // Angka yang diketik di catatan tidak masuk ke jumlah.
        await t.sendKeyEvent(LogicalKeyboardKey.digit9);
        await t.pump();

        // Cari kategori lalu pilih hasilnya.
        await t.tap(find.byTooltip('Cari kategori'));
        await t.pump();
        final box = find.widgetWithText(
          TextField,
          'Cari kategori… (mis. galon, odol, wifi)',
        );
        await t.enterText(box, 'odol');
        await settle();
        await t.sendKeyEvent(LogicalKeyboardKey.backspace);
        await t.pump();
        expect(t.widget<TextField>(box).controller!.text, 'odo');
        await t.enterText(box, 'odol');
        await settle();
        await t.tap(find.text('Pasta gigi').first);
        await settle();

        await t.tap(find.text('Simpan'));
        await settle();
        final tx = r.allTxns.first;
        expect(tx.amount, 25);
        expect(tx.memo, 'dol');
        expect(r.category(tx.categoryId)!.name, 'Pasta gigi');
        expect(t.takeException(), isNull);
      });
    }
  });
}
