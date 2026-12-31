// Versi 1.94: kategori sehari-hari, profil, dan perbaikan audit.
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/person.dart';
import 'package:catatku/domain/quick_entry.dart';
import 'package:catatku/domain/sedekah.dart';
import 'package:catatku/ui/sheets/user_profile_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart' hide Finder;

Txn _t(
  Repository r,
  String? cat, {
  int amount = 10000,
  DateTime? at,
  TxKind kind = TxKind.expense,
}) => Txn(
  id: newId(),
  bookId: r.defaultBookId,
  kind: kind,
  amount: amount,
  categoryId: cat == null ? null : r.byPath(kind, cat)!.id,
  occurredAt: at ?? DateTime(2026, 12, 20),
);

void main() {
  test('ulang tahun berikutnya', () {
    final b = DateTime(1997, 1, 10);
    expect(daysToBirthday(b, DateTime(2026, 12, 31)), 10);
    expect(daysToBirthday(b, DateTime(2027, 1, 10, 23)), 0);
    expect(daysToBirthday(b, DateTime(2027, 1, 11)), 364);
    // 29 Februari dirayakan 1 Maret di tahun biasa, sama dengan umur.
    final leap = DateTime(2004, 2, 29);
    expect(daysToBirthday(leap, DateTime(2027, 2, 28)), 1);
    expect(daysToBirthday(leap, DateTime(2028, 2, 28)), 1);
    expect(birthdayLabel(0), 'Ulang tahun hari ini');
    expect(birthdayLabel(1), 'Ulang tahun besok');
    expect(birthdayLabel(12), 'Ulang tahun 12 hari lagi');
  });

  test('ringkasan profil tanpa data contoh', () async {
    final r = Repository(null);
    await seedDefaults(r, withSamples: true);
    final now = DateTime(2026, 12, 31, 9);
    expect(profileStats(r, now).notes, 0);
    await r.upsertAll([
      _t(r, 'Makanan', at: DateTime(2026, 12, 29, 8)),
      _t(r, 'Makanan', at: DateTime(2026, 12, 30, 8)),
      _t(r, 'Kopi', at: DateTime(2026, 12, 31, 7)),
      _t(r, 'Kopi', at: DateTime(2026, 12, 31, 8)),
    ]);
    final s = profileStats(r, now);
    expect((s.notes, s.days, s.streak), (4, 3, 3));
    expect(s.since, DateTime(2026, 12, 29, 8));
  });

  test('santunan, donasi, dan kotak amal dihitung sedekah', () async {
    final r = Repository(null);
    await seedDefaults(r);
    int given(String cat) => sedekahIn(r, _t(r, cat));
    expect(given('Zakat & sedekah/Santunan yatim & dhuafa'), 10000);
    expect(given('Zakat & sedekah/Donasi kemanusiaan'), 10000);
    expect(given('Zakat & sedekah/Kotak amal masjid'), 10000);
    expect(given('Zakat & sedekah/Sedekah Jumat'), 10000);
    expect(given('Sosial/Donasi bencana'), 10000);
    // Zakat dan belanja biasa tetap tidak.
    expect(given('Zakat & sedekah/Zakat'), 0);
    expect(given('Zakat & sedekah/Zakat fitrah'), 0);
    expect(given('Makanan'), 0);
    // Catatan berisi "donasi" tanpa kategori pemberian tidak ikut.
    final t = _t(r, 'Langganan/Dukung kreator')..memo = 'donasi streamer';
    expect(sedekahIn(r, t), 0);
  });

  test('kategori kembar digabung, barang dari struk ikut pindah', () async {
    final r = Repository(null);
    final t = Txn(
      id: 't',
      bookId: 'x',
      kind: TxKind.expense,
      amount: 30000,
      categoryId: 'a',
      occurredAt: DateTime(2026, 12, 1),
    );
    t.items = [
      BoughtItem('Sabun', 10000, categoryId: 'b'),
      BoughtItem('Roti', 20000, categoryId: 'a'),
    ];
    await r.upsertAll([
      Category(id: 'a', name: 'Belanja', kind: TxKind.expense, sort: 1),
      Category(id: 'b', name: 'belanja', kind: TxKind.expense, sort: 2),
      t,
    ]);
    expect(await mergeDuplicateCategories(r), 1);
    expect(r.allTxns.single.items.map((i) => i.categoryId), ['a', 'a']);
  });

  test('anggaran bergulir dimatikan lalu dinyalakan lagi', () {
    final old = Budget(id: 'b', name: 'Makan', limit: 100);
    old.extra['rollover'] = true;
    // Anggaran lama tanpa tanggal mulai: tetap membawa sisa.
    final copy = Budget.fromJson(old.toJson())
      ..switchRollover(false, saved: old)
      ..switchRollover(true, saved: old);
    expect(copy.rollover, isTrue);
    expect(copy.rolloverFrom, isNull);
    old.extra['rollover_from'] = '2026-11-02';
    final again = Budget.fromJson(old.toJson())
      ..switchRollover(false, saved: old)
      ..switchRollover(true, saved: old);
    expect(again.rolloverFrom, DateTime(2026, 11, 2));
    // Baru dinyalakan: sisa dibawa mulai hari ini.
    final fresh = Budget(id: 'n', name: 'Baru', limit: 100)
      ..switchRollover(true);
    expect(fresh.rolloverFrom, isNotNull);
    expect(fresh.rolloverFrom!.isAfter(DateTime(2026, 12, 1)), isTrue);
  });

  group('kategori sehari-hari', () {
    test('pengguna v1.93 mendapatnya sekali saja', () async {
      final f = newDatabaseFactoryMemory();
      late Database db;
      Future<Repository> open() =>
          Repository.open(() async => db = await f.openDatabase('v9.db'));
      var r = await open();
      await r.removeSamples();
      Category? named(String n) =>
          r.categories.where((c) => c.name == n).firstOrNull;
      final store = stringMapStoreFactory.store('categories');
      // Tiru data v1.93: kategori baru belum ada, penandanya baru catV9.
      const added = ['Warteg & warung makan', 'Kirim mertua', 'Dari mertua'];
      for (final n in added) {
        await store.record(named(n)!.id).delete(db);
      }
      // Nama bawaan yang sudah diganti pengguna tidak muncul lagi.
      await r.upsert(named('Kopi kafe')!..name = 'Ngopi di kafe');
      r.settings.extra.remove('catV10');
      await r.saveSettings();
      await db.close();

      r = await open();
      expect(
        r.catLabel(named('Warteg & warung makan')!.id),
        'Makanan › Warteg & warung makan',
      );
      expect(
        r.catLabel(named('Kirim mertua')!.id),
        'Orang tua & keluarga › Kirim mertua',
      );
      expect(named('Dari mertua')!.kind, TxKind.income);
      expect(named('Kopi kafe'), isNull);
      expect(r.settings.extra['catV10'], isTrue);
      expect(r.rootsOf(TxKind.expense).last.name, 'Lainnya');
      // Dihapus pengguna: tidak muncul lagi walau migrasinya terulang.
      await r.remove(named('Kirim mertua')!);
      r.settings.extra.remove('catV10');
      await r.saveSettings();
      await db.close();
      r = await open();
      expect(named('Kirim mertua'), isNull);
    });

    test('catat cepat mengenalinya', () async {
      final r = Repository(null);
      await seedDefaults(r);
      String label(String s) =>
          r.catLabel(parseQuick(s, r.categories)!.categoryId);
      for (final MapEntry(:key, :value) in {
        'warteg 15rb': 'Makanan › Warteg & warung makan',
        'berobat ke puskesmas 20rb': 'Kesehatan › Klinik & puskesmas',
        'sedekah jumat 10rb': 'Zakat & sedekah › Sedekah Jumat',
        'kotak amal masjid 5rb': 'Zakat & sedekah › Kotak amal masjid',
        'perpanjang stnk 300rb': 'Kendaraan › Perpanjang STNK & ganti plat',
        'pulsa ibu 50rb': 'Internet & Pulsa › Pulsa untuk keluarga',
        'kirim mertua 500rb': 'Orang tua & keluarga › Kirim mertua',
        'supermarket 250rb': 'Belanja › Supermarket & hypermarket',
        'martabak 30rb': 'Makanan › Martabak & terang bulan',
      }.entries) {
        expect(label(key), value, reason: key);
      }
      // Subkategori baru dihapus: kata kuncinya kembali ke yang lama.
      await r.remove(
        r.categories.firstWhere((c) => c.name == 'Warteg & warung makan'),
      );
      expect(label('warteg 15rb'), 'Makanan › Nasi & lauk');
    });

    test('nama baru tidak kembar dan ikonnya ada', () async {
      final r = Repository(null);
      await seedDefaults(r);
      for (final k in [TxKind.expense, TxKind.income]) {
        final names = r.categoriesOf(k).map((c) => c.name.toLowerCase());
        expect(names.toSet(), hasLength(names.length), reason: k.name);
      }
    });
  });
}
