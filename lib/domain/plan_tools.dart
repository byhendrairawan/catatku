/// Alat rencana tahap 1.99: bertahan tanpa gaji, tabel cicilan, dana tagihan
/// tahunan, cicilan 0% kartu kredit, toko termurah, dan tonggak kekayaan.
library;

import 'dart:math';

import '../data/models.dart';
import '../data/repository.dart';
import 'loan.dart';
import 'policies.dart';
import 'receipt.dart' show itemKey;

// -------------------------------------------------------- bertahan tanpa gaji

/// Bulan yang bisa dilalui dengan uang [savings] bila kebutuhan per bulan
/// [need] dan masih ada pemasukan lain [other]. Null bila pemasukan lain
/// sudah menutup kebutuhan (tidak pernah habis).
double? runwayMonths(int savings, int need, {int other = 0}) {
  final gap = need - other;
  if (gap <= 0) return null;
  return max(0, savings) / gap;
}

/// Kebutuhan per bulan setelah pindah atau berhenti kerja: biaya hidup
/// sekarang diubah [changePct] persen (mis. -30 untuk kota yang lebih murah),
/// ditambah cicilan yang tetap harus dibayar.
int needAfter(int living, double changePct, int installments) =>
    max(0, (living * (1 + changePct / 100)).round()) + max(0, installments);

// ------------------------------------------------------------- tabel cicilan

class AmortRow {
  const AmortRow(
    this.month,
    this.pay,
    this.interest,
    this.principal,
    this.left,
  );
  final int month, pay, interest, principal, left;
}

class Amortization {
  const Amortization(this.rows);
  final List<AmortRow> rows;
  int get months => rows.length;
  int get interest => rows.fold(0, (a, r) => a + r.interest);
  int get paid => rows.fold(0, (a, r) => a + r.pay);
}

/// Jadwal cicilan per bulan. [extra] ditambahkan ke pokok tiap bulan untuk
/// melunasi lebih cepat; cicilannya tetap, jadi lamanya yang berkurang.
Amortization amortize(
  int principal,
  double rate,
  int tenor,
  LoanMethod method, {
  int extra = 0,
}) {
  final base = loan(principal, rate, tenor, method);
  if (base == null) return const Amortization([]);
  final i = rate / 1200;
  final flatInterest = (principal * i).round();
  final rows = <AmortRow>[];
  var left = principal;
  for (var m = 1; m <= tenor && left > 0; m++) {
    final int interest = method == LoanMethod.flat
        ? (m == tenor ? max(0, base.installment - left) : flatInterest)
        : (left * i).round();
    int toPrincipal = base.installment - interest + max(0, extra);
    int pay = base.installment + max(0, extra);
    // Bulan terakhir hanya sisa pokoknya.
    if (toPrincipal >= left || m == tenor) {
      toPrincipal = left;
      pay = left + interest;
    }
    left -= toPrincipal;
    rows.add(AmortRow(m, pay, interest, toPrincipal, left));
  }
  return Amortization(rows);
}

// -------------------------------------------------------- dana tagihan tahunan

class YearlyBill {
  const YearlyBill(this.name, this.amount, this.cycle, this.next, this.ready);

  /// Nama tagihan, jumlahnya sekali bayar, jaraknya dalam bulan, dan tanggal
  /// berikutnya.
  final String name;
  final int amount, cycle;
  final DateTime next;

  /// Yang semestinya sudah terkumpul hari ini supaya cukup tepat waktu.
  final int ready;

  int get perMonth => (amount / cycle).ceil();
}

