import 'package:catatku/domain/secrets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mengenali data rahasia', () {
    expect(secretKind('pin atm 123456'), 'PIN');
    expect(secretKind('PIN: 4321'), 'PIN');
    expect(secretKind('mpin bca 112233'), 'PIN');
    expect(secretKind('kode otp 908172'), 'kode OTP');
    expect(secretKind('cvv 123'), 'kode CVV');
    expect(secretKind('password: Rahasia123'), 'kata sandi');
    expect(secretKind('kata sandi email = budi2026!'), 'kata sandi');
    expect(secretKind('kartu 4111 1111 1111 1111'), 'nomor kartu');
    expect(secretKind('4111-1111-1111-1111'), 'nomor kartu');
  });

  test('tidak salah tanda pada catatan biasa', () {
    for (final s in [
      'nasi padang 25rb',
      'pinjam ke budi 500000',
      'pinjol bayar 1200000',
      'ganti password wifi',
      'lupa sandi',
      'bayar listrik 081234567890',
      'token listrik 1234 5678 9012 3456 7890',
      'pin',
      'beli pin bros 15000',
      'pass bulanan gym',
      'spinner 2 pcs',
      '',
    ]) {
      expect(secretKind(s), isNull, reason: s);
    }
  });

  test('Luhn', () {
    expect(luhn('4111111111111111'), isTrue);
    expect(luhn('4111111111111112'), isFalse);
  });
}
