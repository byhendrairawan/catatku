import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../domain/calc.dart';
import '../domain/month.dart';

/// Isi laporan yang sudah jadi teks, supaya halamannya bisa disusun di latar
/// belakang tanpa membekukan layar.
typedef _Report = ({
  Uint8List regular,
  Uint8List bold,
  String title,
  String period,
  String made,
  String inc,
  String exp,
  String diff,
  bool up,
  String? reimb,
  bool yearly,
  List<List<String>> months,
  List<List<String>> expRows,
  List<List<String>> incRows,
  List<List<String>> txns,
});

/// Laporan PDF untuk satu periode (bulan atau tahun).
Future<Uint8List> buildReport(
  Repository r,
  DateRange range, {
  required String title,
  bool yearly = false,
}) async {
  final m = Money(r.settings);
  String money(int v) => m.plain(v);

  // Daftar yang sama dengan Statistik: tanpa buku usaha bila semua buku
  // ditampilkan.
  final txns = [...shownBetween(r, range.start, range.end)]
    ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
  final inc = sumKind(txns, TxKind.income);
  final exp = sumKind(txns, TxKind.expense);
  final byExp = byCategory(txns, TxKind.expense).entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final byInc = byCategory(txns, TxKind.income).entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final reimb = txns
      .where((t) => t.reimburse == 1)
      .fold(0, (s, t) => s + r.reimburseLeft(t));

  List<List<String>> catRows(List<MapEntry<String?, int>> rows, int total) => [
    for (final e in rows)
      [
        r.category(e.key)?.name ?? 'Tanpa kategori',
        money(e.value),
        total == 0 ? '-' : fmtPercent(e.value / total),
      ],
  ];

  final job = (
    regular: (await rootBundle.load('assets/fonts/Figtree-500.ttf')).buffer
        .asUint8List(),
    bold: (await rootBundle.load('assets/fonts/Figtree-700.ttf')).buffer
        .asUint8List(),
    title: title,
    period: '${fdate(range.start)} – ${fdate(range.end)}',
    made: fdate(DateTime.now()),
    inc: money(inc),
    exp: money(exp),
    diff: money(inc - exp),
    up: inc - exp >= 0,
    reimb: reimb > 0 ? money(reimb) : null,
    yearly: yearly,
    months: [
      if (yearly)
        for (var i = 1; i <= 12; i++)
          () {
            final l = txns.where((t) => t.occurredAt.month == i);
            final a = sumKind(l, TxKind.income), b = sumKind(l, TxKind.expense);
            return [bulanPanjang[i - 1], money(a), money(b), money(a - b)];
          }(),
    ],
    expRows: catRows(byExp, exp),
    incRows: catRows(byInc, inc),
    txns: [
      if (!yearly)
        for (final t in txns)
          [
            fshort(t.occurredAt),
            t.kind == TxKind.transfer
                ? (t.investId == null ? 'Transfer' : 'Investasi')
                : t.splits.isEmpty
                ? (r.category(t.categoryId)?.name ?? '-')
                : {
                    for (final s in t.splits)
                      r.category(s.categoryId)?.name ?? '-',
                  }.join(', '),
            t.memo,
            t.kind == TxKind.transfer
                ? [
                    ?r.account(t.accountId)?.name,
                    ?r.account(t.toAccountId)?.name,
                  ].join(' ke ')
                : r.account(t.accountId)?.name ?? '-',
            '${t.kind == TxKind.expense
                ? '-'
                : t.kind == TxKind.income
                ? '+'
                : ''}${money(t.amount)}',
          ],
    ],
  );
  return compute(_render, job);
}

