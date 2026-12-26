import 'dart:typed_data';

import '../core/format.dart';
import '../data/models.dart';
import '../domain/tax_recap.dart';
import 'xlsx.dart';

/// Rekap SPT di Excel: ringkasan, penghasilan, omzet, lalu satu lembar untuk
/// tiap tabel Lampiran 1 dengan urutan kolom yang sama seperti di Coretax.
Uint8List buildTaxXlsx(TaxRecap x, TaxYear t, Money m) =>
    encodeXlsx(taxSheets(x, t, m));

List<XSheet> taxSheets(TaxRecap x, TaxYear t, Money m) {
  final y = taxResult(x, t);
  List<XCell> head(List<String> h) => [
    for (final k in h) XCell.text(k, XStyle.header),
  ];

  final sum = XSheet('Ringkasan', widths: [38, 20, 60]);
  sum.add(head(['Rekap SPT ${x.year}', 'Rupiah', 'Keterangan']));
  void line(String name, int? v, [String note = '']) => sum.add([
    XCell.text(name),
    v == null ? XCell.empty : XCell.num(v),
    XCell.text(note),
  ]);
  line('Posisi harta dan utang', null, fdate(x.at));
  line('Total harta', x.assetTotal);
  line('Total utang', x.debts.total);
  line('Gaji neto', y.jobNet, 'Biaya jabatan ${m.plain(y.jobCost)}');
  line('Neto pekerjaan bebas', y.freeNet);
  line('Neto lainnya', y.otherNet);
  line('Zakat', y.zakat);
  line('PTKP', y.ptkp, t.ptkp);
  line('Penghasilan kena pajak', y.taxable);
  for (final (pct, part, tax) in y.layers) {
    line('PPh $pct%', tax, 'dari ${m.plain(part)}');
  }
  line('PPh terutang', y.tax);
  line('Kredit pajak', y.credit);
  line('Kurang bayar (minus = lebih bayar)', y.due);
  line('PPh final UMKM', y.umkmDue, 'Omzet ${m.plain(y.turnover)}');
  line(
    'Catatan',
    null,
    'Alat bantu dari catatan pribadi. Cocokkan dengan bukti potong dan dokumen aslinya.',
  );

  final sheets = [sum];
  if (x.income.rows.isNotEmpty) {
    final s = XSheet('Penghasilan', widths: [32, 28, 18])..filter = true;
    s.add(head(['Kategori', 'Jenis pajak', 'Diterima']));
    for (final r in x.income.rows) {
      s.add([
        XCell.text(r.name),
        XCell.text(r.kind!.label),
        XCell.num(r.value!),
      ]);
    }
    sheets.add(s);
  }
  if (y.turnover > 0) {
    final s = XSheet('Omzet per bulan', widths: [16, 18, 18, 18]);
    s.add(head(['Bulan', 'Omzet', 'Kena pajak', 'PPh final 0,5%']));
    for (final u in y.umkm) {
      s.add([
        XCell.text(bulanPanjang[u.month - 1]),
        XCell.num(u.omzet),
        XCell.num(u.taxable),
        XCell.num(u.tax),
      ]);
    }
    s.add([
      XCell.text('Total', XStyle.bold),
      for (final c in ['B', 'C', 'D']) XCell.formula('SUM(${c}2:${c}13)'),
    ]);
    sheets.add(s);
  }
  for (final part in [...x.assets, x.debts]) {
    if (part.rows.isEmpty) continue;
    final columns = part.table!.columns;
    final s = XSheet(
      part.title,
      widths: [
        for (final c in columns)
          c == 'Kode'
              ? 8
              : c == 'Deskripsi' || c == 'Alamat'
              ? 34
              : 20,
      ],
    );
    s.add(head(columns));
    for (final r in part.rows) {
      s.add([
        for (final c in columns)
          switch (r.cell(c)) {
            final int v => XCell.num(
              v,
              c.startsWith('Tahun') ? XStyle.normal : XStyle.money,
            ),
            final String v => XCell.text(v),
            _ => XCell.empty,
          },
      ]);
    }
    sheets.add(s);
  }
  return sheets;
}
