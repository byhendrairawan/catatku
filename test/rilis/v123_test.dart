// Tes cadangan berdata besar butuh sekitar 30 detik di mesin yang sibuk.
@Timeout(Duration(minutes: 2))
library;

import 'dart:math';

import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/net_worth.dart';
import 'package:catatku/platform/backup.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

/// Membuat [n] transaksi acak yang memakai banyak fitur sekaligus
/// (split, mata uang asing, reimburse, tag, transfer, arsip, bookmark).
List<Txn> bulk(Repository r, int n, {int seed = 1, String prefix = 'x'}) {
  final rnd = Random(seed);
  final ex = r.categoriesOf(TxKind.expense);
  final inc = r.categoriesOf(TxKind.income);
  final acc = r.accounts;
  final now = DateTime.now();
  return [
    for (var i = 0; i < n; i++)
      () {
        final kind = TxKind.values[rnd.nextInt(TxKind.values.length)];
        final t = Txn(
          id: '$prefix$i',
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
              ? acc[rnd.nextInt(acc.length)].id
              : null,
          occurredAt: now.subtract(
            Duration(minutes: rnd.nextInt(60 * 24 * 365 * 3)),
          ),
          memo: i % 7 == 0 ? 'makan #kantor $i' : '',
          bookmarked: i % 11 == 0,
          reimburse: kind == TxKind.expense && i % 13 == 0 ? 1 : 0,
        );
        if (kind == TxKind.expense && i % 17 == 0) {
          t.splits = [
            TxSplit(ex[0].id, t.amount ~/ 2),
            TxSplit(ex[1].id, t.amount - t.amount ~/ 2),
          ];
        }
        if (i % 19 == 0) {
          t.extra
            ..['fx_currency'] = 'USD'
            ..['fx_amount'] = 12.5;
        }
        if (i % 23 == 0) t.extra['archived'] = true;
        return t;
      }(),
  ];
}

Json clean(Entity e) => e.toJson()
  ..remove('updated_at')
  ..remove('dirty');

