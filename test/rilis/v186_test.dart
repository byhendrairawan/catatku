// v1.86: kategori baru, ikon dan emoji baru, dan pemilih ikon dengan pencarian.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/core/icons.dart';
import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/category_search.dart';
import 'package:catatku/domain/quick_entry.dart';
import 'package:catatku/ui/sheets/form_parts.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' hide Finder;

Category? _named(Repository r, String name) =>
    r.categories.where((c) => c.name == name).firstOrNull;

void main() {
  test('pengguna lama mendapat kategori dan ikon baru sekali saja', () async {
    final f = newDatabaseFactoryMemory();
    late Database db;
    Future<Repository> open() =>
        Repository.open(() async => db = await f.openDatabase('v8.db'));
    var r = await open();
    await r.removeSamples();
    // Tiru data v1.85: kategori baru belum ada, ikonnya masih yang lama.
    final store = stringMapStoreFactory.store('categories');
    final fresh = Repository(null);
    await migrateCategories(fresh);
    for (final n in ['Hobi & kerajinan', 'Gorengan', 'Royalti & lisensi']) {
      expect(_named(fresh, n), isNotNull, reason: n);
      final c = _named(r, n)!;
      for (final sub in r.childrenOf(c.id).toList()) {
        await store.record(sub.id).delete(db);
      }
      await store.record(c.id).delete(db);
    }
    final old = _named(r, 'Bela diri')!..icon = 'gym';
    // Ikon yang dipilih sendiri dan nama yang diganti tidak disentuh.
    final own = _named(r, 'Ambulans')!..icon = 'heart';
    final renamed = _named(r, 'Alat tani')!
      ..icon = 'tools'
      ..name = 'Alat kebun';
    await r.upsertAll([old, own, renamed]);
    final stamp = old.updatedAt;
    r.settings.extra
      ..remove('catV9')
      ..remove('catV10');
    await r.saveSettings();
    await db.close();

    r = await open();
    expect(_named(r, 'Bela diri')!.icon, 'martial');
    expect(_named(r, 'Bela diri')!.updatedAt, stamp);
    expect(_named(r, 'Ambulans')!.icon, 'heart');
    expect(_named(r, 'Alat kebun')!.icon, 'tools');
    expect(_named(r, 'Alat tani'), isNull);
    expect(_named(r, 'Merajut & menjahit'), isNotNull);
    expect(_named(r, 'Royalti musik & video'), isNotNull);
    expect(_named(r, 'Gorengan'), isNotNull);
    expect(r.rootsOf(TxKind.expense).last.name, 'Lainnya');
    final n = r.categories.length;
    // Dihapus pengguna: tidak muncul lagi.
    await r.remove(_named(r, 'Gorengan')!);
    await db.close();
    r = await open();
    expect(_named(r, 'Gorengan'), isNull);
    expect(r.categories.length, n - 1);
  });

  test('catat cepat mengenali kategori baru', () async {
    final r = Repository(null);
    await seedDefaults(r);
    for (final (text, cat) in [
      ('sate 10 tusuk 25rb', 'Sate & bakaran'),
      ('bakso 15rb', 'Bakso & mi ayam'),
      ('beli gorengan 10rb', 'Gorengan'),
      ('boba 22rb', 'Boba & minuman kekinian'),
      ('sedot wc 300rb', 'Sedot WC & saluran'),
      ('benang rajut 45rb', 'Merajut & menjahit'),
      ('kado pacar 150rb', 'Kado pasangan'),
      ('ganti aki 350rb', 'Aki kendaraan'),
      ('kembang api 50rb', 'Kembang api'),
      ('royalti buku 750rb', 'Royalti buku & tulisan'),
      // Yang sudah dikenal tidak ikut pindah.
      ('ganti oli 60rb', 'Ganti oli'),
      ('beli baju 90rb', 'Baju & celana'),
      ('tiket masuk 25rb', 'Tiket masuk & wisata'),
      ('kursus 200rb', 'Kursus'),
      ('gaji 5jt', 'Gaji'),
    ]) {
      final p = parseQuick(text, r.categories)!;
      expect(r.category(p.categoryId)?.name, cat, reason: text);
    }
    expect(parseQuick('royalti buku 750rb', r.categories)!.kind, TxKind.income);
  });

  test('tiap ikon di pemilih hanya muncul sekali dan bisa dicari', () async {
    expect(categoryIconKeys.toSet(), hasLength(categoryIconKeys.length));
    expect(categoryIconKeys.length, greaterThan(230));
    final r = Repository(null);
    await seedDefaults(r);
    // Setiap ikon kategori bawaan bisa dipilih lagi dari pemilih.
    for (final c in r.categories) {
      expect(categoryIconKeys, contains(c.icon), reason: c.name);
    }
    expect(searchIcons('burung', r.categories).first, 'bird');
    expect(searchIcons('SATE', r.categories).first, 'satay');
    // Lewat kategori yang memakainya.
    expect(searchIcons('tilang', r.categories), contains('scales'));
    expect(searchIcons('zzz', r.categories), isEmpty);
    expect(searchIcons(' ', r.categories), isEmpty);
  });

  group('pemilih ikon', () {
    setUpAll(() async {
      for (final (family, files) in [
        ('Figtree', ['Figtree-400', 'Figtree-600']),
        ('PhosphorRegular', ['PhosphorRegular']),
        ('PhosphorBold', ['PhosphorBold']),
        ('PhosphorFill', ['PhosphorFill']),
      ]) {
        final l = FontLoader(family);
        for (final f in files) {
          final b = File('assets/fonts/$f.ttf').readAsBytesSync();
          l.addFont(Future.value(ByteData.sublistView(b)));
        }
        await l.load();
      }
    });

    for (final style in ['illus', 'emoji']) {
      testWidgets('kelompok dan pencarian ($style)', (t) async {
        t.view
          ..physicalSize = const Size(390, 1000)
          ..devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final r = Repository(null);
        await seedDefaults(r);
        r.settings.iconStyle = style;
        final box = GlobalKey();
        String? picked;
        await t.pumpWidget(
          AppScope(
            repo: r,
            child: MaterialApp(
              theme: buildTheme(Brightness.light),
              home: RepaintBoundary(
                key: box,
                child: Scaffold(
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: IconColorPicker(
                      icons: categoryIconKeys,
                      groups: categoryIconGroups,
                      icon: 'paw',
                      color: palette[2],
                      onIcon: (v) => picked = v,
                      onColor: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        Future<void> shot(String name) async {
          final dir = Platform.environment['SHOT_DIR'];
          if (dir == null) return;
          await t.runAsync(() async {
            for (final e in find.byType(Image).evaluate()) {
              await precacheImage((e.widget as Image).image, e);
            }
            await Future<void>.delayed(const Duration(milliseconds: 300));
          });
          await t.pump();
          await t.runAsync(() async {
            final o =
                box.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final i = await o.toImage(pixelRatio: 2);
            final d = await i.toByteData(format: ui.ImageByteFormat.png);
            File('$dir/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
          });
        }

        // Terbuka di kelompok ikon yang sedang dipakai.
        expect(find.bySemanticsLabel('Kura-kura'), findsOneWidget);
        expect(find.bySemanticsLabel('Sate'), findsNothing);
        await t.tap(find.text('Makan & minum'));
        await t.pumpAndSettle();
        await shot('pemilih-$style');
        await t.tap(find.bySemanticsLabel('Sate'));
        expect(picked, 'satay');
        await t.enterText(find.byType(TextField), 'natal');
        await t.pumpAndSettle();
        await t.tap(find.bySemanticsLabel('Pohon Natal'));
        expect(picked, 'christmas');
        await t.enterText(find.byType(TextField), 'zzz');
        await t.pumpAndSettle();
        expect(find.textContaining('Tidak ada ikon'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  });
}
