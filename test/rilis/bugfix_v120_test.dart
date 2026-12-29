import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/quick_entry.dart';
import 'package:catatku/domain/telegram_inbox.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tanda + yang tertinggal tidak masuk catatan', () {
    expect(parseQuick('jual buku +150000', const [])!.memo, 'jual buku');
    expect(parseQuick('+150000 jual buku', const [])!.memo, 'jual buku');
    expect(parseQuick('makan - siang 20rb', const [])!.memo, 'makan siang');
  });

  test(
    'kategori cadangan: Lainnya induk, bukan subkategori terakhir',
    () async {
      final r = Repository(null);
      await r.upsertAll([
        Book(id: 'b', name: 'Pribadi'),
        Account(id: 'a', name: 'Tunai'),
        Category(id: 'food', name: 'Makanan', sort: 1),
        Category(id: 'other', name: 'Lainnya', sort: 2),
        Category(id: 'sub', name: 'Bakso', sort: 3)..parentId = 'food',
        Category(id: 'g', name: 'Gaji', kind: TxKind.income, sort: 1),
        Category(id: 'jual', name: 'Penjualan', kind: TxKind.income, sort: 2),
      ]);
      expect(r.fallbackCategory(TxKind.expense)!.id, 'other');
      // Tanpa "Lainnya": kategori induk terakhir.
      expect(r.fallbackCategory(TxKind.income)!.id, 'jual');
      // Kiriman bot tanpa kata kunci jatuh ke Lainnya.
      final t = txnsFromText(r, 'in1', {'text': 'xyz 5rb'}).single;
      expect(t.categoryId, 'other');
    },
  );
}
