/// Aset dan liabilitas: jenis barang, nilai sekarang setelah penyusutan, dan
/// neraca pribadi. Umur pakai dan nilai sisa bawaan hanya perkiraan wajar
/// yang bisa diubah, bukan harga pasar.
library;

import 'dart:math';

import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart';
import 'invest.dart';
import 'vehicle.dart' show installmentEnd;

/// Jenis barang. [years] umur pakai, [keep] nilai sisa dalam persen, [tax]
/// kode hartanya di SPT (lihat tax_codes.dart).
class AssetKind {
  const AssetKind(
    this.key,
    this.label,
    this.icon,
    this.color, {
    required this.hint,
    this.trend = AssetTrend.straight,
    this.years = 5,
    this.keep = 10,
    this.tax = '0799',
  });
  final String key, label, icon, hint, tax;
  final int color, years, keep;
  final AssetTrend trend;
}

const assetKinds = <AssetKind>[
  AssetKind(
    'phone',
    'HP & tablet',
    'phone',
    0xFF1C7ED6,
    hint: 'Samsung Galaxy A55',
    years: 4,
    tax: '0708',
  ),
  AssetKind(
    'laptop',
    'Laptop & komputer',
    'laptop',
    0xFF7048E8,
    hint: 'Laptop kerja',
    tax: '0708',
  ),
  AssetKind(
    'bicycle',
    'Sepeda',
    'bicycle',
    0xFF0CA678,
    hint: 'Sepeda lipat',
    keep: 20,
    tax: '0401',
  ),
  AssetKind(
    'motor',
    'Motor',
    'motor',
    0xFFE8590C,
    hint: 'Vario 125',
    years: 8,
    keep: 25,
    tax: '0402',
  ),
  AssetKind(
    'car',
    'Mobil',
    'car',
    0xFFD6336C,
    hint: 'Avanza 2022',
    years: 10,
    keep: 25,
    tax: '0403',
  ),
  AssetKind(
    'house',
    'Rumah & bangunan',
    'home',
    0xFF0F5C4D,
    hint: 'Rumah Sleman',
    trend: AssetTrend.flat,
    years: 20,
    tax: '0502',
  ),
  AssetKind(
    'land',
    'Tanah & kebun',
    'plant',
    0xFF2B8A3E,
    hint: 'Tanah kavling 120 m²',
    trend: AssetTrend.flat,
    years: 20,
    tax: '0501',
  ),
  AssetKind(
    'electronic',
    'Elektronik',
    'tv',
    0xFF1098AD,
    hint: 'TV ruang tamu',
    tax: '0708',
  ),
  AssetKind(
    'camera',
    'Kamera',
    'camera2',
    0xFFAE3EC9,
    hint: 'Kamera mirrorless',
    keep: 20,
    tax: '0708',
  ),
  AssetKind(
    'furniture',
    'Perabot rumah',
    'sofa',
    0xFFF08C1E,
    hint: 'Kulkas, lemari, atau sofa',
    years: 8,
    tax: '0709',
  ),
  AssetKind(
    'jewelry',
    'Perhiasan',
    'diamond',
    0xFFF59F00,
    hint: 'Cincin emas 5 gram',
    trend: AssetTrend.flat,
    tax: '0702',
  ),
  AssetKind(
    'fashion',
    'Jam, tas & sepatu',
    'watch',
    0xFFE64980,
    hint: 'Jam tangan',
    keep: 20,
  ),
  AssetKind(
    'machine',
    'Mesin & alat kerja',
    'tools',
    0xFF495057,
    hint: 'Mesin jahit',
    years: 8,
    tax: '0410',
  ),
  AssetKind(
    'music',
    'Alat musik',
    'guitar',
    0xFFD9480F,
    hint: 'Gitar akustik',
    years: 8,
    keep: 20,
  ),
  AssetKind(
    'livestock',
    'Ternak',
    'cow',
    0xFF846358,
    hint: 'Sapi 2 ekor',
    trend: AssetTrend.flat,
  ),
  AssetKind(
    'collection',
    'Koleksi & hobi',
    'toy',
    0xFF6366F1,
    hint: 'Action figure',
    trend: AssetTrend.flat,
  ),
  AssetKind(
    'intangible',
    'Lisensi & hak cipta',
    'stamp',
    0xFF1971C2,
    hint: 'Lisensi perangkat lunak',
    years: 4,
    keep: 0,
    tax: '0699',
  ),
  AssetKind('other', 'Lainnya', 'package', 0xFF868E96, hint: 'Nama barang'),
];

AssetKind assetKindOf(String key) =>
    assetKinds.where((k) => k.key == key).firstOrNull ?? assetKinds.last;

