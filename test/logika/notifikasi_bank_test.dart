import 'package:catatku/data/models.dart';
import 'package:catatku/domain/bank_notice.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nominal bersatuan tidak terbaca sepotong', () {
    expect(parseBankText('Kamu terima Rp50rb dari Budi'), isNull);
    expect(parseBankText('Transfer masuk Rp 150rb dari Andi'), isNull);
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
