// Versi 2.1: mencatat dari kode QRIS toko.
import 'package:catatku/domain/qris.dart';
import 'package:flutter_test/flutter_test.dart';

String _tag(String id, String v) =>
    '$id${v.length.toString().padLeft(2, '0')}$v';

String _qris({
  String merchant = 'WARUNG BU ANI',
  String city = 'DENPASAR',
  String mcc = '5812',
  String? amount,
  bool dynamic = false,
}) {
  final body = [
    _tag('00', '01'),
    _tag('01', dynamic ? '12' : '11'),
    _tag('26', _tag('00', 'ID.CO.QRIS.WWW') + _tag('01', '936000140000000000')),
    _tag('52', mcc),
    _tag('53', '360'),
    if (amount != null) _tag('54', amount),
    _tag('58', 'ID'),
    _tag('59', merchant),
    _tag('60', city),
    _tag('61', '80113'),
  ].join();
  final head = '${body}6304';
  return '$head${qrisCrc(head)}';
}

void main() {
  test('CRC sama dengan contoh standar', () {
    // CRC-16/CCITT-FALSE untuk "123456789" adalah 29B1.
    expect(qrisCrc('123456789'), '29B1');
  });

  test('QRIS statis: toko, kota, jenis usaha', () {
    final q = parseQris(_qris())!;
    expect(q.merchant, 'WARUNG BU ANI');
    expect(q.city, 'DENPASAR');
    expect(q.mcc, '5812');
    expect(q.amount, isNull);
    expect(q.dynamic, isFalse);
    expect(q.validCrc, isTrue);
    expect(qrisCategory(q.mcc), 'Makanan');
    expect(qrisName(q.merchant), 'Warung Bu Ani');
  });

  test('QRIS dinamis dengan nominal', () {
    final q = parseQris(_qris(amount: '25000.00', dynamic: true, mcc: '5411'))!;
    expect(q.amount, 25000);
    expect(q.dynamic, isTrue);
    expect(qrisCategory(q.mcc), 'Belanja');
  });

  test('kode rusak atau bukan QRIS', () {
    final good = _qris();
    final broken = '${good.substring(0, good.length - 1)}0';
    expect(parseQris(broken)?.validCrc, isFalse);
    expect(parseQris('https://contoh.id'), isNull);
    expect(parseQris('8991234567890'), isNull);
    expect(parseQris('000201010211'), isNotNull);
    expect(parseQris('00020101021'), isNull); // terpotong
    expect(qrisCategory('abcd'), isNull);
    expect(qrisName('PT MAJU JAYA'), 'PT Maju Jaya');
  });
}
