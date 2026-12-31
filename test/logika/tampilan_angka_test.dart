import 'package:catatku/core/format.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/domain/salary_split.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nominal ringkas dibulatkan dengan benar', () {
    final m = Money(Settings());
    expect(m.short(1500), '1,5rb');
    expect(m.short(2500), '2,5rb');
    expect(m.short(1000), '1rb');
    expect(m.short(9960), '10rb');
    expect(m.short(25000), '25rb');
    expect(m.short(1250000), '1,3jt');
    expect(m.short(1150000), '1,2jt');
    expect(m.short(999600), '1jt');
    expect(m.short(999400), '999rb');
    expect(m.short(2000000000000), '2T');
    expect(m.short(-1500), '−1,5rb');
  });

  test('pratinjau bagi gaji tidak dibesarkan saat persen belum 100', () {
    expect(splitAmounts(10000000, [50, 30, 10]), [5000000, 3000000, 1000000]);
    expect(
      splitAmounts(10000000, [50, 30, 20]).fold(0, (a, v) => a + v),
      10000000,
    );
  });
}
