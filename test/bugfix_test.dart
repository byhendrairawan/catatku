import 'package:catatku/data/business_ops.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/extras.dart';
import 'package:catatku/platform/sync.dart';
import 'package:catatku/ui/screens/settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tes regresi untuk bug yang ditemukan saat bug hunt v1.8.
void main() {
  group('tagihan berulang di beberapa perangkat', () {
    RecurringRule rule() => RecurringRule(
      id: 'listrik',
      bookId: 'b',
      amount: 250000,
      nextDate: DateTime(2026, 11, 20),
    );

    test(
      'id transaksi sama di dua perangkat (tidak dobel setelah sinkron)',
      () {
        final a = dueRecurring(rule(), DateTime(2026, 12, 25));
        final b = dueRecurring(rule(), DateTime(2026, 12, 25));
        expect(a, hasLength(2));
        expect(a.map((t) => t.id), b.map((t) => t.id));
        expect(a[0].id, isNot(a[1].id));
      },
    );

    test(
      'waktu ubah = waktu jadwal, jadi suntingan pengguna selalu menang',
      () {
        final t = dueRecurring(rule(), DateTime(2026, 11, 20)).single;
        expect(t.updatedAt.isBefore(DateTime.now().toUtc()), isTrue);
        expect(t.updatedAt, DateTime(2026, 11, 20, 8).toUtc());
      },
    );

    test('transaksi yang sudah ada/dihapus tidak dibuat ulang', () async {
      final r = Repository(null);
      await seedDefaults(r);
      final rr = rule()
        ..bookId = r.books.first.id
        ..nextDate = DateTime(2026, 10, 20);
      final first = dueRecurring(
        RecurringRule.fromJson(rr.toJson()),
        DateTime.now(),
      ).first;
      // Perangkat lain sudah membuat lalu pengguna menghapusnya.
      first.deleted = true;
      await r.upsert(first);
      await r.upsert(rr);
      r.runRecurring();
      await Future<void>.delayed(Duration.zero);
      final live = r.allTxns.where((t) => t.recurringId == 'listrik');
      expect(live.any((t) => t.id == first.id), isFalse);
      expect(live, isNotEmpty);
    });
  });

  group('hapus data contoh', () {
    test('saldo awal yang diisi pengguna tidak ikut dinolkan', () async {
      final r = Repository(null);
      await seedDefaults(r, withSamples: true);
      final mine = Account(
        id: 'mine',
        name: 'Tabungan saya',
        initialBalance: 12000000,
      )..extra['own_balance'] = true;
      await r.upsert(mine);
      await r.removeSamples();
      expect(r.account('mine')!.initialBalance, 12000000);
      expect(
        r.accounts
            .where((a) => a.id != 'mine')
            .every((a) => a.initialBalance == 0),
        isTrue,
      );
    });

    test('data lama tanpa penanda: hanya nilai contoh yang dikenali', () {
      expect(
        isSampleBalance(Account(id: 'a', name: 'x', initialBalance: 3500000)),
        isTrue,
      );
      expect(
        isSampleBalance(Account(id: 'b', name: 'y', initialBalance: 1234567)),
        isFalse,
      );
    });
  });

  test(
    'pulihkan cadangan ke perangkat baru tidak mencampur data contoh',
    () async {
      final src = Repository(null);
      await seedDefaults(src);
      await src.upsert(
        Txn(
          id: 't1',
          bookId: src.books.first.id,
          kind: TxKind.expense,
          amount: 20000,
          accountId: src.accounts.first.id,
          occurredAt: DateTime(2026, 12, 1),
        ),
      );
      final backup = exportJson(src);

      final fresh = Repository(null);
      await seedDefaults(fresh, withSamples: true);
      expect(fresh.hasSamples, isTrue);
      await fresh.restoreBackup(parseBackup(backup));
      expect(fresh.hasSamples, isFalse);
      expect(
        fresh.accounts.map((a) => a.id).toSet(),
        src.accounts.map((a) => a.id).toSet(),
      );
      expect(fresh.allTxns.single.id, 't1');
      expect(fresh.balanceOf(fresh.accounts.first), -20000);
    },
  );

  test('menghapus pembayaran nota mengembalikan sisa tagihan', () async {
    final r = Repository(null);
    await seedDefaults(r);
    final biz = await enableBusiness(r);
    final inv = Invoice(
      id: 'i1',
      bookId: biz.id,
      number: 'INV-1',
      date: DateTime(2026, 12, 3),
      lines: [InvoiceLine(name: 'Jasa', qty: 1, price: 100000)],
    );
    await saveInvoice(r, inv, payNow: 100000, accountId: r.accounts.first.id);
    expect(r.invoice('i1')!.settled, isTrue);
    final pay = r.allTxns.singleWhere((t) => t.invoiceId == 'i1');
    await r.remove(pay);
    await r.syncInvoicePaid(pay.invoiceId);
    expect(r.invoice('i1')!.paid, 0);
    expect(r.invoice('i1')!.remaining, 100000);
  });

  test(
    'buku terpilih yang dihapus tidak lagi jadi tujuan catatan baru',
    () async {
      final r = Repository(null);
      await seedDefaults(r);
      final extra = Book(id: 'x', name: 'Proyek', sort: 9);
      await r.upsert(extra);
      r.settings.selectedBookId = 'x';
      await r.remove(extra);
      expect(r.defaultBookId, isNot('x'));
      expect(r.txns, r.allTxns);
    },
  );

  group('catat cepat', () {
    late List<Category> cats;
    setUp(() async {
      final r = Repository(null);
      await seedDefaults(r);
      cats = r.categories;
    });
    test('angka bersatuan dipilih, bukan angka terakhir', () {
      expect(parseQuick('makan 25rb 2 orang', cats)!.amount, 25000);
      expect(parseQuick('bensin 50000 km 12000', cats)!.amount, 50000);
      expect(parseQuick('pulsa 0812 50rb', cats)!.amount, 50000);
    });
  });

  group('tarik data sinkron per halaman', () {
    test('filter lanjut memakai (server_ts, tbl, id)', () {
      const k = PullKey('2026-12-06T10:00:00.5+00:00', 'transactions', 'abc');
      expect(
        k.filter,
        'server_ts.gt."2026-12-06T10:00:00.5+00:00",'
        'and(server_ts.eq."2026-12-06T10:00:00.5+00:00",tbl.gt.transactions),'
        'and(server_ts.eq."2026-12-06T10:00:00.5+00:00",tbl.eq.transactions,id.gt.abc)',
      );
    });
    test('mulai 2 menit sebelum kursor', () {
      expect(pullStart(null), isNull);
      expect(
        DateTime.parse(pullStart('2026-12-06T10:00:00+00:00')!),
        DateTime.utc(2026, 12, 6, 9, 58),
      );
    });
  });
}