void main() {
  group('cadangan lalu pulihkan dengan data besar', () {
    test('semua data dan saldo sama persis di perangkat baru', () async {
      final src = Repository(null);
      await seedDefaults(src, withSamples: true);
      await src.removeSamples();
      await src.upsertAll(bulk(src, 20000));
      // Beberapa yang dihapus tidak ikut ke cadangan.
      for (final t in src.allTxns.take(50).toList()) {
        await src.remove(t);
      }

      final text = exportJson(src);
      final f = newDatabaseFactoryMemory();
      final dst = await Repository.open(() => f.openDatabase('baru.db'));
      expect(dst.isPristine, isTrue);
      await dst.restoreBackup(parseBackup(text));

      for (final t in dataTables) {
        final a = {for (final e in src.all(t)) e.id: clean(e)};
        final b = {for (final e in dst.all(t)) e.id: clean(e)};
        expect(b.keys.toSet(), a.keys.toSet(), reason: t);
        for (final id in a.keys) {
          expect(b[id], a[id], reason: '$t/$id');
        }
      }
      for (final a in src.accounts) {
        expect(dst.balanceOf(dst.account(a.id)!), src.balanceOf(a));
      }

      // Tetap utuh setelah aplikasi dibuka ulang dari penyimpanan.
      final again = await Repository.open(() => f.openDatabase('baru.db'));
      expect(again.allTxns.length, src.allTxns.length);
      for (final a in src.accounts) {
        expect(again.balanceOf(again.account(a.id)!), src.balanceOf(a));
      }
    });

    test('memulihkan dua kali tidak menggandakan data', () async {
      final src = Repository(null);
      await seedDefaults(src);
      await src.upsertAll(bulk(src, 500));
      final text = exportJson(src);
      final dst = Repository(null);
      await seedDefaults(dst);
      await dst.restoreBackup(parseBackup(text));
      await dst.restoreBackup(parseBackup(text));
      expect(dst.allTxns.length, src.allTxns.length);
    });
  });

  group('membersihkan data terhapus lama', () {
    Future<Repository> repo() async {
      final f = newDatabaseFactoryMemory();
      final r = await Repository.open(() => f.openDatabase('t.db'));
      await r.removeSamples();
      return r;
    }

    Txn txn(Repository r, String id, {String? rule}) => Txn(
      id: id,
      bookId: r.books.first.id,
      kind: TxKind.expense,
      amount: 1000,
      occurredAt: DateTime.now(),
      recurringId: rule,
    );

    test('hanya yang lama, terhapus, dan sudah terkirim', () async {
      final r = await repo();
      r.settings.extra['sync_used'] = true;
      final old = DateTime.now().toUtc().subtract(const Duration(days: 120));
      final list = [
        txn(r, 'lama-terkirim')
          ..deleted = true
          ..updatedAt = old,
        txn(r, 'lama-belum-terkirim')
          ..deleted = true
          ..updatedAt = old,
        txn(r, 'baru-terhapus')..deleted = true,
        txn(r, 'lama-hidup')..updatedAt = old,
        txn(r, 'lama-berulang', rule: 'r1')
          ..deleted = true
          ..updatedAt = old,
      ];
      await r.upsertAll(list, touch: false);
      for (final id in ['lama-terkirim', 'lama-berulang', 'lama-hidup']) {
        await r.markClean(tTxns, {id: old});
      }
      final n = await r.purgeTombstones();
      expect(n, 1);
      expect(r.byId(tTxns, 'lama-terkirim'), isNull);
      for (final id in [
        'lama-belum-terkirim',
        'baru-terhapus',
        'lama-hidup',
        'lama-berulang',
      ]) {
        expect(r.byId(tTxns, id), isNotNull, reason: id);
      }
    });

    test('tanpa sinkron, status terkirim tidak diperlukan', () async {
      final r = await repo();
      final old = DateTime.now().toUtc().subtract(const Duration(days: 120));
      await r.upsert(
        txn(r, 'a')
          ..deleted = true
          ..updatedAt = old,
        touch: false,
      );
      expect(await r.purgeTombstones(), 1);
      expect(r.byId(tTxns, 'a'), isNull);
    });

    test('terhapus juga dari penyimpanan', () async {
      final f = newDatabaseFactoryMemory();
      final r = await Repository.open(() => f.openDatabase('p.db'));
      final old = DateTime.now().toUtc().subtract(const Duration(days: 200));
      await r.upsert(
        txn(r, 'z')
          ..deleted = true
          ..updatedAt = old,
        touch: false,
      );
      // Dibuka ulang: pembersihan berjalan otomatis saat memuat.
      final again = await Repository.open(() => f.openDatabase('p.db'));
      expect(again.byId(tTxns, 'z'), isNull);
      final third = await Repository.open(() => f.openDatabase('p.db'));
      expect(third.byId(tTxns, 'z'), isNull);
    });
  });

  group('tetap ringan dengan data besar', () {
    test('txnsBetween sama dengan penyaringan biasa', () async {
      final r = Repository(null);
      await seedDefaults(r);
      await r.upsertAll(bulk(r, 5000, seed: 3));
      final now = DateTime.now();
      for (final (a, b) in [
        (DateTime(now.year, now.month, 1), now),
        (DateTime(now.year - 1, 1, 1), DateTime(now.year - 1, 12, 31)),
        (DateTime(now.year, now.month, now.day), now),
        (DateTime(2000), DateTime(2001)),
      ]) {
        final range = DateRange(a, b);
        final want = r.txns.where((t) => range.contains(t.occurredAt));
        expect(
          r.txnsBetween(a, b).map((t) => t.id).toList(),
          want.map((t) => t.id).toList(),
        );
      }
    });

    test('kekayaan bersih sama dengan hitungan per akun', () async {
      final r = Repository(null);
      await seedDefaults(r, withSamples: true);
      await r.upsertAll(bulk(r, 3000, seed: 5));
      final now = DateTime.now();
      final got = netWorthHistory(r.accounts, r.allTxns, now);
      for (var i = 0; i < 12; i++) {
        // Hari ini dihitung sampai malam, sama seperti saldo dompet.
        final end = i == 11
            ? DateTime(now.year, now.month, now.day, 23, 59, 59)
            : DateTime(
                now.year,
                now.month - 11 + i + 1,
                1,
              ).subtract(const Duration(seconds: 1));
        final upTo = r.allTxns.where((t) => !t.occurredAt.isAfter(end));
        final want = r.accounts.fold(0, (s, a) => s + accountBalance(a, upTo));
        expect(got[i].$2, want, reason: 'bulan ke-$i');
      }
    });

    test('20 ribu transaksi: hitungan Beranda dan statistik cepat', () async {
      final r = Repository(null);
      await seedDefaults(r);
      await r.upsertAll(bulk(r, 20000, seed: 7));
      final now = DateTime.now();
      final sw = Stopwatch()..start();
      for (var i = 0; i < 5; i++) {
        await r.upsert(r.allTxns.first..memo = 'ubah $i');
        r.txnsBetween(DateTime(now.year, now.month - 1, 1), now);
        netWorthHistory(r.accounts, r.allTxns, now);
        noSpend(r.txns, now);
      }
      // Batas longgar (mesin CI lambat); sebelumnya puluhan detik di mode uji.
      expect(sw.elapsed, lessThan(const Duration(seconds: 10)));
    });
  });
}
