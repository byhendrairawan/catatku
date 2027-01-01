import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';

export 'share_files.dart';

/// Nota/faktur PDF ukuran A5 yang siap dikirim ke pelanggan.
Future<Uint8List> buildInvoicePdf(Repository r, Invoice inv) async {
  final regular = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Figtree-500.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Figtree-700.ttf'),
  );
  final m = Money(r.settings);
  final book = r.book(inv.bookId);
  final c = r.contact(inv.contactId);
  const brand = PdfColor.fromInt(0xFF0F5C4D);
  const mute = PdfColor.fromInt(0xFF5B6475);
  const line = PdfColor.fromInt(0xFFE4E7EC);
  final sale = inv.kind == InvoiceKind.sale;
  String qty(num q) => q == q.roundToDouble() ? '${q.round()}' : '$q';

  pw.Widget row(String l, String v, {bool strong = false}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 2),
    child: pw.Row(
      children: [
        pw.Expanded(
          child: pw.Text(
            l,
            style: pw.TextStyle(
              font: strong ? bold : regular,
              color: strong ? PdfColors.black : mute,
            ),
          ),
        ),
        pw.Text(
          v,
          style: pw.TextStyle(
            font: strong ? bold : regular,
            fontSize: strong ? 12 : 10,
          ),
        ),
      ],
    ),
  );

  final doc = pw.Document(
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );
  doc.addPage(
    // Nota panjang berlanjut ke halaman berikutnya.
    pw.MultiPage(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(28),
      maxPages: 1000,
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      build: (_) => [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    book?.shopName ?? 'Usaha',
                    style: pw.TextStyle(font: bold, fontSize: 16, color: brand),
                  ),
                  if ((book?.shopAddress ?? '').isNotEmpty)
                    pw.Text(
                      book!.shopAddress,
                      style: const pw.TextStyle(color: mute, fontSize: 9),
                    ),
                  if ((book?.shopPhone ?? '').isNotEmpty)
                    pw.Text(
                      book!.shopPhone,
                      style: const pw.TextStyle(color: mute, fontSize: 9),
                    ),
                ],
              ),
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  sale ? 'NOTA' : 'NOTA PEMBELIAN',
                  style: pw.TextStyle(font: bold, fontSize: 13),
                ),
                pw.Text(inv.number, style: const pw.TextStyle(fontSize: 9)),
                pw.Text(
                  fdate(inv.date),
                  style: const pw.TextStyle(color: mute, fontSize: 9),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 14),
        if (c != null) ...[
          pw.Text(
            sale ? 'Kepada' : 'Dari',
            style: const pw.TextStyle(color: mute, fontSize: 9),
          ),
          pw.Text(c.name, style: pw.TextStyle(font: bold)),
          if (c.phone.isNotEmpty)
            pw.Text(c.phone, style: const pw.TextStyle(fontSize: 9)),
          if (c.address.isNotEmpty)
            pw.Text(
              c.address,
              style: const pw.TextStyle(fontSize: 9, color: mute),
            ),
          pw.SizedBox(height: 12),
        ],
        pw.TableHelper.fromTextArray(
          headers: ['Barang', 'Qty', 'Harga', 'Jumlah'],
          data: [
            for (final l in inv.lines)
              [l.name, qty(l.qty), m.plain(l.price), m.plain(l.total)],
          ],
          headerStyle: pw.TextStyle(
            font: bold,
            fontSize: 9,
            color: PdfColors.white,
          ),
          headerDecoration: const pw.BoxDecoration(color: brand),
          cellStyle: const pw.TextStyle(fontSize: 9),
          headerAlignment: pw.Alignment.centerLeft,
          cellAlignments: {
            1: pw.Alignment.center,
            2: pw.Alignment.centerRight,
            3: pw.Alignment.centerRight,
          },
          columnWidths: {
            0: const pw.FlexColumnWidth(4),
            1: const pw.FlexColumnWidth(1),
            2: const pw.FlexColumnWidth(2),
            3: const pw.FlexColumnWidth(2),
          },
          border: const pw.TableBorder(
            horizontalInside: pw.BorderSide(color: line, width: .5),
          ),
        ),
        pw.SizedBox(height: 10),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.SizedBox(
            width: 200,
            child: pw.Column(
              children: [
                row('Subtotal', m.plain(inv.subtotal)),
                if (inv.discount > 0)
                  row('Diskon', '-${m.plain(inv.discount)}'),
                if (inv.shipping > 0) row('Ongkir', m.plain(inv.shipping)),
                pw.Divider(color: line),
                row('Total', m.plain(inv.total), strong: true),
                row('Dibayar', m.plain(inv.paid)),
                row(
                  inv.settled ? 'Status' : 'Sisa',
                  inv.settled ? 'LUNAS' : m.plain(inv.remaining),
                  strong: !inv.settled,
                ),
                if (!inv.settled && inv.due != null)
                  row('Jatuh tempo', fdate(inv.due!)),
              ],
            ),
          ),
        ),
        pw.SizedBox(height: 24),
        if ((book?.invoiceNote ?? '').isNotEmpty)
          pw.Text(book!.invoiceNote, style: const pw.TextStyle(fontSize: 9)),
        if (inv.memo.isNotEmpty)
          pw.Text(
            inv.memo,
            style: const pw.TextStyle(fontSize: 9, color: mute),
          ),
        pw.SizedBox(height: 6),
        pw.Text(
          'Terima kasih.',
          style: pw.TextStyle(font: bold, color: brand, fontSize: 10),
        ),
      ],
    ),
  );
  return doc.save();
}

