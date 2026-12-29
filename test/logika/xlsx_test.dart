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

  test('transaksi split: satu baris per kategori', () async {
    final r = Repository(null);
    await seedDefaults(r);
    final cats = r.rootsOf(TxKind.expense);
    final a = cats[0], b = cats[1];
    await r.upsert(
      Txn(
        id: newId(),
        bookId: r.books.first.id,
        kind: TxKind.expense,
        amount: 100000,
        accountId: r.accounts.first.id,
        categoryId: a.id,
        occurredAt: DateTime(2026, 12, 7, 12),
        memo: 'belanja',
      )..splits = [TxSplit(a.id, 30000), TxSplit(b.id, 70000)],
    );
    final sheets = xlsxSheets(r);
    final tx = sheets[0];
    // Kepala + 2 baris split + total.
    expect(tx.rows.length, 4);
    expect(tx.rows[1][3].value, a.name);
    expect(tx.rows[2][3].value, b.name);
    expect(tx.rows[1][8].value, 30000);
    expect(tx.rows[2][8].value, 70000);
    expect(tx.rows[3][7].formula, 'SUM(H2:H3)');
    final cat = sheets[2];
    final totals = {
      for (final row in cat.rows.skip(1)) row[0].value: row[3].value,
    };
    expect(totals[a.name], 30000);
    expect(totals[b.name], 70000);
  });
}