/// Tagihan yang jaraknya tiga bulan atau lebih (pajak kendaraan, asuransi,
/// iuran tahunan): disisihkan sedikit tiap bulan supaya tidak terasa berat.
List<YearlyBill> yearlyBills(Repository r, DateTime now) {
  final out = <YearlyBill>[];
  for (final b in r.recurring) {
    if (!b.active || b.kind != TxKind.expense || b.amount <= 0) continue;
    final cycle = switch (b.frequency) {
      Frequency.month => b.every,
      Frequency.year => b.every * 12,
      _ => 0,
    };
    if (cycle < 3) continue;
    final left = max(
      0,
      (b.nextDate.year - now.year) * 12 + b.nextDate.month - now.month,
    );
    final done = (cycle - min(cycle, left)).clamp(0, cycle);
    out.add(
      YearlyBill(
        b.memo.trim().isEmpty
            ? (r.category(b.categoryId)?.name ?? 'Tagihan')
            : b.memo.trim(),
        b.amount,
        cycle,
        b.nextDate,
        (b.amount * done / cycle).round(),
      ),
    );
  }
  // Premi asuransi tiga bulanan atau lebih dari daftar Proteksi.
  for (final p in policiesOf(r.settings)) {
    final next = p.dueFrom(now);
    if (next == null || p.every < 3 || p.premium <= 0) continue;
    final left = max(0, (next.year - now.year) * 12 + next.month - now.month);
    final done = (p.every - min(p.every, left)).clamp(0, p.every);
    out.add(
      YearlyBill(
        'Premi ${p.name}',
        p.premium,
        p.every,
        next,
        (p.premium * done / p.every).round(),
      ),
    );
  }
  out.sort((a, b) => a.next.compareTo(b.next));
  return out;
}

// ------------------------------------------------------------- cicilan 0%

/// Lama cicilan (bulan) pembelian kartu kredit atau paylater; 0 = lunas
/// sekali bayar.
int tenorOf(Txn t) => (t.extra['tenor'] as num?)?.toInt() ?? 0;
void setTenor(Txn t, int months) =>
    months <= 1 ? t.extra.remove('tenor') : t.extra['tenor'] = months;

class CardInstallment {
  const CardInstallment(this.txn, this.account, this.tenor, this.paid);
  final Txn txn;
  final String account;

  /// Lama cicilan dan bulan yang sudah lewat tagihannya.
  final int tenor, paid;

  int get perMonth => (txn.amount / tenor).ceil();
  int get left => max(0, txn.amount - perMonth * paid);
  int get monthsLeft => max(0, tenor - paid);
  DateTime get lastMonth =>
      DateTime(txn.occurredAt.year, txn.occurredAt.month + tenor);
  bool get done => monthsLeft == 0;
}

bool _isCard(Account? a) =>
    a != null && (a.kind == 'credit' || a.kind == 'paylater');

/// Bulan penuh sejak [from] sampai [now]; tagihan pertama bulan berikutnya.
int _monthsSince(DateTime from, DateTime now) =>
    max(0, (now.year - from.year) * 12 + now.month - from.month);

/// Pembelian yang dicicil, yang belum lunas dulu.
List<CardInstallment> cardInstallments(Repository r, DateTime now) {
  final out = <CardInstallment>[];
  for (final t in r.allTxns) {
    final n = tenorOf(t);
    if (n <= 1 || t.kind != TxKind.expense) continue;
    final a = r.account(t.accountId);
    if (!_isCard(a)) continue;
    out.add(
      CardInstallment(t, a!.name, n, min(n, _monthsSince(t.occurredAt, now))),
    );
  }
  out.sort((a, b) {
    if (a.done != b.done) return a.done ? 1 : -1;
    return b.txn.occurredAt.compareTo(a.txn.occurredAt);
  });
  return out;
}

/// Belanja kartu dalam setahun terakhir yang bisa ditandai sebagai cicilan.
List<Txn> installable(Repository r, DateTime now, {int min = 300000}) => [
  for (final t in r.allTxns)
    if (t.kind == TxKind.expense &&
        t.amount >= min &&
        tenorOf(t) <= 1 &&
        !t.occurredAt.isBefore(now.subtract(const Duration(days: 365))) &&
        !t.occurredAt.isAfter(now) &&
        _isCard(r.account(t.accountId)))
      t,
];

/// Jumlah cicilan yang ditagih bulan ini dari semua pembelian yang dicicil.
int installmentsThisMonth(Iterable<CardInstallment> list) =>
    list.where((c) => !c.done).fold(0, (a, c) => a + c.perMonth);

// ------------------------------------------------------------- toko termurah

class StorePrice {
  const StorePrice(this.store, this.price, this.at);
  final String store;
  final int price;
  final DateTime at;
}

class CheapestStore {
  const CheapestStore(this.name, this.prices);

