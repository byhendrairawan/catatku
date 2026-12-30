// Peringatan belanja: batas dari pemasukan, lonjakan, dan sewa beberapa bulan.
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/assistant.dart';
import 'package:catatku/domain/budget_alert.dart';
import 'package:catatku/domain/spend_watch.dart';
import 'package:catatku/platform/backup.dart';
import 'package:catatku/platform/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  late Repository r;
  final now = DateTime(2026, 12, 20, 12);
  var n = 0;
  String money(int v) => 'Rp$v';

  Future<Txn> add(
    DateTime at,
    int amount, {
    String? cat,
    bool income = false,
  }) async {
    final kind = income ? TxKind.income : TxKind.expense;
    final t = Txn(
      id: 't${n++}',
      bookId: r.books.first.id,
      kind: kind,
      amount: amount,
      categoryId: cat == null ? null : r.byPath(kind, cat)!.id,
      occurredAt: at,
    );
    await r.upsert(t);
    return t;
  }

  Future<void> month(int m, {int income = 5000000, int coffee = 0}) async {
    await add(DateTime(2026, m), income, income: true);
    for (var i = 0; i < 5; i++) {
      await add(DateTime(2026, m, 2 + i), 500000, cat: 'Makanan/Beras');
    }
    if (coffee > 0) await add(DateTime(2026, m, 8), coffee, cat: 'Kopi');
  }

  WatchItem of(WatchGroup g, [DateTime? at]) =>
      spendWatch(r, at ?? now).firstWhere((x) => x.group == g);

  setUpAll(() => initializeDateFormatting('id_ID'));
  setUp(() async {
    r = await Repository.open(
      () => newDatabaseFactoryMemory().openDatabase('t.db'),
    );
    for (final t in [...r.allTxns, ...r.recurring]) {
      await r.remove(t);
    }
  });

  test('ngopi lewat batas, dengan jumlah kali yang cukup', () async {
    await month(11);
    for (var i = 0; i < 10; i++) {
      await add(DateTime(2026, 12, 1 + i), 25000, cat: 'Kopi/Kopi kafe');
    }
    // Tepat 5% belum lewat.
    expect(of(WatchGroup.coffee).level, WatchLevel.ok);
    for (var i = 0; i < 2; i++) {
      await add(DateTime(2026, 12, 11 + i), 25000, cat: 'Kopi');
    }
    var x = of(WatchGroup.coffee);
    expect(x.level, WatchLevel.high);
    expect(x.title, 'Pengeluaran ngopimu sudah tinggi');
    expect(
      x.why(money),
      'Rp300000 bulan ini, 6% dari pemasukan. Batas wajarnya 5%.',
    );
    expect(x.tip(money), contains('cukup 10 kali'));
    expect(x.categoryId, r.byPath(TxKind.expense, 'Kopi')!.id);
    await add(DateTime(2026, 12, 14), 75000, cat: 'Kopi');
    x = of(WatchGroup.coffee);
    expect(x.title, 'Pengeluaran ngopimu sudah sangat tinggi');
    // Catatan bertanggal nanti belum dihitung.
    await add(DateTime(2026, 12, 28), 900000, cat: 'Kopi');
    expect(of(WatchGroup.coffee).spent, 375000);
  });

  test('kos dibanding pemasukan, batasnya bisa diubah', () async {
    await month(11);
    await add(DateTime(2026, 12, 1), 2000000, cat: 'Rumah/Sewa kos/kontrakan');
    final x = of(WatchGroup.rent);
    expect(x.title, 'Kosmu terlalu mahal untuk pemasukanmu');
    expect(x.goal, 1500000);
    expect(spendWatch(r, now).first.group, WatchGroup.rent);
    r.settings.watchLimits = {'rent': 40};
    expect(of(WatchGroup.rent).warn, isFalse);
    r.settings.watchLimits = {'rent': 0};
    expect(of(WatchGroup.rent).warn, isFalse);
  });

  test('sewa beberapa bulan dibagi rata', () async {
    await month(11);
    const kos = 'Rumah/Sewa kos/kontrakan';
    await add(DateTime(2026, 12, 1), 4500000, cat: kos);
    expect(of(WatchGroup.rent).level, WatchLevel.severe);
    r.settings.rentMonths = 6;
    expect(of(WatchGroup.rent).spent, 750000);
    expect(of(WatchGroup.rent).warn, isFalse);
    r.settings.rentMonths = 0;
    // Pembayaran sebelumnya tiga bulan lalu.
    final before = await add(DateTime(2026, 9, 1), 4500000, cat: kos);
    expect(of(WatchGroup.rent).months, 3);
    expect(of(WatchGroup.rent).warn, isFalse);
    // 31 Oktober ke 1 Desember tetap sebulan.
    await r.upsert(before..occurredAt = DateTime(2026, 10, 31));
    expect(of(WatchGroup.rent).months, 1);
    await r.remove(before);
    await r.upsert(
      RecurringRule(
        id: 'kos',
        bookId: r.books.first.id,
        amount: 4500000,
        categoryId: r.byPath(TxKind.expense, kos)!.id,
        frequency: Frequency.year,
        nextDate: DateTime(2027, 12),
      ),
    );
    expect(of(WatchGroup.rent).months, 12);
  });

  test('sewa melebihi pemasukan tidak dinilai sebelum jelas', () async {
    await month(11);
    await add(DateTime(2026, 12, 1), 12000000, cat: 'Rumah/Sewa kos/kontrakan');
    expect(of(WatchGroup.rent).warn, isFalse);
    r.settings.rentMonths = 1;
    expect(of(WatchGroup.rent).warn, isTrue);
  });

  test('melonjak dari kebiasaan walau masih di bawah batas', () async {
    await month(10, coffee: 60000);
    await month(11, coffee: 60000);
    await add(DateTime(2026, 12, 3), 100000, cat: 'Kopi');
    // Naiknya baru 40 ribu.
    expect(of(WatchGroup.coffee).warn, isFalse);
    await add(DateTime(2026, 12, 4), 60000, cat: 'Kopi');
    final x = of(WatchGroup.coffee);
    expect(x.warn, isTrue);
    expect(x.byIncome, isFalse);
    expect(x.why(money), contains('biasanya sekitar Rp60000'));
  });

  test('pemasukan yang belum lengkap tidak dijadikan patokan', () async {
    await add(DateTime(2026, 12, 1), 100000, income: true);
    await add(DateTime(2026, 12, 2), 300000, cat: 'Kopi');
    expect(of(WatchGroup.coffee).income, 0);
    expect(watchWarnings(r, now), isEmpty);
  });

  test('bulan tanpa pemasukan tidak mengecilkan patokan', () async {
    await add(DateTime(2026, 10, 1), 4000000, cat: 'Makanan/Beras');
    await month(11);
    expect(of(WatchGroup.coffee).income, 5000000);
  });

  test('belanja bulanan, usaha, dan uang kantor tidak ikut', () async {
    await month(11);
    await add(DateTime(2026, 12, 2), 2000000, cat: 'Belanja/Belanja bulanan');
    await r.upsert(Book(id: 'usaha', name: 'Toko')..business = true);
    final shop = await add(DateTime(2026, 12, 3), 2000000, cat: 'Kopi');
    await r.upsert(shop..bookId = 'usaha');
    final office = await add(DateTime(2026, 12, 3), 2000000, cat: 'Kopi');
    await r.upsert(office..reimburse = 1);
    expect(watchWarnings(r, now), isEmpty);
    expect(watchWarning(r, shop, now, money), isNull);
  });

  test('pesan setelah mencatat hanya untuk jenis itu', () async {
    await month(11);
    final kopi = await add(DateTime(2026, 12, 3), 400000, cat: 'Kopi');
    final beras = await add(DateTime(2026, 12, 3), 40000, cat: 'Makanan/Beras');
    expect(watchWarning(r, kopi, now, money), contains('ngopimu'));
    expect(watchWarning(r, beras, now, money), isNull);
    expect(
      Assistant(r, now: now).tips().join(),
      contains('ngopimu sudah sangat tinggi'),
    );
  });

  test('notifikasi sekali, muncul lagi saat makin parah', () async {
    await month(11);
    final t = await add(DateTime(2026, 12, 3), 300000, cat: 'Kopi');
    final first = watchAlerts(r, now, money);
    final (fresh, seen) = newBudgetAlerts(first, const <String>[]);
    expect(fresh, hasLength(1));
    expect(newBudgetAlerts(first, seen).$2, isNull);
    await r.upsert(t..amount = 500000);
    final (worse, _) = newBudgetAlerts(watchAlerts(r, now, money), seen);
    expect(worse.single.title, contains('sangat tinggi'));

    final today = DateTime.now();
    await add(DateTime(today.year, today.month), 5000000, income: true);
    r.settings.extra['watch_shown'] = <String>[];
    await add(today, 1000000, cat: 'Kopi');
    final shown = <String>[];
    Future<void> show(String k, String a, String b) async => shown.add(k);
    await notifyWatch(r, show: show);
    await notifyWatch(r, show: show);
    expect(shown.where((k) => k.startsWith('watch:coffee')), hasLength(1));
  });

  test('batas ikut cadangan, isi yang aneh dilewati', () {
    final s = Settings()
      ..watchLimits = {'coffee': 10}
      ..rentMonths = 12;
    final back = Settings();
    applyPortableSettings(back, portableSettings(s));
    expect(back.watchLimits, {'coffee': 10});
    expect(back.rentMonths, 12);
    applyPortableSettings(back, {
      'watch_limits': {'coffee': 'x'},
      'rent_months': 99,
    });
    expect(back.rentMonths, 12);
  });
}