/// Jenis liabilitas untuk utang yang dicatat.
const loanKinds = <(String, String, String)>[
  ('mortgage', 'KPR', 'home'),
  ('vehicle', 'Kredit kendaraan', 'motor'),
  ('goods', 'Cicilan barang', 'phone'),
  ('bank', 'Pinjaman bank', 'bank'),
  ('online', 'Pinjaman online', 'app'),
  ('coop', 'Koperasi & gadai', 'handshake'),
  ('business', 'Modal usaha', 'shop'),
  ('tax', 'Pajak & denda', 'scales'),
  ('person', 'Teman & keluarga', 'people'),
  ('other', 'Lainnya', 'dots'),
];

(String, String, String)? loanKindOf(String key) =>
    loanKinds.where((k) => k.$1 == key).firstOrNull;

// ---------------------------------------------------------------- nilai

/// Bulan penuh dari [a] ke [b]; 0 bila [b] lebih dulu.
int fullMonths(DateTime a, DateTime b) {
  final from = dayOf(a), to = dayOf(b);
  if (!to.isAfter(from)) return 0;
  var n = (to.year - from.year) * 12 + to.month - from.month;
  // 31 Jan + 1 bulan = 28 Feb, jadi pakai addMonths, bukan membandingkan
  // tanggalnya saja.
  if (addMonths(from, n).isAfter(to)) n--;
  return n;
}

/// Masih dimiliki pada [at].
bool ownedAt(OwnedAsset a, DateTime at) {
  final d = dayOf(at);
  if (a.deleted || dayOf(a.boughtAt).isAfter(d)) return false;
  return a.endedAt == null || dayOf(a.endedAt!).isAfter(d);
}

/// Perkiraan nilai pada [at]; 0 bila belum atau tidak lagi dimiliki.
int assetValue(OwnedAsset a, DateTime at) =>
    ownedAt(a, at) ? _valueAt(a, at) : 0;

/// Nilai tepat saat barang dilepas, untuk menghitung untung atau rugi jual.
int valueWhenEnded(OwnedAsset a) =>
    a.endedAt == null ? 0 : _valueAt(a, a.endedAt!);

PricePoint? lastAppraisal(OwnedAsset a, DateTime at) {
  PricePoint? best;
  for (final p in a.appraisals) {
    if (dayOf(p.at).isAfter(dayOf(at))) continue;
    // Tanggal belinya bisa diganti setelah barang dinilai.
    if (dayOf(p.at).isBefore(dayOf(a.boughtAt))) continue;
    if (best == null || !p.at.isBefore(best.at)) best = p;
  }
  return best;
}

/// [ahead]: berapa bulan setelah [at].
int _valueAt(OwnedAsset a, DateTime at, {int ahead = 0}) {
  final p = lastAppraisal(a, at);
  final base = p?.price ?? a.cost.toDouble();
  final from = p?.at ?? a.boughtAt;
  final n = fullMonths(from, at) + ahead;
  // Nilai sisa tidak pernah menaikkan barang yang sudah dinilai lebih rendah.
  final floor = min(a.residual.toDouble(), base);
  // Umur dihitung sejak dibeli, jadi sisa umurnya berkurang setelah dinilai.
  final left = a.lifeMonths - fullMonths(a.boughtAt, from);
  final v = switch (a.trend) {
    AssetTrend.flat => base,
    AssetTrend.rising => base * pow(1 + a.growth / 100, n / 12),
    // Umurnya sudah lewat tapi masih dinilai sendiri: pakai nilai itu.
    _ when left <= 0 => base,
    _ when n >= left => floor,
    AssetTrend.straight => base - (base - floor) * n / left,
    AssetTrend.declining => max(floor, base * pow(max(0, 1 - 2 / left), n)),
  };
  return v.clamp(0, maxAmount).round();
}

/// Perubahan nilai sebulan ke depan: negatif = menyusut.
int monthlyChange(OwnedAsset a, DateTime now) =>
    !ownedAt(a, now) ? 0 : _valueAt(a, now, ahead: 1) - _valueAt(a, now);

/// Jumlah nilai semua barang pada [at].
int belongings(Iterable<OwnedAsset> list, DateTime at) =>
    list.fold(0, (s, a) => s + assetValue(a, at));

/// Mengisi nilai pada satu tanggal; tanggal yang sama ditimpa.
void appraise(OwnedAsset a, DateTime at, int value) {
  final d = dayOf(at);
  a.appraisals = [
    for (final p in a.appraisals)
      if (dayOf(p.at) != d) p,
    PricePoint(d, value.toDouble()),
  ]..sort((x, y) => x.at.compareTo(y.at));
}