Future<Uint8List> _render(_Report d) async {
  final regular = pw.Font.ttf(ByteData.sublistView(d.regular));
  final bold = pw.Font.ttf(ByteData.sublistView(d.bold));
  final title = d.title;
  const brand = PdfColor.fromInt(0xFF0F5C4D);
  const mute = PdfColor.fromInt(0xFF5B6475);
  const line = PdfColor.fromInt(0xFFE4E7EC);
  const red = PdfColor.fromInt(0xFFD92D20);
  const green = PdfColor.fromInt(0xFF067647);

  pw.Widget stat(String l, String v, PdfColor c) => pw.Expanded(
    child: pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: line),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(l, style: const pw.TextStyle(color: mute, fontSize: 9)),
          pw.SizedBox(height: 4),
          pw.Text(
            v,
            style: pw.TextStyle(font: bold, fontSize: 14, color: c),
          ),
        ],
      ),
    ),
  );

  pw.Widget catTable(String head, List<List<String>> rows) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(head, style: pw.TextStyle(font: bold, fontSize: 12)),
      pw.SizedBox(height: 6),
      pw.TableHelper.fromTextArray(
        headers: ['Kategori', 'Jumlah', '%'],
        data: rows,
        headerStyle: pw.TextStyle(
          font: bold,
          fontSize: 9,
          color: PdfColors.white,
        ),
        headerDecoration: const pw.BoxDecoration(color: brand),
        cellStyle: const pw.TextStyle(fontSize: 9),
        headerAlignment: pw.Alignment.centerLeft,
        cellAlignments: {
          1: pw.Alignment.centerRight,
          2: pw.Alignment.centerRight,
        },
        border: null,
        rowDecoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: line, width: .5)),
        ),
      ),
    ],
  );

  final doc = pw.Document(title: title, author: 'Celengin');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      maxPages: 1000,
      margin: const pw.EdgeInsets.all(36),
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
      header: (ctx) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 10),
        margin: const pw.EdgeInsets.only(bottom: 14),
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: brand, width: 1.5)),
        ),
        child: pw.Row(
          children: [
            pw.Text(
              'Celengin',
              style: pw.TextStyle(font: bold, fontSize: 16, color: brand),
            ),
            pw.Spacer(),
            pw.Text(
              title,
              style: const pw.TextStyle(color: mute, fontSize: 10),
            ),
          ],
        ),
      ),
      footer: (ctx) => pw.Row(
        children: [
          pw.Text(
            'Dibuat ${d.made}',
            style: const pw.TextStyle(color: mute, fontSize: 8),
          ),
          pw.Spacer(),
          pw.Text(
            'Halaman ${ctx.pageNumber} dari ${ctx.pagesCount}',
            style: const pw.TextStyle(color: mute, fontSize: 8),
          ),
        ],
      ),
      build: (ctx) => [
        pw.Text(title, style: pw.TextStyle(font: bold, fontSize: 20)),
        pw.Text(d.period, style: const pw.TextStyle(color: mute, fontSize: 10)),
        pw.SizedBox(height: 14),
        pw.Row(
          children: [
            stat('Pemasukan', d.inc, green),
            pw.SizedBox(width: 8),
            stat('Pengeluaran', d.exp, red),
            pw.SizedBox(width: 8),
            stat('Selisih', d.diff, d.up ? green : red),
          ],
        ),
        if (d.reimb case final reimb?)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 6),
            child: pw.Text(
              'Reimburse menunggu diganti: $reimb (tidak dihitung sebagai pengeluaran pribadi)',
              style: const pw.TextStyle(color: mute, fontSize: 9),
            ),
          ),
        pw.SizedBox(height: 18),
        if (d.yearly) ...[
          pw.Text('Per bulan', style: pw.TextStyle(font: bold, fontSize: 12)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['Bulan', 'Pemasukan', 'Pengeluaran', 'Selisih'],
            data: d.months,
            headerStyle: pw.TextStyle(
              font: bold,
              fontSize: 9,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(color: brand),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headerAlignment: pw.Alignment.centerLeft,
            cellAlignments: {
              1: pw.Alignment.centerRight,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
            },
            border: null,
            rowDecoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: line, width: .5)),
            ),
          ),
          pw.SizedBox(height: 18),
        ],
        catTable('Pengeluaran per kategori', d.expRows),
        pw.SizedBox(height: 18),
        if (d.incRows.isNotEmpty) ...[
          catTable('Pemasukan per sumber', d.incRows),
          pw.SizedBox(height: 18),
        ],
        if (!d.yearly) ...[
          pw.Text(
            'Semua transaksi',
            style: pw.TextStyle(font: bold, fontSize: 12),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['Tanggal', 'Kategori', 'Catatan', 'Dompet', 'Jumlah'],
            data: d.txns,
            headerStyle: pw.TextStyle(
              font: bold,
              fontSize: 8.5,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(color: brand),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            columnWidths: {
              0: const pw.FixedColumnWidth(48),
              1: const pw.FlexColumnWidth(2),
              2: const pw.FlexColumnWidth(3),
              3: const pw.FlexColumnWidth(2),
              4: const pw.FixedColumnWidth(80),
            },
            headerAlignment: pw.Alignment.centerLeft,
            cellAlignments: {4: pw.Alignment.centerRight},
            border: null,
            rowDecoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: line, width: .5)),
            ),
          ),
        ],
      ],
    ),
  );
  return doc.save();
}
