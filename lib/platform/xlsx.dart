import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../core/presets.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../domain/month.dart' show businessOnly;

/// Gaya sel yang tersedia di berkas (urutan = indeks cellXfs di styles.xml).
enum XStyle { normal, header, date, time, money, moneyBold, bold, month }

/// Sel: teks, angka, tanggal, atau rumus.
class XCell {
  const XCell._(this.value, this.style, {this.formula});
  final Object? value;
  final XStyle style;
  final String? formula;

  factory XCell.text(String v, [XStyle s = XStyle.normal]) => XCell._(v, s);
  factory XCell.num(num v, [XStyle s = XStyle.money]) => XCell._(v, s);
  factory XCell.date(DateTime d) => XCell._(excelDate(d), XStyle.date);
  factory XCell.time(DateTime d) =>
      XCell._((d.hour * 60 + d.minute) / 1440, XStyle.time);
  factory XCell.month(DateTime d) =>
      XCell._(excelDate(DateTime(d.year, d.month)), XStyle.month);
  factory XCell.formula(String f, [XStyle s = XStyle.moneyBold]) =>
      XCell._(null, s, formula: f);
  static const empty = XCell._(null, XStyle.normal);
}

class XSheet {
  XSheet(this.name, {required this.widths, this.freezeHeader = true});
  final String name;
  final List<double> widths;
  final bool freezeHeader;
  final rows = <List<XCell>>[];
  bool filter = false;
  void add(List<XCell> row) => rows.add(row);
}

/// Nomor seri tanggal Excel (hari sejak 30 Desember 1899).
double excelDate(DateTime d) {
  final day = DateTime.utc(d.year, d.month, d.day);
  return day.difference(DateTime.utc(1899, 12, 30)).inDays.toDouble();
}

