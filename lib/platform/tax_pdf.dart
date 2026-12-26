import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/format.dart';
import '../data/models.dart';
import '../domain/tax_calc.dart';
import '../domain/tax_codes.dart';
import '../domain/tax_recap.dart';

/// Rekap SPT dalam satu berkas PDF, untuk dibuka di samping Coretax.
Future<Uint8List> buildTaxPdf(TaxRecap x, TaxYear t, Money m) async {
  final y = taxResult(x, t);
  Future<pw.Font> font(int w) async =>
      pw.Font.ttf(await rootBundle.load('assets/fonts/PlusJakartaSans-$w.ttf'));
  final regular = await font(500), bold = await font(700);
  const mute = PdfColor.fromInt(0xFF5B6475);
  const line = PdfColor.fromInt(0xFFE4E7EC);
  const brand = PdfColor.fromInt(0xFF0F5C4D);
  final small = pw.TextStyle(font: regular, fontSize: 9, color: mute);

  List<pw.Widget> section(TaxSection s) => [
    pw.SizedBox(height: 16),
    pw.Text(s.title, style: pw.TextStyle(font: bold, fontSize: 12)),
    if (s.hint.isNotEmpty) pw.Text(s.hint, style: small),
    pw.SizedBox(height: 4),
    if (s.rows.isEmpty)
      pw.Text('Tidak ada catatan', style: small)
    else
      pw.TableHelper.fromTextArray(
        headers: ['Nama', 'Keterangan', 'Harga perolehan', 'Nilai'],
        data: [
          for (final r in s.rows)
            [
              r.name,
              r.kind != null
                  ? r.kind!.label
                  : [
                      '${r.code} ${taxCodes[r.code]}',
                      if (r.year != null) '${r.year}',
                    ].join(', '),
              r.cost == null ? '' : m.plain(r.cost!),
              r.value == null ? 'isi sendiri' : m.plain(r.value!),
            ],
          if (s.rows.length > 1) ['Jumlah', '', '', m.plain(s.total)],
        ],
        columnWidths: const {
          0: pw.FlexColumnWidth(3),
          1: pw.FlexColumnWidth(2),
          2: pw.FlexColumnWidth(2),
          3: pw.FlexColumnWidth(2),
        },
        headerStyle: pw.TextStyle(font: bold, fontSize: 9, color: mute),
        headerDecoration: const pw.BoxDecoration(),
        cellStyle: pw.TextStyle(font: regular, fontSize: 9),
        headerAlignment: pw.Alignment.centerLeft,
        headerAlignments: const {
          2: pw.Alignment.centerRight,
          3: pw.Alignment.centerRight,
        },
        cellAlignments: const {
          2: pw.Alignment.centerRight,
          3: pw.Alignment.centerRight,
        },
        border: null,
        rowDecoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: line, width: .5)),
        ),
      ),
  ];

  final doc = pw.Document(title: 'Rekap SPT ${x.year}', author: 'Catatku');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      maxPages: 1000,
      margin: const pw.EdgeInsets.all(36),
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
      footer: (c) => pw.Text(
        'Catatku, halaman ${c.pageNumber} dari ${c.pagesCount}',
        style: small,
      ),
      build: (_) => [
        pw.Text(
          'Rekap SPT Tahunan ${x.year}',
          style: pw.TextStyle(font: bold, fontSize: 20, color: brand),
        ),
        pw.Text('Posisi harta dan utang per ${fdate(x.at)}', style: small),
        pw.Text(
          'Alat bantu dari catatan pribadi, bukan dokumen pajak. Cocokkan dengan bukti potong dan dokumen aslinya. Rumah, tanah, dan barang lain hanya termasuk bila sudah dicatat di aplikasi.',
          style: small,
        ),
        ...section(x.income),
        if (x.business.rows.isNotEmpty) ...section(x.business),
        pw.SizedBox(height: 16),
        pw.Text('Perkiraan PPh', style: pw.TextStyle(font: bold, fontSize: 12)),
        pw.Text(
          'Tarif dan PTKP yang dicek terakhir untuk tahun pajak $taxCheckedYear. Hitungan resminya di Coretax.',
          style: small,
        ),
        pw.SizedBox(height: 4),
        for (final (label, v) in [
          ('Gaji neto', y.jobNet),
          ('Neto pekerjaan bebas', y.freeNet),
          ('Neto lainnya', y.otherNet),
          ('Zakat', -y.zakat),
          ('PTKP ${t.ptkp}', -y.ptkp),
          ('Penghasilan kena pajak', y.taxable),
          ('PPh terutang', y.tax),
          ('Sudah dipotong atau disetor', -y.credit),
          (y.due < 0 ? 'Lebih bayar' : 'Kurang bayar', y.due.abs()),
          if (y.turnover > 0) ('PPh final UMKM', y.umkmDue),
        ])
          if (v != 0 || label.startsWith('P'))
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 2),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(label, style: const pw.TextStyle(fontSize: 9)),
                  pw.Text(m.plain(v), style: const pw.TextStyle(fontSize: 9)),
                ],
              ),
            ),
        for (final s in x.assets) ...section(s),
        ...section(x.debts),
      ],
    ),
  );
  return doc.save();
}
