import 'package:catatku/data/models.dart';
import 'package:catatku/domain/bank_notice.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nominal bersatuan terbaca utuh', () {
    expect(parseBankText('Kamu menerima Rp50rb dari Budi')!.amount, 50000);
    expect(parseBankText('Transfer masuk Rp 150rb dari Andi')!.amount, 150000);
    expect(parseBankText('Kamu menerima Rp1,5jt dari Budi')!.amount, 1500000);
    expect(
      parseBankText('Kamu menerima Rp2.5 juta dari Budi')!.amount,
      2500000,
    );
    expect(parseBankText('Kamu menerima Rp1.500rb dari Budi')!.amount, 1500000);
  });

  test('sen dibulatkan seperti catat cepat', () {
    expect(parseBankText('Transfer masuk Rp 1.250,50 dari Andi')!.amount, 1251);
    expect(parseBankText('Transfer masuk Rp 1.250,49 dari Andi')!.amount, 1250);
    expect(
      parseBankText('Transfer masuk Rp 50,000.00 dari Andi')!.amount,
      50000,
    );
  });

  test('nama toko berisi "coffee" tetap tercatat', () {
    final p = parseBankText(
      'Pembayaran QRIS ke JANJI JIWA COFFEE sebesar Rp 25.000 berhasil',
    )!;
    expect(p.amount, 25000);
    expect(p.kind, TxKind.expense);
  });

  test('isi saldo dan top up saldo', () {
    expect(
      parseBankText('Top up saldo GoPay Rp 100.000 berhasil')!.amount,
      100000,
    );
    expect(parseBankText('Isi saldo Rp50.000 berhasil')!.amount, 50000);
  });

  test('saldo akhir tetap bukan nominal transaksi', () {
    final p = parseBankText(
      'Transfer masuk Rp 150.000 dari Andi. Saldo Rp 2.000.000',
    )!;
    expect(p.amount, 150000);
    expect(parseBankText('Saldo Rp 2.000.000 per hari ini'), isNull);
  });
}