/// Struk kasir untuk printer termal, lebar 58 atau 80 mm sesuai profil usaha.
/// Panjang halaman mengikuti isi.
Future<Uint8List> buildReceiptPdf(Repository r, Invoice inv) async {
  final regular = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Figtree-500.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Figtree-700.ttf'),
  );
  final m = Money(r.settings);
  final book = r.book(inv.bookId);
  final wide = book?.receiptWidth == 80;
  final size = wide ? 9.0 : 8.0;
  final pay = r.allTxns.where((t) => t.invoiceId == inv.id).firstOrNull;
  final strong = pw.TextStyle(font: bold);

  pw.Widget center(String t, [pw.TextStyle? s]) => pw.Center(
    child: pw.Text(t, textAlign: pw.TextAlign.center, style: s),
  );
  pw.Widget row(String a, String b, {pw.TextStyle? style}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 1),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(child: pw.Text(a, style: style)),
        pw.SizedBox(width: 6),
        pw.Text(b, style: style),
      ],
    ),
  );
  pw.Widget rule() => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 4),
    child: pw.Divider(
      height: 1,
      thickness: .6,
      borderStyle: pw.BorderStyle.dashed,
    ),
  );

  final doc = pw.Document(
    theme: pw.ThemeData.withFont(base: regular, bold: bold).copyWith(
      defaultTextStyle: pw.TextStyle(font: regular, fontSize: size),
    ),
  );
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat(
        (wide ? 80 : 58) * PdfPageFormat.mm,
        double.infinity,
        // Kepala cetak termal tidak menjangkau tepi kertas.
        marginAll: (wide ? 4 : 3) * PdfPageFormat.mm,
      ),
      build: (_) => pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          center(
            book?.shopName ?? 'Usaha',
            pw.TextStyle(font: bold, fontSize: size + 3),
          ),
          if ((book?.shopAddress ?? '').isNotEmpty) center(book!.shopAddress),
          if ((book?.shopPhone ?? '').isNotEmpty) center(book!.shopPhone),
          rule(),
          row(inv.number, '${fdate(inv.date)} ${ftime(inv.date)}'),
          if (r.contact(inv.contactId) case final c?) row('Pelanggan', c.name),
          rule(),
          for (final l in inv.lines) ...[
            pw.Text(l.name),
            row('  ${fmtQty(l.qty)} x ${m.number(l.price)}', m.number(l.total)),
          ],
          rule(),
          if (inv.discount > 0 || inv.shipping > 0)
            row('Subtotal', m.number(inv.subtotal)),
          if (inv.discount > 0) row('Diskon', '-${m.number(inv.discount)}'),
          if (inv.shipping > 0) row('Ongkir', m.number(inv.shipping)),
          row('Total', m.plain(inv.total), style: strong),
          if (inv.cashGiven > 0) ...[
            row('Tunai', m.number(inv.cashGiven)),
            row('Kembali', m.number(inv.change)),
          ] else if (pay != null)
            row(
              r.account(pay.accountId)?.name ?? 'Dibayar',
              m.number(inv.paid),
            ),
          if (!inv.settled) row('Belum dibayar', m.number(inv.remaining)),
          rule(),
          if ((book?.invoiceNote ?? '').isNotEmpty) center(book!.invoiceNote),
          center('Terima kasih'),
          pw.SizedBox(height: 8),
        ],
      ),
    ),
  );
  return doc.save();
}
