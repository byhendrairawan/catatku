/// Bahan mengisi SPT Tahunan orang pribadi dari catatan setahun. Susunannya
/// mengikuti tabel harta di Coretax (kas, piutang, investasi, harta bergerak,
/// harta lainnya) dan utang akhir tahun. Hanya alat bantu: angka resminya
/// tetap dari bukti potong dan dokumen masing-masing.
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'asset.dart';
import 'calc.dart';
import 'invest.dart';

class TaxRow {
  const TaxRow(this.name, this.value, {this.cost, this.note = ''});
  final String name;

  /// Nilai per akhir tahun. Null = belum diketahui, diisi sendiri.
  final int? value;

  /// Harga perolehan bila diketahui.
  final int? cost;
  final String note;
}

class TaxSection {
  const TaxSection(this.title, this.rows, {this.hint = ''});
  final String title, hint;
  final List<TaxRow> rows;
  int get total => rows.fold(0, (a, r) => a + (r.value ?? 0));
}

class TaxRecap {
  const TaxRecap({
    required this.year,
    required this.at,
    required this.income,
    required this.business,
    required this.zakat,
    required this.assets,
    required this.debts,
  });
  final int year;

  /// Tanggal posisi harta: 31 Desember, atau hari ini bila tahunnya berjalan.
  final DateTime at;
  final TaxSection income, debts;

  /// Uang masuk tiap buku usaha.
  final TaxSection business;
  final int zakat;
  final List<TaxSection> assets;

  int get assetTotal => assets.fold(0, (a, s) => a + s.total);
  bool get isEmpty =>
      income.rows.isEmpty &&
      business.rows.isEmpty &&
      debts.rows.isEmpty &&
      assets.every((s) => s.rows.isEmpty);
}

TaxRecap taxRecap(Repository r, int year, DateTime now) {
  final last = DateTime(year, 12, 31);
  final today = DateTime(now.year, now.month, now.day);
  final at = today.isBefore(last) ? today : last;
  final end = DateTime(at.year, at.month, at.day, 23, 59, 59, 999);
  final biz = {
    for (final b in r.books)
      if (b.business) b.id: b.name,
  };
  final past = [
    for (final t in r.allTxns)
      if (!t.occurredAt.isAfter(end)) t,
  ];
  final own = <Txn>[];
  final shops = <String, int>{};
  for (final t in past) {
    if (t.occurredAt.year != year) continue;
    if (!biz.containsKey(t.bookId)) {
      own.add(t);
    } else if (t.kind == TxKind.income && t.personal) {
      shops.update(t.bookId, (v) => v + t.amount, ifAbsent: () => t.amount);
    }
  }
  final income = rollUp(
    byCategory(own, TxKind.income),
    r.parentMap,
  ).entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final zakat = byCategory(own, TxKind.expense).entries
      .where(
        (e) => r.category(e.key)?.name.toLowerCase().contains('zakat') ?? false,
      )
      .fold<int>(0, (a, e) => a + e.value);

  final cash = <TaxRow>[], sekuritas = <TaxRow>[], owed = <TaxRow>[];
  for (final a in r.accounts) {
    final v = accountBalance(a, past);
    if (a.type == AccountType.liability || v < 0) {
      if (v < 0) owed.add(TaxRow(a.name, -v));
    } else if (v > 0) {
      (a.kind == 'investment' ? sekuritas : cash).add(TaxRow(a.name, v));
    }
  }
  final other = <TaxRow>[];
  for (final i in r.investments) {
    final s = investStat(i, at);
    if (s.qty <= 0) continue;
    // Emas masuk "harta lainnya", deposito termasuk setara kas.
    (i.kind == 'gold' || i.kind == 'other'
            ? other
            : i.kind == 'deposit'
            ? cash
            : sekuritas)
        .add(
          TaxRow(
            i.name,
            s.value,
            cost: s.cost,
            note: qtyLabel(investKindOf(i.kind), s.qty),
          ),
        );
  }
  final lent = <TaxRow>[];
  for (final d in r.debts) {
    final left = debtLeftAt(d, at);
    if (left <= 0) continue;
    (d.kind == DebtKind.lend ? lent : owed).add(
      TaxRow(d.person, left, note: 'sejak ${d.startDate.year}'),
    );
  }
  // Barang yang dimiliki pada tanggal itu. Kendaraan yang sudah dicatat
  // sebagai aset tidak ditulis dua kali.
  final movable = <TaxRow>[], property = <TaxRow>[];
  final counted = <String?>{};
  for (final a in r.assets) {
    counted.add(a.vehicleId);
    if (!ownedAt(a, at)) continue;
    final k = assetKindOf(a.kind);
    final plate = r.vehicle(a.vehicleId)?.plate ?? '';
    (switch (k.group) {
      AssetGroup.property => property,
      AssetGroup.movable => movable,
      AssetGroup.other => other,
    }).add(
      TaxRow(
        a.name,
        assetValue(a, at),
        cost: a.cost,
        note: [
          k.label,
          if (plate.isNotEmpty) plate,
          '${a.boughtAt.year}',
        ].join(', '),
      ),
    );
  }
  for (final v in r.vehicles) {
    if (!counted.contains(v.id)) {
      movable.add(TaxRow(v.name, null, note: v.plate));
    }
  }
  return TaxRecap(
    year: year,
    at: at,
    income: TaxSection(
      'Penghasilan yang tercatat',
      [
        for (final e in income)
          TaxRow(r.category(e.key)?.name ?? 'Tanpa kategori', e.value),
      ],
      hint: 'Uang yang diterima, sudah dipotong pajak. Pakai angka bruto dari bukti potong untuk SPT.',
    ),
    business: TaxSection(
      'Uang masuk usaha',
      [for (final e in shops.entries) TaxRow(biz[e.key]!, e.value)],
      hint:
          'Dari pembayaran yang diterima. Omzet lengkap ada di laporan usaha.',
    ),
    zakat: zakat,
    assets: [
      TaxSection('Kas dan setara kas', cash),
      TaxSection('Piutang', lent),
      TaxSection('Investasi', sekuritas),
      TaxSection(
        'Harta bergerak',
        movable,
        hint: movable.any((x) => x.value == null)
            ? 'Yang belum ada nilainya bisa dicatat di Aset & liabilitas.'
            : 'Nilai saat ini adalah perkiraan setelah penyusutan.',
      ),
      TaxSection('Tanah dan bangunan', property),
      TaxSection('Harta lainnya', other),
    ],
    debts: TaxSection('Utang akhir tahun', owed),
  );
}
