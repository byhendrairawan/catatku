// Celengin tetap cepat setelah bertahun-tahun dipakai: 50.000 catatan
// (kira-kira 15 catatan sehari selama 9 tahun), sebagian dengan barang struk.
import 'dart:math';

import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/anomaly.dart';
import 'package:catatku/domain/bot_summary.dart';
import 'package:catatku/domain/month.dart';
import 'package:catatku/domain/data_health.dart';
import 'package:catatku/domain/price_watch.dart';
import 'package:catatku/domain/txn_filter.dart';
import 'package:catatku/platform/backup.dart';
import 'package:flutter_test/flutter_test.dart';

List<Txn> _bulk(Repository r, int n) {
  final rnd = Random(3);
  final ex = r.categoriesOf(TxKind.expense);
  final inc = r.categoriesOf(TxKind.income);
  final acc = r.accounts;
  final now = DateTime.now();
  const items = ['Beras 5kg', 'Minyak goreng', 'Telur', 'Gula', 'Sabun'];
  return [
    for (var i = 0; i < n; i++)
      () {
        final kind = i % 10 == 0
            ? TxKind.income
            : i % 25 == 0
            ? TxKind.transfer
            : TxKind.expense;
        final t = Txn(
          id: 'p$i',
          bookId: r.books.first.id,
          kind: kind,
          amount: 1000 + rnd.nextInt(500000),
          categoryId: switch (kind) {
            TxKind.expense => ex[rnd.nextInt(ex.length)].id,
            TxKind.income => inc[rnd.nextInt(inc.length)].id,
            TxKind.transfer => null,
          },
          accountId: acc[rnd.nextInt(acc.length)].id,
          toAccountId: kind == TxKind.transfer
              ? acc[(rnd.nextInt(acc.length - 1) + 1) % acc.length].id
              : null,
          occurredAt: now.subtract(
            Duration(minutes: rnd.nextInt(60 * 24 * 365 * 9)),
          ),
          memo: i % 7 == 0 ? 'makan siang kantor $i' : '',
        );
        if (kind == TxKind.expense && i % 20 == 0) {
          t.items = [
            for (var k = 0; k < 3; k++)
              BoughtItem(
                items[rnd.nextInt(items.length)],
                10000 + rnd.nextInt(90000),
              ),
          ];
        }
        return t;
      }(),
  ];
}

void main() {
  test('50.000 catatan: hitungan utama tetap cepat', () async {
    final r = Repository(null);
    await seedDefaults(r);
    var sw = Stopwatch()..start();
    await r.upsertAll(_bulk(r, 50000));
    final load = sw.elapsed;
    final now = DateTime.now();
    final times = <String, Duration>{};
    void time(String name, void Function() f) {
      sw = Stopwatch()..start();
      f();
      times[name] = sw.elapsed;
    }

    time('saldo semua dompet', () {
      for (final a in r.accounts) {
        r.balanceToday(a);
      }
    });
    time('bulan ini', () => currentMonthInsight(r, now));
    time('riwayat sebulan', () {
      r.txnsBetween(DateTime(now.year, now.month - 1, 1), now);
    });
    time('cari "kantor"', () {
      final q = TxnQuery(r, 'kantor');
      r.allTxns.where(q.matches).length;
    });
    time('cari nama barang', () {
      final q = TxnQuery(r, 'minyak');
      r.allTxns.where(q.matches).length;
    });
    time('penjaga catatan', () => findOdd(r, now));
    time('harga barang naik', () => priceRises(r, now));
    time('kesehatan data', () => findBroken(r));
    time('ringkasan bot', () => buildBotSummary(r, now));
    sw = Stopwatch()..start();
    final b = await exportBytes(r);
    times['cadangan'] = sw.elapsed;
    expect(b.length, greaterThan(1000000));

    // ignore: avoid_print
    print(
      'muat ${load.inMilliseconds} ms; '
      '${times.entries.map((e) => '${e.key} ${e.value.inMilliseconds} ms').join('; ')}',
    );
    // Batas longgar untuk mesin CI yang lambat. Di laptop biasa tiap hitungan
    // jauh di bawah satu detik.
    expect(load, lessThan(const Duration(seconds: 20)));
    for (final e in times.entries) {
      expect(e.value, lessThan(const Duration(seconds: 5)), reason: e.key);
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
