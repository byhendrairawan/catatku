import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/quick_entry.dart';
import 'package:catatku/domain/net_worth.dart';
import 'package:catatku/domain/zakat.dart';
import 'package:catatku/domain/credit_card.dart';
import 'package:catatku/domain/csv_text.dart';
import 'package:catatku/domain/receipt.dart';
import 'package:flutter_test/flutter_test.dart';

Txn tx(
  TxKind k,
  int amt, {
  String acc = 'a',
  String? cat,
  DateTime? at,
  String memo = '',
}) => Txn(
  id: newId(),
  bookId: 'b',
  kind: k,
  amount: amt,
  accountId: acc,
  categoryId: cat,
  occurredAt: at ?? DateTime(2026, 12, 3, 10),
  memo: memo,
);

void main() {
  final cats = [
    Category(id: 'food', name: 'Makanan'),
    Category(id: 'trans', name: 'Transportasi'),
    Category(id: 'other', name: 'Lainnya'),
    Category(id: 'gaji', name: 'Gaji', kind: TxKind.income),
    Category(id: 'bp', name: 'Bonus penjualan', kind: TxKind.income),
  ];

  group('catat cepat', () {
    test('makan siang 25rb', () {
      final p = parseQuick('makan siang 25rb', cats)!;
      expect(p.kind, TxKind.expense);
      expect(p.amount, 25000);
      expect(p.categoryId, 'food');
      expect(p.memo, 'makan siang');
    });
    test('gaji 8jt jadi pemasukan', () {
      final p = parseQuick('gaji 8jt', cats)!;
      expect(p.kind, TxKind.income);
      expect(p.amount, 8000000);
      expect(p.categoryId, 'gaji');
    });
    test('desimal dan nama kategori', () {
      final p = parseQuick('bonus penjualan 1,5jt', cats)!;
      expect(p.amount, 1500000);
      expect(p.categoryId, 'bp');
    });
    test(
      'angka bertitik',
      () => expect(parseQuick('bensin 50.000', cats)!.amount, 50000),
    );
    test('tanpa angka = null', () => expect(parseQuick('makan', cats), isNull));
    test('M = miliar, jt = juta (sama dengan tampilan ringkas)', () {
      expect(parseQuick('jual rumah 1,2M', cats)!.amount, 1200000000);
      expect(parseQuick('modal 5m', cats)!.amount, 5000000000);
      expect(parseQuick('modal 2 miliar', cats)!.amount, 2000000000);
      expect(parseQuick('laptop 5jt', cats)!.amount, 5000000);
      expect(parseQuick('laptop 5 juta', cats)!.amount, 5000000);
    });
    test('beberapa transaksi sekaligus', () {
      final l = parseQuickMany('makan siang 25rb, parkir 2rb\ngaji 8jt', cats);
      expect(l.map((p) => p.amount), [25000, 2000, 8000000]);
      expect(l.last.kind, TxKind.income);
      // koma desimal tidak memecah
      expect(
        parseQuickMany('bonus 1,5jt dan kopi 18rb', cats).map((p) => p.amount),
        [1500000, 18000],
      );
      expect(
        parseQuickMany('makan dan minum 50rb', cats).single.memo,
        'makan minum',
      );
    });
  });

  test('tag dari catatan', () {
    expect(tagsOf('kopi #Kantor bareng #tim-a'), ['kantor', 'tim-a']);
  });

  test('split dihitung per kategori', () {
    final t = tx(TxKind.expense, 100000, cat: 'food')
      ..splits = [TxSplit('food', 60000), TxSplit('trans', 40000)];
    expect(byCategory([t], TxKind.expense), {'food': 60000, 'trans': 40000});
    final j = Txn.fromJson(t.toJson());
    expect(j.splits.length, 2);
  });

  test('reimburse tidak dihitung pengeluaran/pemasukan pribadi', () {
    final e = tx(TxKind.expense, 50000)..reimburse = 1;
    final i = tx(TxKind.income, 50000)..reimburseOf = e.id;
    final n = tx(TxKind.expense, 10000);
    expect(sumKind([e, i, n], TxKind.expense), 10000);
    expect(sumKind([e, i, n], TxKind.income), 0);
    // saldo akun tetap memperhitungkan semuanya
    expect(accountBalance(Account(id: 'a', name: 'x'), [e, i, n]), -10000);
  });

  test('anggaran bergulir membawa sisa bulan lalu', () {
    // Anggaran lama: belum ada tanggal mulai bergulir.
    final b = Budget(id: 'x', name: 'Makan', cycle: Cycle.month, limit: 100000)
      ..rollover = true;
    b.extra.remove('rollover_from');
    final list = [
      tx(TxKind.expense, 70000, at: DateTime(2026, 11, 10)),
      tx(TxKind.expense, 20000, at: DateTime(2026, 12, 2)),
    ];
    final u = budgetUsage(b, list, DateTime(2026, 12, 5));
    expect(u.carry, 30000);
    expect(u.cap(b.limit), 130000);
    expect(u.spent, 20000);
  });

  test('kekayaan bersih per bulan', () {
    final a = Account(id: 'a', name: 'Bank', initialBalance: 1000);
    final h = netWorthHistory(
      [a],
      [
        tx(TxKind.income, 500, at: DateTime(2026, 11, 15)),
        tx(TxKind.expense, 200, at: DateTime(2026, 12, 2)),
      ],
      DateTime(2026, 12, 5),
      months: 3,
    );
    expect(h.map((e) => e.$2).toList(), [1000, 1500, 1300]);
  });

  test('hari tanpa belanja', () {
    final list = [
      tx(TxKind.expense, 1, at: DateTime(2026, 12, 1)),
      tx(TxKind.expense, 1, at: DateTime(2026, 12, 3)),
    ];
    final ns = noSpend(list, DateTime(2026, 12, 5, 20));
    expect(ns.streak, 2); // 4 & 5 Des
    expect(ns.days, {2, 4, 5});
  });

  test('zakat maal', () {
    final z = zakatMaal(
      assets: 200000000,
      debts: 10000000,
      goldPricePerGram: 1500000,
    );
    expect(z.nisab, 127500000);
    expect(z.obligatory, isTrue);
    expect(z.due, 4750000);
    expect(zakatMaal(assets: 50000000, goldPricePerGram: 1500000).due, 0);
  });

  test('kartu kredit: pemakaian dan jatuh tempo', () {
    final a =
        Account(
            id: 'cc',
            name: 'Kartu',
            type: AccountType.liability,
            initialBalance: -1000000,
          )
          ..creditLimit = 5000000
          ..dueDay = 3
          ..statementDay = 20;
    final ci = creditInfo(a, [
      tx(TxKind.expense, 500000, acc: 'cc'),
    ], DateTime(2026, 12, 5));
    expect(ci.used, 1500000);
    expect(ci.available, 3500000);
    expect(ci.nextDue, DateTime(2027, 1, 3));
    expect(ci.nextStatement, DateTime(2026, 12, 20));
  });

  group('impor CSV', () {
    test('titik koma dan kutip', () {
      final rows = parseCsv(
        'Tanggal;Keterangan;Jumlah\n05/12/2026;"Indomaret; Sudirman";-45.000\n',
      );
      expect(rows[1], ['05/12/2026', 'Indomaret; Sudirman', '-45.000']);
    });
    test('tanggal longgar', () {
      expect(parseLooseDate('2026-12-05'), DateTime(2026, 12, 5));
      expect(parseLooseDate('05/12/26'), DateTime(2026, 12, 5));
      expect(parseLooseDate('5 Des 2026'), DateTime(2026, 12, 5));
    });
    test('nominal longgar', () {
      expect(parseLooseAmount('1.250.000'), 1250000);
      expect(parseLooseAmount('-25,000.00'), -25000);
      expect(parseLooseAmount('15.000 DB'), -15000);
      expect(parseLooseAmount('(7.500)'), -7500);
    });
  });

  group('scan struk', () {
    test('minimarket: total dan tanggal', () {
      const t = '''INDOMARET SUDIRMAN
JL. JEND SUDIRMAN NO 12
06.12.2026-10:15  2.0.1 12345/KASIR
AQUA 600ML      2   3.500   7.000
ROTI TAWAR      1  15.500  15.500
HARGA JUAL :           22.500
TOTAL                  22.500
TUNAI                  50.000
KEMBALI                27.500''';
      final g = parseReceipt(t);
      expect(g.total, 22500);
      expect(g.date, DateTime(2026, 12, 6));
      expect(g.merchant, 'INDOMARET SUDIRMAN');
    });
    test('restoran: grand total di baris berikutnya', () {
      const t = '''Warung Kopi Senja
Tanggal 05/12/2026
Kopi susu  2  36,000
Subtotal  36,000
PPN 10%  3,600
GRAND TOTAL
Rp 39,600''';
      final g = parseReceipt(t);
      expect(g.total, 39600);
      expect(g.merchant, 'Warung Kopi Senja');
    });
    test('tanpa kata total: angka terbesar selain tunai', () {
      final g = parseReceipt(
        'Toko Maju\nBeras 5kg 65.000\nTunai 100.000\nKembali 35.000',
      );
      expect(g.total, 65000);
    });
  });
}