/// Nilai di akhir tiap bulan, [months] bulan terakhir sampai [now].
List<(DateTime, int)> assetHistory(
  OwnedAsset a,
  DateTime now, {
  int months = 12,
}) => [
  for (var i = months - 1; i >= 0; i--)
    (
      DateTime(now.year, now.month - i),
      assetValue(a, i == 0 ? now : DateTime(now.year, now.month - i + 1, 0)),
    ),
];

// ---------------------------------------------------------------- neraca

/// Satu baris liabilitas: kartu kredit, dompet minus, atau utang.
class Liability {
  const Liability(
    this.name,
    this.label,
    this.icon,
    this.value, {
    this.account,
    this.debt,
    this.long = false,
  });
  final String name, label, icon;
  final int value;
  final Account? account;
  final Debt? debt;

  /// Jatuh temponya lebih dari setahun lagi.
  final bool long;
}

class NetWorth {
  const NetWorth({
    required this.cash,
    required this.lent,
    required this.invest,
    required this.goods,
    required this.liabilities,
  });

  /// Uang di dompet, piutang, investasi, serta barang dan properti.
  final int cash, lent, invest, goods;

  /// Terbesar di atas.
  final List<Liability> liabilities;

  int get assets => cash + lent + invest + goods;
  int get debts => liabilities.fold(0, (a, l) => a + l.value);
  int get net => assets - debts;
}

NetWorth netWorth(Repository r, DateTime now) {
  var cash = 0;
  final out = <Liability>[];
  for (final a in r.accounts) {
    final v = r.balanceToday(a);
    if (v >= 0) {
      cash += v;
      continue;
    }
    final card = a.type == AccountType.liability;
    out.add(
      Liability(
        a.name,
        !card
            ? 'Saldo minus'
            : (a.kind == 'paylater' ? 'Paylater' : 'Kartu kredit'),
        !card ? 'wallet' : (a.kind == 'paylater' ? 'paylater' : 'credit'),
        -v,
        account: a,
      ),
    );
  }
  final year = addMonths(dayOf(now), 12);
  var lent = 0;
  for (final d in r.debts) {
    if (d.settled || d.remaining <= 0) continue;
    if (d.kind == DebtKind.lend) {
      lent += d.remaining;
      continue;
    }
    final k = loanKindOf(d.loanKind);
    final end = installmentEnd(d) ?? d.due;
    // Bunga yang belum jatuh tempo bukan utang hari ini: melunasi sekarang
    // cukup membayar sisa pokoknya.
    final owed = owedNow(d, now);
    if (owed <= 0) continue;
    out.add(
      Liability(
        d.person,
        k?.$2 ?? (d.isInstallment ? 'Cicilan' : 'Utang'),
        k?.$3 ?? 'handcoins',
        owed,
        debt: d,
        long: end != null && end.isAfter(year),
      ),
    );
  }
  out.sort((a, b) => b.value.compareTo(a.value));
  return NetWorth(
    cash: cash,
    lent: lent,
    invest: portfolio(r.investments, now).value,
    goods: belongings(r.assets, now),
    liabilities: out,
  );
}

/// Isi neraca pada satu tanggal.
typedef Balance = ({int cash, int lent, int invest, int goods, int debts});

/// Neraca di akhir hari [at], untuk dibandingkan dengan hari ini.
Balance balanceAt(Repository r, DateTime at, DateTime now) {
  final end = DateTime(at.year, at.month, at.day, 23, 59, 59, 999);
  var cash = 0, lent = 0, debts = 0;
  final sums = accountBalances(
    r.accounts,
    r.allTxns.where((t) => !t.occurredAt.isAfter(end)),
  );
  for (final v in sums.values) {
    v >= 0 ? cash += v : debts -= v;
  }
  for (final d in r.debts) {
    final left =
        d.kind == DebtKind.owe && d.principal > 0 && d.principal < d.amount
        ? principalLeftAt(d, at, now: now)
        : debtLeftAt(d, at, now: now);
    d.kind == DebtKind.lend ? lent += left : debts += left;
  }
  return (
    cash: cash,
    lent: lent,
    invest: portfolio(r.investments, at).value,
    goods: belongings(r.assets, at),
    debts: debts,
  );
}

/// Barang yang garansinya belum habis pada [now], paling dekat di atas.
List<OwnedAsset> warranties(Iterable<OwnedAsset> list, DateTime now) => [
  for (final a in list)
    if (ownedAt(a, now) &&
        a.warranty != null &&
        !dayOf(a.warranty!).isBefore(dayOf(now)))
      a,
]..sort((a, b) => a.warranty!.compareTo(b.warranty!));
