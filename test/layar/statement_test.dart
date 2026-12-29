import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/data/statement_ops.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/csv_text.dart' show parseCsv;
import 'package:catatku/domain/pdf_text.dart';
import 'package:catatku/domain/statement.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/screens/statement_screen.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/fx.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../fixtures/surfaces.dart';

final today = DateTime(2026, 12, 23);

/// Contoh buatan sendiri yang meniru tata letak bank; bukan mutasi asli.
Uint8List sample(String name) =>
    File('test/fixtures/mutasi/$name.pdf').readAsBytesSync();
List<int> amounts(Statement s) => [for (final r in s.rows) r.amount];

StatementRow row(DateTime d, int amount, String raw, {int? balance}) =>
    StatementRow(date: d, amount: amount, raw: raw, balance: balance);

void main() {
  group('PDF', () {
    test('gaya BCA: keterangan ke bawah, tahun dari periode, dua halaman', () {
      final s = readStatement(sample('bca'), today: today);
      expect(s.bank, 'BCA');
      expect(s.account, '1234567890');
      expect(s.guessedSigns, 0);
      expect(amounts(s), [-87500, -150000, 2500000, -500000, -1000000, -15000]);
      expect(s.rows.first.date, DateTime(2026, 12, 2));
      expect(s.rows[1].raw, contains('SITI RAHAYU'));
      expect(s.rows[1].memo, 'Transfer bayar arisan Siti Rahayu');
      expect(s.rows.last.memo, 'Biaya admin');
      expect(s.closing, 5747500);
    });

    test('gaya Mandiri: sel rata tengah, jam, dan pecahan rupiah', () {
      final s = readStatement(sample('mandiri'), today: today);
      expect(s.bank, 'Mandiri');
      expect(amounts(s), [-28000, 4250000, -200000, -102500, 1251]);
      expect(s.rows.first.date, DateTime(2026, 11, 3, 8, 12, 1));
      expect(s.rows.first.memo, 'Pembayaran QRIS Kopi Kenangan Yogya');
      expect(s.rows[1].raw, contains('CV SUMBER REJEKI'));
      expect(s.rows[2].raw, isNot(contains('CV')));
    });

    test('gaya BRI: debet dan kredit terpisah, kode teller dibuang', () {
      final s = readStatement(sample('bri'), today: today);
      expect(amounts(s), [-25000, 350000, -51500]);
      expect(s.rows[1].raw, 'TRANSFER DARI DEWI LESTARI');
      expect(s.rows[1].date, DateTime(2026, 10, 2, 9, 10));
    });

    test('semua jenis kunci: tanpa sandi, sandi salah, sandi benar', () {
      for (final f in [
        'bca_rc4_40',
        'bca_rc4_128',
        'bca_aes128',
        'mandiri_aes256',
      ]) {
        final b = sample(f);
        expect(
          () => readStatement(b),
          throwsA(isA<PdfLocked>().having((e) => e.wrong, 'wrong', isFalse)),
          reason: f,
        );
        expect(
          () => readStatement(b, password: 'salah'),
          throwsA(isA<PdfLocked>().having((e) => e.wrong, 'wrong', isTrue)),
          reason: f,
        );
        final s = readStatement(b, password: '01011990', today: today);
        expect(s.rows.length, f.startsWith('bca') ? 6 : 5, reason: f);
      }
    });

    test('berkas rusak ditolak dengan rapi', () {
      final rnd = Random(7);
      for (final f in ['bca', 'mandiri', 'bca_aes128']) {
        final b = sample(f);
        for (var k = 0; k < 60; k++) {
          var c = Uint8List.fromList(b);
          if (k % 4 == 0) {
            c = c.sublist(0, rnd.nextInt(c.length) + 1);
          } else {
            for (var j = 0; j < 12; j++) {
              c[rnd.nextInt(c.length)] = rnd.nextInt(256);
            }
          }
          try {
            readStatement(c, password: '01011990');
          } on PdfLocked {
            // Kuncinya ikut rusak.
          } on PdfUnreadable {
            // Pesan untuk pengguna.
          } on StatementError {
            // Pesan untuk pengguna.
          }
        }
      }
      expect(
        () => readPdfWords(Uint8List.fromList(utf8.encode('bukan pdf'))),
        throwsA(isA<PdfUnreadable>()),
      );
    });
  });

  group('tabel dan teks', () {
    test('CSV KlikBCA: baris kepala, tanpa tahun, DB/CR tanpa judul', () {
      const csv = '''
"No. rekening : 1234567890"
"Nama : BUDI, SANTOSO"
"Periode : 20/12/2025 - 07/01/2026"
"Tanggal Transaksi","Keterangan","Cabang","Jumlah","","Saldo"
"'31/12","TRSF E-BANKING DB 3112/FTFVA/WS95051 70001/GOPAY TOPUP 081234567890","'0000","50,000.00","DB","4,950,000.00"
"'03/01","TRSF E-BANKING CR 03/01 95031 GAJI PT MAJU","'0000","7,500,000.00","CR","12,450,000.00"
"PEND","TRANSAKSI DEBIT TGL: 06/01 QRC 014 00000.00KOPI TUKU","'0998","24,000.00","DB","12,426,000.00"
"Saldo Awal : 5,000,000.00"
''';
      final s = parseStatementText(csv, today: today);
      expect(amounts(s), [-50000, 7500000]);
      expect(s.rows.first.date, DateTime(2025, 12, 31));
      expect(s.rows.last.date, DateTime(2026, 1, 3));
      expect(s.bank, 'BCA');
      expect(s.rows.last.memo, 'Transfer Gaji PT Maju');
    });

    test('kode yang menempel di nama toko ikut dibuang', () {
      expect(
        cleanMemo('TRANSAKSI DEBIT TGL: 06/01 QRC 014 00000.00KOPI TUKU'),
        'Kopi Tuku',
      );
    });

    test('kolom debet dan kredit, terbaru di atas, bulan lebih dulu', () {
      final s = parseStatementText(
        'Date;Description;Debit;Credit;Balance\n'
        '12/25/2025;Sewa;1.000.000,00;;500.000,00\n'
        '12/03/2025;Gaji;;1.500.000,00;1.500.000,00\n',
        today: today,
      );
      expect(amounts(s), [1500000, -1000000]);
      expect(s.rows.last.date, DateTime(2025, 12, 25));
    });

    test('arah uang dihitung dari saldo bila tidak tertulis', () {
      final s = parseStatementText(
        'Tanggal,Uraian,Nominal,Saldo\n'
        '01/12/2026,A,10.000,90.000\n'
        '02/12/2026,B,20.000,110.000\n'
        '03/12/2026,C,5.000,105.000\n',
        today: today,
      );
      expect(amounts(s).sublist(1), [20000, -5000]);
      expect(s.guessedSigns, 1);
    });

    test('teks salinan aplikasi: tanggal sebagai judul kelompok', () {
      final s = parseStatementText('''
05 Des 2026
Transfer ke SITI RAHAYU
10:21
- Rp 150.000
Gaji Desember
+ Rp 7.500.000
04 Des 2026
Indomaret Sleman
-Rp45.500
''', today: today);
      expect(amounts(s), [-45500, 7500000, -150000]);
      expect(s.rows.last.memo, 'Transfer ke Siti Rahayu');
      expect(s.rows.last.date, DateTime(2026, 12, 5, 10, 21));
    });

    test('teks salinan PDF: tanggal dan nominal sebaris', () {
      final s = parseStatementText('''
Periode 01/01/2026 - 31/01/2026
02/01 KARTU DEBIT INDOMARET 87,500.00 DB 912,500.00
SLEMAN
05/01 TRSF E-BANKING CR 1,000,000.00 1,912,500.00
BUDI
''', today: today);
      expect(amounts(s), [-87500, 1000000]);
      expect(s.rows.first.memo, 'Indomaret Sleman');
      expect(s.closing, 1912500);
    });

    test('Excel: teks bersama, tanggal berupa angka, sel kosong', () {
      const ns =
          'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"';
      final a = Archive();
      void add(String n, String x) {
        final b = utf8.encode(x);
        a.addFile(ArchiveFile(n, b.length, b));
      }

      add(
        'xl/sharedStrings.xml',
        '<sst $ns><si><t>Tanggal</t></si><si><t>Keterangan</t></si><si><t>Debit</t></si><si><t>Kredit</t></si><si><r><t>Toko </t></r><r><t>A&amp;B</t></r></si></sst>',
      );
      add(
        'xl/worksheets/sheet1.xml',
        '<worksheet $ns><sheetData><row r="1"><c r="A1" t="inlineStr"><is><t>Mutasi</t></is></c></row>'
            '<row r="3"><c r="A3" t="s"><v>0</v></c><c r="B3" t="s"><v>1</v></c><c r="C3" t="s"><v>2</v></c><c r="D3" t="s"><v>3</v></c></row>'
            '<row r="4"><c r="A4" s="1"><v>46357</v></c><c r="B4" t="s"><v>4</v></c><c r="C4"><v>25000.5</v></c><c r="D4"/></row>'
            '<row r="5"><c r="A5" s="1"><v>46358.5</v></c><c r="B5" t="str"><v>Bunga</v></c><c r="D5"><v>1.5E6</v></c></row></sheetData></worksheet>',
      );
      final s = readStatement(
        Uint8List.fromList(ZipEncoder().encode(a)),
        today: today,
      );
      expect(amounts(s), [-25001, 1500000]);
      expect(s.rows.first.date, DateTime(2026, 12, 1));
      expect(s.rows.first.raw, 'Toko A&B');
    });

    test('tabel HTML bernama .xls dibaca, Excel lama ditolak jelas', () {
      final s = readStatement(
        Uint8List.fromList(
          utf8.encode(
            '<table><tr><th>Tanggal</th><th>Keterangan</th><th>Mutasi</th><th>D/K</th></tr>'
            '<tr><td>01/12/2026</td><td>Listrik &amp; air</td><td>200.000,00</td><td>D</td></tr></table>',
          ),
        ),
        today: today,
      );
      expect(amounts(s), [-200000]);
      expect(s.rows.first.raw, 'Listrik & air');
      expect(
        () => readStatement(
          Uint8List.fromList([0xD0, 0xCF, 0x11, 0xE0, 0, 0, 0, 0]),
        ),
        throwsA(isA<StatementError>()),
      );
    });

    test('tabel tanpa judul yang dikenal dikembalikan untuk dipilih', () {
      final s = parseStatementText('a,b,c\n1,2,3\n');
      expect(s.rows, isEmpty);
      expect(s.table, hasLength(2));
    });

    test('pemisah CSV dipilih dari banyak baris', () {
      expect(parseCsv('Nama: A, B\nx;y;z\n1;2;3').last, ['1', '2', '3']);
    });
  });

  group('pencocokan', () {
    late Repository r;
    late Account bca, cash, gopay;
    setUp(() async {
      r = Repository(null);
      await seedDefaults(r);
      Account acc(String id, String name, String kind) =>
          Account(id: id, name: name)..kind = kind;
      for (final a in r.accounts.toList()) {
        await r.remove(a);
      }
      await r.upsertAll([
        bca = acc('bca', 'BCA', 'bank'),
        cash = acc('cash', 'Dompet', 'cash'),
        gopay = acc('gopay', 'GoPay', 'ewallet'),
      ]);
    });
    Future<void> put(
      String id,
      TxKind k,
      int amount,
      DateTime at, {
      String memo = '',
      String? cat,
      String from = 'bca',
    }) => r.upsert(
      Txn(
        id: id,
        bookId: r.defaultBookId,
        kind: k,
        amount: amount,
        accountId: from,
        categoryId: cat,
        occurredAt: at,
        memo: memo,
      ),
    );

    test('satu catatan hanya menutup satu baris', () async {
      final d = DateTime(2026, 12, 5);
      await put('a', TxKind.expense, 25000, DateTime(2026, 12, 4, 20));
      await put('b', TxKind.income, 25000, d);
      final p = planImport(
        r,
        Statement(rows: [row(d, -25000, 'Kopi'), row(d, -25000, 'Kopi')]),
        'bca',
      );
      expect([for (final i in p) i.twin?.id], ['a', null]);
      expect([for (final i in p) i.pick], [false, true]);
    });

    test(
      'impor ulang tidak menggandakan, walau catatannya sudah diubah',
      () async {
        final s = readStatement(sample('bca'), today: today);
        final undo = await saveImport(
          r,
          planImport(r, s, 'bca'),
          'bca',
          statementAccount: s.account,
        );
        expect(undo.added, hasLength(6));
        final t = r.allTxns.firstWhere((t) => t.memo.contains('arisan'))
          ..occurredAt = DateTime(2026, 11, 1)
          ..memo = 'Arisan RT';
        await r.upsert(t);
        final again = planImport(r, s, 'bca');
        expect(again.where((i) => i.pick), isEmpty);
        expect(accountFor(r, s)?.id, 'bca');
        await undoImport(r, undo);
        expect(r.allTxns, isEmpty);
      },
    );

    test('tarik tunai dan isi e-wallet menjadi transfer', () async {
      final d = DateTime(2026, 12, 5);
      final p = planImport(
        r,
        Statement(
          rows: [
            row(d, -500000, 'TARIKAN ATM 05/12'),
            row(d, -50000, 'TRSF E-BANKING DB 70001/GOPAY TOPUP 0812'),
            row(d, -20000, 'QRIS WARUNG MAKAN'),
          ],
        ),
        'bca',
      );
      expect([for (final i in p) i.otherId], ['cash', 'gopay', null]);
      await saveImport(r, p, 'bca');
      expect(r.balanceOf(bca), -570000);
      expect(r.balanceOf(cash), 500000);
      expect(r.balanceOf(gopay), 50000);
      expect(sumKind(r.allTxns, TxKind.expense), 20000);
      // Mutasi GoPay-nya sendiri tidak menambah catatan kedua.
      final g = planImport(
        r,
        Statement(rows: [row(d, 50000, 'Top up dari BCA')]),
        'gopay',
      );
      expect(g.single.twin, isNotNull);
    });

    test(
      'dua sisi transfer dari dua bank digabung, lalu bisa dibatalkan',
      () async {
        final mandiri = Account(id: 'mdr', name: 'Mandiri')..kind = 'bank';
        await r.upsert(mandiri);
        final d = DateTime(2026, 12, 5);
        await saveImport(
          r,
          planImport(
            r,
            Statement(
              rows: [row(d, -300000, 'BI-FAST DB TRANSFER KE 008 BUDI')],
            ),
            'bca',
          ),
          'bca',
        );
        final p = planImport(
          r,
          Statement(
            rows: [
              row(DateTime(2026, 12, 6), 300000, 'Transfer dari BANK BCA BUDI'),
            ],
          ),
          'mdr',
        );
        expect(p.single.pair, isNotNull);
        final undo = await saveImport(r, p, 'mdr');
        expect(undo.added, isEmpty);
        expect(r.allTxns.single.kind, TxKind.transfer);
        expect((r.balanceOf(bca), r.balanceOf(mandiri)), (-300000, 300000));
        // Kedua mutasi dikenali saat diimpor lagi.
        expect(
          planImport(
            r,
            Statement(
              rows: [
                row(
                  DateTime(2026, 12, 6),
                  300000,
                  'Transfer dari BANK BCA BUDI',
                ),
              ],
            ),
            'mdr',
          ).single.twin,
          isNotNull,
        );
        await undoImport(r, undo);
        expect(r.allTxns.single.kind, TxKind.expense);
      },
    );

    test('kategori mengikuti pilihan sebelumnya', () async {
      final c = r.categoriesOf(TxKind.expense).last;
      await put(
        'a',
        TxKind.expense,
        1000,
        DateTime(2026, 11, 1),
        memo: 'Warung BU Yani 12',
        cat: c.id,
      );
      final p = planImport(
        r,
        Statement(
          rows: [
            row(DateTime(2026, 12, 5), -9000, 'WARUNG BU YANI 99'),
            row(DateTime(2026, 12, 5), -8000, 'ZZZ'),
          ],
        ),
        'bca',
      );
      expect(p.first.categoryId, c.id);
      expect(p.last.categoryId, r.fallbackCategory(TxKind.expense)!.id);
    });

    test('selisih saldo bank dan penyesuaian saldo awal', () async {
      final s = readStatement(sample('bca'), today: today);
      await put('nanti', TxKind.expense, 999, DateTime(2027, 1, 3));
      final p = planImport(r, s, 'bca');
      final gap = balanceGap(r, s, p, 'bca')!;
      expect(gap, 5000000);
      final undo = await saveImport(r, p, 'bca', adjust: gap);
      expect(r.balanceOf(r.account('bca')!), 5747500 - 999);
      await undoImport(r, undo);
      expect(r.account('bca')!.initialBalance, 0);
    });
  });

  group('layar', () {
    setUpAll(() async {
      await initializeDateFormatting('id_ID');
      await loadAppFonts();
    });
    setUp(() => holdCelebrations++);
    tearDown(() => holdCelebrations--);

    testWidgets('tinjau, ubah, simpan, batalkan', (t) async {
      t.view.physicalSize = const Size(420, 1600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Future<void> settle() async {
        for (var i = 0; i < 4; i++) {
          await t.pump(const Duration(milliseconds: 400));
        }
      }

      final r = Repository(null);
      await seedDefaults(r);
      await r.upsert(Account(id: 'bca', name: 'BCA')..kind = 'bank');
      r.settings.extra['onboarded'] = true;
      await r.saveSettings();
      await t.pumpWidget(CatatkuApp(repo: r));
      await settle();
      final s = readStatement(sample('bca'), today: today);
      openStatementReview(t.element(find.byType(Shell)), s).ignore();
      await settle();
      expect(find.text('BCA'), findsOneWidget);
      expect(find.text('6 transaksi baru'), findsOneWidget);
      expect(find.text('Samakan saldo dengan bank'), findsOneWidget);

      await t.tap(find.text('Biaya admin'));
      await settle();
      expect(find.text('BIAYA ADM'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, 'Admin bulanan');
      await t.tap(find.text('Simpan').last);
      await settle();
      expect(find.text('Admin bulanan'), findsOneWidget);

      await t.tap(find.byType(Checkbox).first);
      await settle();
      expect(find.text('Simpan 5 transaksi'), findsOneWidget);
      await t.tap(find.byType(Checkbox).first);
      await settle();
      await t.tap(find.text('Simpan 6 transaksi'));
      await settle();
      expect(r.allTxns, hasLength(6));
      expect(r.balanceOf(r.account('bca')!), 5747500);
      expect(find.text('6 transaksi masuk ke catatan'), findsOneWidget);
      await t.tap(find.text('Batalkan'));
      await settle();
      expect(r.allTxns, isEmpty);
      await t.pump(const Duration(seconds: 10));
    });
  });
}
