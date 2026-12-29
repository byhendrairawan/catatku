/// Mencatat jual/beli/hasil investasi beserta uangnya.
///
/// Membeli aset bukan pengeluaran: uangnya hanya berpindah bentuk. Jadi beli
/// dicatat sebagai transfer keluar tanpa akun tujuan, jual sebagai transfer
/// masuk tanpa akun asal. Saldo dompet berubah, statistik belanja tidak.
/// Dividen dan bunga adalah pemasukan biasa. Transaksinya memakai id yang sama
/// dengan catatan investasinya, dan menghapus salah satu ikut menghapus
/// pasangannya (lihat txn_links.dart).
library;

import '../domain/invest.dart';
import '../domain/pocket.dart' show withPocket;
import 'models.dart';
import 'repository.dart';
import 'txn_links.dart' show TxnSnapshot;

/// Transaksi uang (yang belum dihapus) milik catatan [tradeId].
Txn? tradeTxn(Repository r, String tradeId) {
  final t = r.byId(tTxns, tradeId) as Txn?;
  return t == null || t.deleted ? null : t;
}

/// Dompet yang dipakai catatan [tradeId]; null bila tidak menyentuh dompet.
String? tradeAccountId(Repository r, String tradeId) {
  final t = tradeTxn(r, tradeId);
  return t?.accountId ?? t?.toAccountId;
}

/// Dompet yang biasanya dipakai [i] untuk [kind]: yang terakhir dipakai untuk
/// hal yang sama, lalu dompet penyimpan asetnya.
Account? usualWallet(Repository r, Investment i, TradeKind kind) {
  for (final t in sortedTrades(i).reversed) {
    if (t.kind == kind) return liveAccount(r, tradeAccountId(r, t.id));
  }
  return liveAccount(r, i.accountId);
}

/// Dompet [id] yang belum dihapus.
Account? liveAccount(Repository r, String? id) {
  final a = r.account(id);
  return a == null || a.deleted ? null : a;
}

String tradeMemo(Investment i, InvestTrade t) {
  final q = qtyLabel(investKindOf(i.kind), t.qty);
  final what = switch (t.kind) {
    TradeKind.buy => 'Beli',
    TradeKind.sell => 'Jual',
    TradeKind.income => 'Hasil',
    TradeKind.bonus => 'Bonus',
    TradeKind.split => 'Pecah saham',
  };
  return [
    '$what ${i.name}${t.kind == TradeKind.income || q.isEmpty ? '' : ' $q'}',
    if (t.note.isNotEmpty) t.note,
  ].join(' · ');
}

/// Kategori pemasukan untuk dividen dan bunga.
String? _incomeCategory(Repository r) =>
    (r.byPath(TxKind.income, 'Investasi') ??
            r.byPath(TxKind.income, 'Bunga & cashback'))
        ?.id;

/// Menyimpan [t] ke [i]. [accountId] null berarti tidak memindahkan uang
/// dompet, mis. aset yang sudah dimiliki sebelum memakai aplikasi.
Future<void> saveTrade(
  Repository r,
  Investment i,
  InvestTrade t, {
  String? accountId,
}) async {
  final old = i.trades.where((x) => x.id == t.id).firstOrNull;
  final oldMemo = old == null ? null : tradeMemo(i, old);
  i.trades
    ..removeWhere((x) => x.id == t.id)
    ..add(t);
  i.trades = sortedTrades(i);

  final found = r.txn(t.id);
  // Yang sudah dihapus permanen tinggal penanda kosong: buat catatan baru.
  final had = found == null || found.purged ? null : found;
  final out = <Entity>[i];
  if (accountId == null) {
    if (had != null && !had.deleted) out.add(had..deleted = true);
  } else {
    final now = DateTime.now();
    final clock = had?.occurredAt ?? now;
    final x =
        had ??
        Txn(
          id: t.id,
          bookId: r.defaultBookId,
          kind: TxKind.transfer,
          amount: 0,
          occurredAt: now,
        );
    final income = t.kind == TradeKind.income;
    if (income && x.kind != TxKind.income) x.categoryId = _incomeCategory(r);
    if (!income) x.categoryId = null;
    // Catatan yang sudah diubah sendiri (mis. ditambah tagar) dibiarkan.
    if (had == null || had.memo == oldMemo) x.memo = tradeMemo(i, t);
    x
      ..deleted = false
      ..kind = income ? TxKind.income : TxKind.transfer
      ..amount = t.cash
      ..accountId = t.kind == TradeKind.sell ? null : accountId
      ..toAccountId = t.kind == TradeKind.sell ? accountId : null
      ..occurredAt = DateTime(
        t.at.year,
        t.at.month,
        t.at.day,
        clock.hour,
        clock.minute,
        clock.second,
      )
      ..investId = i.id;
    x.extra.remove('invest_trade');
    out.add(x);
  }
  await r.upsertAll(out);
}

/// Menghapus satu catatan beserta uangnya. Hasilnya untuk "Batalkan".
Future<TxnSnapshot> deleteTrade(
  Repository r,
  Investment i,
  InvestTrade t,
) async {
  final x = tradeTxn(r, t.id);
  final before = [
    (tInvestments, i.toJson()),
    if (x != null) (tTxns, x.toJson()),
  ];
  i.trades.removeWhere((y) => y.id == t.id);
  if (x != null) {
    x
      ..deleted = true
      ..extra['invest_trade'] = t.toJson();
  }
  await r.upsertAll([i, ?x]);
  return before;
}

/// Menghapus aset beserta semua uang yang tercatat untuknya.
Future<TxnSnapshot> deleteInvestment(Repository r, Investment i) async {
  final txns = [for (final t in i.trades) ?tradeTxn(r, t.id)];
  final before = [
    (tInvestments, i.toJson()),
    for (final x in txns) (tTxns, x.toJson()),
  ];
  i.deleted = true;
  for (final x in txns) {
    x.deleted = true;
  }
  await r.upsertAll([i, ...txns]);
  return before;
}

/// Judul catatan transfer: beli/jual investasi bukan transfer antar dompet.
String transferName(Txn t) => t.investId == null ? 'Transfer' : 'Investasi';

/// "BCA → Dompet", atau "BCA → Emas Antam" untuk investasi.
String transferRoute(Repository r, Txn t) {
  final asset = r.investment(t.investId)?.name;
  final from = r.account(t.accountId) == null
      ? asset ?? '—'
      : withPocket(r.account(t.accountId), t.pocketId);
  final to = r.account(t.toAccountId) == null
      ? asset ?? '—'
      : withPocket(r.account(t.toAccountId), t.toPocketId);
  return '$from → $to';
}