  /// Nama barang dan harga satuan terakhir di tiap toko, termurah dulu.
  final String name;
  final List<StorePrice> prices;
  StorePrice get best => prices.first;
  StorePrice get worst => prices.last;
  int get saving => worst.price - best.price;
  double get savingPct => worst.price <= 0 ? 0 : saving / worst.price;
}

/// Barang yang pernah dibeli di dua toko atau lebih dalam [days] hari
/// terakhir, dengan toko termurahnya. Tokonya dari catatan transaksi.
List<CheapestStore> cheapestStores(
  Repository r,
  DateTime now, {
  int days = 180,
}) {
  final since = now.subtract(Duration(days: days));
  final by = <String, Map<String, StorePrice>>{};
  final names = <String, String>{};
  for (final t in r.allTxns) {
    if (t.occurredAt.isBefore(since)) break; // urut turun
    if (t.kind != TxKind.expense ||
        t.items.isEmpty ||
        t.occurredAt.isAfter(now)) {
      continue;
    }
    final store = t.memo.trim();
    if (store.isEmpty) continue;
    final sk = store.toLowerCase();
    for (final i in t.items) {
      final k = itemKey(i.name);
      if (k.length < 3 || i.unit <= 0) continue;
      names[k] ??= i.name.trim();
      final m = by[k] ??= {};
      // Yang terbaru per toko saja (daftar urut dari yang terbaru).
      m.putIfAbsent(sk, () => StorePrice(store, i.unit, t.occurredAt));
    }
  }
  final out = <CheapestStore>[];
  for (final e in by.entries) {
    if (e.value.length < 2) continue;
    final all = e.value.values.toList()
      ..sort((a, b) => a.price.compareTo(b.price));
    // Lebih dari tiga kali lipat biasanya beda ukuran, bukan beda toko.
    final list = [
      for (final p in all)
        if (p.price <= all.first.price * 3) p,
    ];
    if (list.length < 2) continue;
    final c = CheapestStore(names[e.key]!, list);
    if (c.saving > 0) out.add(c);
  }
  out.sort((a, b) => b.saving.compareTo(a.saving));
  return out;
}

// ------------------------------------------------------------ tonggak kekayaan

const wealthMilestones = [
  1000000,
  5000000,
  10000000,
  25000000,
  50000000,
  100000000,
  250000000,
  500000000,
  1000000000,
  2500000000,
  5000000000,
  10000000000,
];

class Milestones {
  const Milestones(this.now, this.reached, this.next, this.monthly);

  /// Kekayaan bersih sekarang, tonggak yang sudah lewat (dengan bulan pertama
  /// tercapai bila terlihat di riwayat), tonggak berikutnya, dan kenaikan
  /// rata-rata per bulan.
  final int now;
  final List<(int, DateTime?)> reached;
  final int? next;
  final int monthly;

  double get progress {
    final n = next;
    if (n == null) return 1;
    final prev = reached.isEmpty ? 0 : reached.last.$1;
    return ((now - prev) / (n - prev)).clamp(0, 1).toDouble();
  }

  /// Bulan sampai tonggak berikutnya pada kenaikan rata-rata; null bila tidak
  /// naik.
  int? get monthsToNext {
    final n = next;
    if (n == null || monthly <= 0) return null;
    return ((n - now) / monthly).ceil();
  }
}

/// Tonggak dari riwayat kekayaan bersih per akhir bulan (lama ke baru).
Milestones milestonesOf(List<(DateTime, int)> history) {
  if (history.isEmpty) return const Milestones(0, [], 1000000, 0);
  final now = history.last.$2;
  final reached = <(int, DateTime?)>[];
  for (final m in wealthMilestones) {
    if (now < m) break;
    DateTime? when;
    for (final (d, v) in history) {
      if (v >= m) {
        when = d;
        break;
      }
    }
    // Sudah di atas tonggak sejak awal riwayat: bulannya tidak diketahui.
    if (when == history.first.$1 && history.first.$2 >= m) when = null;
    reached.add((m, when));
  }
  final next = wealthMilestones.where((m) => m > now).firstOrNull;
  final span = history.length - 1;
  final monthly = span <= 0 ? 0 : ((now - history.first.$2) / span).round();
  return Milestones(now, reached, next, monthly);
}
