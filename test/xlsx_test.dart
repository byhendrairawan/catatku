import 'dart:io';

import 'package:archive/archive.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/platform/xlsx.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nama kolom dan tanggal Excel', () {
    expect(colName(0), 'A');
    expect(colName(25), 'Z');
    expect(colName(26), 'AA');
    expect(colName(701), 'ZZ');
    expect(excelDate(DateTime(2026, 12, 7)), 46363);
    expect(excelDate(DateTime(1900, 3, 1)), 61);
  });

  test('berkas xlsx berisi 4 lembar dan teks aman', () async {
    final r = Repository(null);
    await seedDefaults(r, withSamples: true);
    final acc = r.accounts.first;
    await r.upsert(
      Txn(
        id: newId(),
        bookId: r.books.first.id,
        kind: TxKind.expense,
        amount: 25000,
        accountId: acc.id,
        categoryId: r.categories.first.id,
        occurredAt: DateTime(2026, 12, 7, 12, 30),
        memo: 'Bakso & es teh <enak> "mantap"\u0001',
      ),
    );
    final bytes = buildXlsx(r);
    final zip = ZipDecoder().decodeBytes(bytes);
    final names = zip.files.map((f) => f.name).toSet();
    expect(
      names,
      containsAll([
        'xl/workbook.xml',
        'xl/styles.xml',
        'xl/worksheets/sheet4.xml',
      ]),
    );
    final s1 = String.fromCharCodes(
      zip.findFile('xl/worksheets/sheet1.xml')!.content,
    );
    expect(s1, contains('Bakso &amp; es teh &lt;enak&gt; &quot;mantap&quot;'));
    expect(s1.contains('\u0001'), isFalse);
    final out = Platform.environment['XLSX_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });
}
