// Versi 1.97: scan struk membaca jam, cara bayar, pajak, dan potongan.
import 'package:catatku/core/format.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/receipt.dart';
import 'package:catatku/ui/widgets/scan_summary.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 12, 29, 20);

const _indomaret = '''
INDOMARET
JL. TEUKU UMAR 12 DENPASAR
29.12.26-14:32 2.0.36 012345/KASIR/01
INDOMIE GORENG 5 3.100 15.500
SUSU UHT 1 19.900
DISC SUSU UHT -2.000
HARGA JUAL 33.400
TOTAL 33.400
QRIS 33.400
KEMBALI 0
PPN DPP=30.090 PPN=3.310
ANDA HEMAT 2.000
''';

const _resto = '''
WARUNG MAKAN SEDERHANA
Tgl: 28/12/2026 Jam: 19.45
Nasi Ayam 2 x 25.000 50.000
Es Teh 2 x 5.000 10.000
Sub Total 60.000
PB1 10% 6.000
Service 5% 3.000
Total 69.000
Debit BCA 69.000
''';

void main() {
  test('jam, cara bayar, dan potongan di struk minimarket', () {
    final g = parseReceipt(_indomaret, now: _now);
    expect(g.total, 33400);
    expect(g.date, DateTime(2026, 12, 29));
    expect(g.time, (hour: 14, minute: 32));
    expect(g.payment, 'QRIS');
    expect(g.discount, 2000);
    // Baris PPN yang termasuk harga (DPP) bukan tambahan.
    expect(g.tax, isNull);
  });

  test('pajak, layanan, dan kartu debit di struk restoran', () {
    final g = parseReceipt(_resto, now: _now);
    expect(g.total, 69000);
    expect(g.time, (hour: 19, minute: 45));
    expect(g.payment, 'Debit BCA');
    expect(g.tax, 9000);
    expect(g.discount, isNull);
  });

  test('harga dengan titik tidak dianggap jam', () {
    final g = parseReceipt(
      'TOKO\nGULA 12.500\nTOTAL 12.500\nTUNAI 20.000',
      now: _now,
    );
    expect(g.time, isNull);
    expect(g.payment, 'Tunai');
  });

  test('e-wallet dan kata dana biasa', () {
    expect(parseReceipt('TOKO\nTOTAL 10.000\nGOPAY 10.000').payment, 'GoPay');
    expect(
      parseReceipt('TOKO\nTOTAL 10.000\nShopeePay 10.000').payment,
      'ShopeePay',
    );
    expect(
      parseReceipt('YAYASAN DANA SOSIAL\nTOTAL 10.000\nTUNAI 10.000').payment,
      'Tunai',
    );
    expect(parseReceipt('TOKO\nTOTAL 10.000').payment, isNull);
  });

  group('dompet dari cara bayar', () {
    Future<Repository> repo(List<(String, String)> wallets) async {
      final r = Repository(null);
      await seedDefaults(r);
      for (final a in r.accounts) {
        await r.upsert(a..deleted = true);
      }
      for (final (name, kind) in wallets) {
        await r.upsert(Account(id: newId(), name: name)..kind = kind);
      }
      return r;
    }

    String? name(Repository r, String? pay) {
      final id = paymentAccount(r, pay);
      return id == null ? null : r.accounts.firstWhere((a) => a.id == id).name;
    }

    test('e-wallet, debit, dan tunai', () async {
      final r = await repo([
        ('Dompet', 'cash'),
        ('BCA', 'bank'),
        ('Mandiri', 'bank'),
        ('Go-Pay', 'ewallet'),
        ('OVO', 'ewallet'),
      ]);
      expect(name(r, 'GoPay'), 'Go-Pay');
      expect(name(r, 'OVO'), 'OVO');
      expect(name(r, 'Debit BCA'), 'BCA');
      expect(name(r, 'Tunai'), 'Dompet');
      expect(name(r, 'Debit'), isNull);
      expect(name(r, 'QRIS'), isNull);
      expect(name(r, 'DANA'), isNull);
      expect(name(r, null), isNull);
    });

    test('dua dompet tunai tidak ditebak', () async {
      final r = await repo([('Dompet', 'cash'), ('Celengan', 'cash')]);
      expect(name(r, 'Tunai'), isNull);
    });
  });

  group('struk panjang dua foto', () {
    test('baris yang terfoto dua kali dibuang', () {
      const top = 'TOKO\nSUSU 19.900\nROTI 12.000\nTELUR 25.000';
      const bottom = 'ROTI 12.000\nTELUR 25.000\nGULA 14.000\nTOTAL 70.900';
      final all = joinReceiptText(top, bottom);
      expect(all.split('\n'), [
        'TOKO',
        'SUSU 19.900',
        'ROTI 12.000',
        'TELUR 25.000',
        'GULA 14.000',
        'TOTAL 70.900',
      ]);
      expect(parseReceipt(all, now: _now).total, 70900);
      expect(parseReceiptItems(all, total: 70900).length, 4);
    });

    test('baris terpotong di atas foto kedua dilewati', () {
      const top = 'TOKO\nSUSU 19.900\nROTI 12.000';
      const bottom = 'R0T1 12.0\nSUSU 19.900\nROTI 12.000\nTOTAL 31.900';
      expect(
        joinReceiptText(top, bottom),
        'TOKO\nSUSU 19.900\nROTI 12.000\nTOTAL 31.900',
      );
    });

    test('tanpa baris yang sama, disambung saja', () {
      expect(joinReceiptText('A 1.000', 'B 2.000'), 'A 1.000\nB 2.000');
      // Satu baris sama saja bisa kebetulan: dua barang sejenis.
      expect(
        joinReceiptText('TOKO\nAQUA 3.500', 'AQUA 3.500\nTOTAL 7.000'),
        'TOKO\nAQUA 3.500\nAQUA 3.500\nTOTAL 7.000',
      );
    });
  });

  test('ringkasan hasil scan hanya memuat yang terbaca', () {
    final money = Money(Settings());
    final rows = ScanSummary.rows(parseReceipt(_resto, now: _now), money);
    expect(
      [for (final (_, label, _) in rows) label],
      ['Toko', 'Waktu', 'Total', 'Pajak & layanan', 'Dibayar dengan'],
    );
    expect(rows[1].$3, '28 Des 2026 · 19:45');
    expect(ScanSummary.rows(ReceiptGuess(), money), isEmpty);
  });
}
