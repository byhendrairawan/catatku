import 'package:catatku/domain/quick_entry.dart';
import 'package:catatku/domain/spoken.dart';
import 'package:flutter_test/flutter_test.dart';

int? amt(String s) => parseQuick(s, const [])?.amount;

void main() {
  group('nominal campuran', () {
    test('angka menempel di belakang satuan', () {
      expect(amt('kopi 3rb5'), 3500);
      expect(amt('bensin 1rb500'), 1500);
      expect(amt('gaji 1jt2'), 1200000);
      expect(amt('motor 2jt25'), 2250000);
      expect(amt('makan 2jt500rb'), 2500000);
      expect(amt('beli 3k5'), 3500);
    });
    test('tiga angka di belakang nominal bersatuan, sama dengan ucapan', () {
      expect(amt('motor 2jt 500'), 2500000);
      expect(amt('parkir 1rb 500'), 1500);
      expect(amt('motor 2jt 500.'), 2500000);
      expect(parseQuick('motor 2jt 500', const [])!.memo, 'motor');
      // Bukan nominal: ada kata sesudahnya, atau bukan tiga angka.
      expect(amt('beras 50rb 500 gram'), 50000);
      expect(amt('makan 25rb 2 orang'), 25000);
      expect(amt('kopi 18rb 50'), 18000);
    });
    test('akhiran an', () {
      expect(amt('makan 50.000an'), 50000);
      expect(amt('makan 50ribuan'), 50000);
      expect(parseQuick('makan 50.000an', const [])!.memo, 'makan');
    });
    test('nomor HP bukan nominal', () {
      expect(amt('pulsa 08123456789 50000'), 50000);
      expect(
        parseQuick('pulsa 08123456789 50000', const [])!.memo,
        'pulsa 08123456789',
      );
      expect(amt('token 12345678901234567890'), isNull);
    });
    test('angka sangat panjang tidak membuat galat', () {
      expect(amt('x ${'9' * 400}'), isNull);
    });
    test('yang lama tetap', () {
      expect(amt('kain 2m 15rb'), 15000);
      expect(amt('2kg jeruk 30rb'), 30000);
      expect(amt('1,5jt'), 1500000);
      expect(amt('1.500.000'), 1500000);
      expect(amt('makan 25rb 2 orang'), 25000);
      expect(amt('1jt 500rb'), 1500000);
      expect(amt('modal 5m'), 5000000000);
    });
  });

  group('nominal yang diucapkan', () {
    test('angka tanggal atau jumlah tidak ikut dijumlahkan', () {
      expect(
        spokenDigits('bayar listrik tanggal 5 dua ratus ribu'),
        'bayar listrik tanggal 5 200000',
      );
      expect(
        spokenDigits('bayar pajak tahun 2024 lima ratus ribu'),
        'bayar pajak tahun 2024 500000',
      );
      expect(spokenDigits('beli 2 dua puluh ribu'), 'beli 2 20000');
      expect(
        spokenDigits('isi pulsa 0812345678 lima puluh ribu'),
        'isi pulsa 0812345678 50000',
      );
    });
    test('koma', () {
      expect(spokenDigits('satu koma lima juta'), '1500000');
      expect(spokenDigits('gaji dua koma dua lima juta'), 'gaji 2250000');
      expect(spokenDigits('dua puluh satu koma lima ribu'), '21500');
      expect(spokenDigits('satu koma dua'), 'satu koma dua');
    });
    test('yang lama tetap', () {
      expect(spokenDigits('1 juta 200 ribu'), '1200000');
      expect(spokenDigits('dua puluh lima ribu'), '25000');
      expect(spokenDigits('satu setengah juta'), '1500000');
    });
  });
}
