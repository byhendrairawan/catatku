import 'dart:typed_data';

import '../data/invest_ops.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../domain/invest.dart';
import '../domain/invest_income.dart';
import '../domain/invest_return.dart';
import 'xlsx.dart';

XCell _t(String v) => XCell.text(v);
List<XCell> _head(List<String> names) => [
  for (final n in names) XCell.text(n, XStyle.header),
];

/// Laporan investasi: aset, semua catatan, dan rekap per tahun.
Uint8List buildInvestXlsx(Repository r, DateTime now) {
  final list = r.investments;
  final assets = XSheet(
    'Aset',
    widths: [28, 18, 10, 22, 16, 16, 14, 18, 18, 20, 18, 18, 18, 14],
  )..filter = true;
  assets.add(
    _head([
      'Nama',
      'Jenis',
      'Kode',
      'Disimpan di',
      'Jumlah',
      'Harga per unit',
      'Tanggal harga',
      'Modal',
      'Nilai',
      'Untung belum dijual',
      'Untung terjual',
      'Hasil diterima',
      'Hasil per tahun (%)',
      'Jatuh tempo',
    ]),
  );
  for (final i in list) {
    final k = investKindOf(i.kind);
    final s = investStat(i, now);
    final p = quoteAt(i, now);
    final y = yearlyReturn(investFlows([i], until: now), s.value, now);
    final due = dueOf(i, now);
    assets.add([
      _t(i.name),
      _t(k.label),
      _t(i.code),
      _t(liveAccount(r, i.accountId)?.name ?? ''),
      k.byValue ? XCell.empty : XCell.num(s.qty, XStyle.normal),
      k.byValue || p == null ? XCell.empty : XCell.num(p.price, XStyle.normal),
      p == null ? XCell.empty : XCell.date(p.on),
      XCell.num(s.cost),
      XCell.num(s.value),
      XCell.num(s.gain),
      XCell.num(s.realized),
      XCell.num(s.income),
      y == null
          ? XCell.empty
          : XCell.num((y * 1000).round() / 10, XStyle.normal),
      due == null ? XCell.empty : XCell.date(due),
    ]);
  }

  final trades = XSheet('Catatan', widths: [14, 28, 18, 16, 18, 16, 18, 22, 30])
    ..filter = true;
  trades.add(
    _head([
      'Tanggal',
      'Aset',
      'Catatan',
      'Jumlah',
      'Nilai',
      'Biaya/potongan',
      'Uang keluar/masuk',
      'Dompet',
      'Keterangan',
    ]),
  );
  final all = [
    for (final i in list)
      for (final t in i.trades) (i, t),
  ]..sort((a, b) => a.$2.at.compareTo(b.$2.at));
  for (final (i, t) in all) {
    trades.add([
      XCell.date(t.at),
      _t(i.name),
      _t(switch (t.kind) {
        TradeKind.buy => 'Beli',
        TradeKind.sell => 'Jual',
        TradeKind.income => 'Hasil',
        TradeKind.bonus => 'Bonus',
        TradeKind.split => 'Pecah saham x${fmtUnits(t.ratio, digits: 4)}',
      }),
      t.qty > 0 && !investKindOf(i.kind).byValue
          ? XCell.num(t.qty, XStyle.normal)
          : XCell.empty,
      XCell.num(t.amount),
      XCell.num(t.fee),
      XCell.num(t.kind == TradeKind.buy ? -t.cash : t.cash),
      _t(r.account(tradeAccountId(r, t.id))?.name ?? ''),
      _t(t.note),
    ]);
  }

  final years = XSheet('Per tahun', widths: [10, 18, 18, 18, 18, 18, 18, 18]);
  years.add(
    _head([
      'Tahun',
      'Dibelikan',
      'Penjualan sebelum biaya',
      'Diterima dari penjualan',
      'Untung terjual',
      'Dividen, bunga, kupon',
      'Biaya jual beli',
      'Potongan dari hasil',
    ]),
  );
  for (final y in investYears(list, now).reversed) {
    years.add([
      _t('${y.year}'),
      XCell.num(y.bought),
      XCell.num(y.soldGross),
      XCell.num(y.sold),
      XCell.num(y.realized),
      XCell.num(y.income),
      XCell.num(y.fees),
      XCell.num(y.withheld),
    ]);
  }
  return encodeXlsx([assets, trades, years]);
}