/// Nama kolom Excel: 0 → A, 25 → Z, 26 → AA.
String colName(int i) {
  var n = i + 1;
  var s = '';
  while (n > 0) {
    final m = (n - 1) % 26;
    s = String.fromCharCode(65 + m) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    // Karakter kendali tidak sah di XML (kecuali tab dan baris baru).
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

/// Menyusun berkas .xlsx (Office Open XML) tanpa pustaka tambahan.
Uint8List encodeXlsx(List<XSheet> sheets) {
  final a = Archive();
  void put(String name, String xml) {
    final bytes = utf8.encode(xml);
    a.addFile(ArchiveFile.bytes(name, bytes));
  }

  const head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';
  const ns =
      'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"';
  put(
    '[Content_Types].xml',
    '$head<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '${[for (var i = 1; i <= sheets.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
        '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
        '</Types>',
  );
  put(
    '_rels/.rels',
    '$head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'
        '</Relationships>',
  );
  final now = DateTime.now().toUtc().toIso8601String().split('.').first;
  put(
    'docProps/core.xml',
    '$head<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
        'xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
        '<dc:title>Celengin</dc:title><dc:creator>Celengin</dc:creator>'
        '<dcterms:created xsi:type="dcterms:W3CDTF">${now}Z</dcterms:created>'
        '</cp:coreProperties>',
  );
  final names = <String>{};
  String sheetName(String n) {
    var s = n.replaceAll(RegExp(r'[\\/?*\[\]:]'), ' ');
    if (s.length > 31) s = s.substring(0, 31);
    var out = s;
    for (var i = 2; !names.add(out); i++) {
      out = '${s.substring(0, s.length.clamp(0, 28))} $i';
    }
    return out;
  }

  put(
    'xl/workbook.xml',
    '$head<workbook $ns><bookViews><workbookView/></bookViews><sheets>'
        '${[for (var i = 0; i < sheets.length; i++) '<sheet name="${_esc(sheetName(sheets[i].name))}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
        '</sheets>'
        '${_definedNames(sheets)}'
        '</workbook>',
  );
  put(
    'xl/_rels/workbook.xml.rels',
    '$head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '${[for (var i = 0; i < sheets.length; i++) '<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>'].join()}'
        '<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>',
  );
  put('xl/styles.xml', '$head$_styles');
  for (var i = 0; i < sheets.length; i++) {
    put('xl/worksheets/sheet${i + 1}.xml', '$head${_sheetXml(sheets[i], ns)}');
  }
  return ZipEncoder().encodeBytes(a);
}

String _definedNames(List<XSheet> sheets) {
  final b = StringBuffer();
  for (var i = 0; i < sheets.length; i++) {
    final s = sheets[i];
    if (!s.filter || s.rows.length < 2) continue;
    final cols = s.rows.first.length;
    b.write(
      '<definedName name="_xlnm._FilterDatabase" localSheetId="$i" hidden="1">'
      "'${_esc(s.name)}'!\$A\$1:\$${colName(cols - 1)}\$${s.rows.length}"
      '</definedName>',
    );
  }
  return b.isEmpty ? '' : '<definedNames>$b</definedNames>';
}

String _sheetXml(XSheet s, String ns) {
  final b = StringBuffer('<worksheet $ns>');
  if (s.freezeHeader && s.rows.isNotEmpty) {
    b.write(
      '<sheetViews><sheetView workbookViewId="0">'
      '<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>'
      '</sheetView></sheetViews>',
    );
  }
  b.write('<cols>');
  for (var i = 0; i < s.widths.length; i++) {
    b.write(
      '<col min="${i + 1}" max="${i + 1}" width="${s.widths[i]}" customWidth="1"/>',
    );
  }
  b.write('</cols><sheetData>');
  for (var r = 0; r < s.rows.length; r++) {
    b.write('<row r="${r + 1}">');
    final row = s.rows[r];
    for (var c = 0; c < row.length; c++) {
      final cell = row[c];
      final ref = '${colName(c)}${r + 1}';
      final st = cell.style.index;
      final v = cell.value;
      if (cell.formula != null) {
        b.write('<c r="$ref" s="$st"><f>${_esc(cell.formula!)}</f></c>');
      } else if (v is num) {
        b.write('<c r="$ref" s="$st"><v>$v</v></c>');
      } else if (v is String && v.isNotEmpty) {
        b.write(
          '<c r="$ref" s="$st" t="inlineStr"><is><t xml:space="preserve">${_esc(v)}</t></is></c>',
        );
      } else if (st != 0) {
        b.write('<c r="$ref" s="$st"/>');
      }
    }
    b.write('</row>');
  }
  b.write('</sheetData>');
  if (s.filter && s.rows.length > 1) {
    b.write(
      '<autoFilter ref="A1:${colName(s.rows.first.length - 1)}${s.rows.length}"/>',
    );
  }
  b.write('</worksheet>');
  return b.toString();
}

const _styles =
    '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<numFmts count="3">'
    '<numFmt numFmtId="164" formatCode="dd/mm/yyyy"/>'
    '<numFmt numFmtId="165" formatCode="hh:mm"/>'
    '<numFmt numFmtId="166" formatCode="mmmm yyyy"/>'
    '</numFmts>'
    '<fonts count="3">'
    '<font><sz val="11"/><name val="Calibri"/></font>'
    '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>'
    '<font><b/><sz val="11"/><name val="Calibri"/></font>'
    '</fonts>'
    '<fills count="3">'
    '<fill><patternFill patternType="none"/></fill>'
    '<fill><patternFill patternType="gray125"/></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FF0F5C4D"/><bgColor indexed="64"/></patternFill></fill>'
    '</fills>'
    '<borders count="2">'
    '<border><left/><right/><top/><bottom/><diagonal/></border>'
    '<border><left/><right/><top style="thin"><color rgb="FF0F5C4D"/></top><bottom/><diagonal/></border>'
    '</borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="8">'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>'
    '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="3" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="3" fontId="2" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1"/>'
    '<xf numFmtId="0" fontId="2" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1"/>'
    '<xf numFmtId="166" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '</cellXfs>'
    '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
    '</styleSheet>';

// ---------------------------------------------------------------- isi Celengin

const _kindLabel = {
  TxKind.expense: 'Pengeluaran',
  TxKind.income: 'Pemasukan',
  TxKind.transfer: 'Transfer',
};

List<XCell> _header(List<String> h) => [
  for (final x in h) XCell.text(x, XStyle.header),
];

/// Ekspor seluruh data ke Excel: Transaksi, Ringkasan bulanan, Kategori, Dompet.
Uint8List buildXlsx(Repository r) => encodeXlsx(xlsxSheets(r));

List<XSheet> xlsxSheets(Repository r) {
  final list = [...r.allTxns]
    ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));

  String catName(String? id) => r.category(id)?.name ?? '';
  String parentName(String? id) {
    final c = r.category(id);
    final p = r.category(c?.parentId);
    return p == null || p.deleted ? catName(id) : p.name;
  }

  String subName(String? id) {
    final c = r.category(id);
    final p = r.category(c?.parentId);
    return p == null || p.deleted ? '' : c!.name;
  }

  // 1. Transaksi
  final tx = XSheet(
    'Transaksi',
    widths: [12, 7, 13, 18, 18, 16, 16, 14, 14, 14, 14, 36],
  )..filter = true;
  tx.add(
    _header([
      'Tanggal',
      'Jam',
      'Jenis',
      'Kategori',
      'Subkategori',
      'Dompet',
      'Ke dompet',
      'Pemasukan',
      'Pengeluaran',
      'Jumlah',
      'Buku',
      'Catatan',
    ]),
  );
  // Transaksi split ditulis satu baris per kategori supaya total per kategori
  // (filter/pivot di Excel) tetap benar; jumlah semua baris = jumlah transaksi.
  var rows = 0;
  for (final t in list) {
    final parts = t.kind == TxKind.transfer ? [(null, t.amount)] : t.parts;
    for (final (cat, amount) in parts) {
      final signed = switch (t.kind) {
        TxKind.income => amount,
        TxKind.expense => -amount,
        TxKind.transfer => 0,
      };
      tx.add([
        XCell.date(t.occurredAt),
        XCell.time(t.occurredAt),
        XCell.text(_kindLabel[t.kind]!),
        XCell.text(t.kind == TxKind.transfer ? '' : parentName(cat)),
        XCell.text(t.kind == TxKind.transfer ? '' : subName(cat)),
        XCell.text(r.account(t.accountId)?.name ?? ''),
        XCell.text(r.account(t.toAccountId)?.name ?? ''),
        t.kind == TxKind.income ? XCell.num(amount) : XCell.empty,
        t.kind == TxKind.expense ? XCell.num(amount) : XCell.empty,
        t.kind == TxKind.transfer ? XCell.num(amount) : XCell.num(signed),
        XCell.text(r.book(t.bookId)?.name ?? ''),
        XCell.text(
          parts.length > 1
              ? '${t.memo} (split ${parts.length})'.trim()
              : t.memo,
        ),
      ]);
      rows++;
    }
  }
  if (rows > 0) {
    final n = rows + 1;
    tx.add([
      XCell.text('Total', XStyle.bold),
      for (var i = 0; i < 6; i++) XCell.text('', XStyle.bold),
      XCell.formula('SUM(H2:H$n)'),
      XCell.formula('SUM(I2:I$n)'),
      XCell.formula('H${n + 1}-I${n + 1}'),
      XCell.text('', XStyle.bold),
      XCell.text('', XStyle.bold),
    ]);
  }

  // 2. Ringkasan bulanan (tanpa transfer dan reimburse, seperti statistik).
  // Bulannya mengikuti tanggal awal bulan keuangan.
  final start = r.settings.monthStart;
  // Buku usaha punya laporannya sendiri, sama seperti statistik dan PDF.
  final biz = businessOnly(r);
  final months = <DateTime, (int, int)>{};
  for (final t in list) {
    if (t.kind == TxKind.transfer || !t.personal) continue;
    if (biz.contains(t.bookId)) continue;
    final d = t.occurredAt;
    final k = DateTime(d.year, d.month - (d.day < start ? 1 : 0));
    final v = months[k] ?? (0, 0);
    months[k] = t.kind == TxKind.income
        ? (v.$1 + t.amount, v.$2)
        : (v.$1, v.$2 + t.amount);
  }
  final sum = XSheet('Ringkasan bulanan', widths: [18, 16, 16, 16, 14]);
  sum.add(
    _header(['Bulan', 'Pemasukan', 'Pengeluaran', 'Selisih', 'Tabungan %']),
  );
  final keys = months.keys.toList()..sort();
  for (var i = 0; i < keys.length; i++) {
    final row = i + 2;
    final v = months[keys[i]]!;
    sum.add([
      XCell.month(keys[i]),
      XCell.num(v.$1),
      XCell.num(v.$2),
      XCell.formula('B$row-C$row', XStyle.money),
      XCell.formula('IF(B$row=0,0,ROUND(D$row/B$row*100,1))', XStyle.normal),
    ]);
  }
  if (keys.isNotEmpty) {
    final n = keys.length + 1;
    sum.add([
      XCell.text('Total', XStyle.bold),
      XCell.formula('SUM(B2:B$n)'),
      XCell.formula('SUM(C2:C$n)'),
      XCell.formula('SUM(D2:D$n)'),
      XCell.text('', XStyle.bold),
    ]);
  }

  // 3. Kategori
  final cats = <(TxKind, String), (int, int)>{};
  for (final t in list) {
    if (t.kind == TxKind.transfer || !t.personal) continue;
    if (biz.contains(t.bookId)) continue;
    for (final (id, a) in t.parts) {
      final k = (t.kind, parentName(id));
      final v = cats[k] ?? (0, 0);
      cats[k] = (v.$1 + 1, v.$2 + a);
    }
  }
  final cat = XSheet('Kategori', widths: [22, 14, 12, 16])..filter = true;
  cat.add(_header(['Kategori', 'Jenis', 'Transaksi', 'Total']));
  final ck = cats.keys.toList()
    ..sort((a, b) {
      final k = a.$1.index.compareTo(b.$1.index);
      return k != 0 ? k : cats[b]!.$2.compareTo(cats[a]!.$2);
    });
  for (final k in ck) {
    cat.add([
      XCell.text(k.$2.isEmpty ? 'Tanpa kategori' : k.$2),
      XCell.text(_kindLabel[k.$1]!),
      XCell.num(cats[k]!.$1, XStyle.normal),
      XCell.num(cats[k]!.$2),
    ]);
  }

  // 4. Dompet
  final acc = XSheet('Dompet', widths: [22, 14, 16]);
  acc.add(_header(['Dompet', 'Jenis', 'Saldo']));
  for (final a in r.accounts) {
    acc.add([
      XCell.text(a.name),
      XCell.text(kindOf(a.kind).label),
      XCell.num(r.balanceOf(a)),
    ]);
  }
  if (r.accounts.isNotEmpty) {
    acc.add([
      XCell.text('Total', XStyle.bold),
      XCell.text('', XStyle.bold),
      XCell.formula('SUM(C2:C${r.accounts.length + 1})'),
    ]);
  }
  return [tx, sum, cat, acc];
}
