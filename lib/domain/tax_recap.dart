/// Bahan mengisi SPT Tahunan orang pribadi dari catatan setahun. Susunannya
/// mengikuti tabel harta dan utang di Lampiran 1 Coretax. Hanya alat bantu:
/// angka resminya tetap dari bukti potong dan dokumen masing-masing.
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'asset.dart';
import 'business.dart' show monthlyOmzet, umkmTurnoverLimit;
import 'calc.dart';
import 'invest.dart';
import 'sedekah.dart' show otherZakat;
import 'tax_calc.dart';
import 'tax_codes.dart';

// ---------------------------------------------------------------- penghasilan

/// Perlakuan pajak satu kategori pemasukan.
enum TaxKind {
  job('Gaji dan pekerjaan', 'Ada bukti potong dari pemberi kerja'),
  free('Pekerjaan bebas', 'Freelance, jasa profesi, konten'),
  trade('Usaha', 'Jualan, bisa memakai PPh final UMKM 0,5%'),
  other('Penghasilan lainnya', 'Dihitung dengan tarif umum'),
  final_('Sudah kena pajak final', 'Bunga, dividen, sewa tanah atau bangunan'),
  exempt('Bukan objek pajak', 'Bantuan, warisan, klaim asuransi'),
  none('Bukan penghasilan', 'Uang kembali atau tukar harta');

  const TaxKind(this.label, this.hint);
  final String label, hint;

  static TaxKind? of(Object? key) => values.asNameMap()[key];
}

/// Tebakan untuk kategori bawaan; subkategori mengalahkan induknya.
const _kinds = <String, TaxKind>{
  'gaji': TaxKind.job,
  'bonus': TaxKind.job,
  'bonus penjualan': TaxKind.job,
  'komisi': TaxKind.job,
  'thr': TaxKind.job,
  'lembur': TaxKind.job,
  'penjualan': TaxKind.trade,
  'jual barang bekas': TaxKind.none,
  'jual kendaraan': TaxKind.none,
  'pesangon': TaxKind.final_,
  'hadiah lomba': TaxKind.other,
  'bonus aplikasi & referral': TaxKind.other,
  'investasi': TaxKind.final_,
  'sampingan': TaxKind.free,
  'reimburse': TaxKind.none,
  'hadiah': TaxKind.exempt,
  'undian & kuis': TaxKind.final_,
  'kiriman/uang saku': TaxKind.exempt,
  'beasiswa': TaxKind.exempt,
  'bunga & cashback': TaxKind.final_,
  'cashback & poin': TaxKind.none,
  'klaim & pengembalian': TaxKind.none,
  'klaim asuransi': TaxKind.exempt,
  'pencairan jht': TaxKind.final_,
  'bantuan & subsidi': TaxKind.exempt,
  'dapat arisan': TaxKind.none,
  'sewa & kos': TaxKind.final_,
  'sewa barang & kendaraan': TaxKind.other,
};

/// Perlakuan pajak kategori [id]: pilihan sendiri, lalu tebakan dari namanya.
/// Kategori buatan sendiri yang tidak dikenal dianggap penghasilan lainnya.
TaxKind taxKindOf(Repository r, String? id) {
  final c = r.category(id);
  final p = r.category(c?.parentId);
  for (final x in [c, p]) {
    final own = TaxKind.of(x?.extra['tax_kind']);
    if (own != null) return own;
    final guess = _kinds[x?.name.trim().toLowerCase()];
    if (guess != null) return guess;
  }
  return TaxKind.other;
}

// ---------------------------------------------------------------- harta & utang

class TaxRow {
  const TaxRow(
    this.name,
    this.value, {
    this.cost,
    this.note = '',
    this.code = '',
    this.year,
    this.ref,
    this.owed = false,
    this.info = const {},
    this.kind,
  });
  final String name;

  /// Nilai per akhir tahun. Null = belum diketahui, diisi sendiri.
  final int? value;

  /// Harga perolehan bila diketahui.
  final int? cost;
  final String note;

  /// Kode harta atau utang; kosong untuk penghasilan.
  final String code;

  /// Tahun perolehan atau peminjaman.
  final int? year;

  /// Catatan asalnya, untuk mengubah kode dan keterangannya.
  final Entity? ref;

  /// Dompet yang saldonya minus, jadi ditulis sebagai utang.
  final bool owed;

  /// Isian kolom lain di formulir, menurut nama kolomnya.
  final Map<String, String> info;
  final TaxKind? kind;

  /// Isi kolom [column] formulir; int untuk rupiah dan tahun, null = kosong.
  Object? cell(String column) => switch (column) {
    'Kode' => code,
    'Deskripsi' => name,
    'Tahun perolehan' || 'Tahun dimulai' || 'Tahun peminjaman' => year,
    'Harga perolehan' || 'Nilai piutang' => cost,
    'Nilai saat ini' ||
    'Saldo' ||
    'Saldo piutang saat ini' ||
    'Sisa utang' => value,
    _ => info[column],
  };
}

class TaxSection {
  const TaxSection(this.title, this.rows, {this.hint = '', this.table});
  final String title, hint;
  final List<TaxRow> rows;
  final TaxTable? table;
  int get total => rows.fold(0, (a, r) => a + (r.value ?? 0));

  /// Jumlah harga perolehan; yang tidak diketahui memakai nilainya.
  int get cost => rows.fold(0, (a, r) => a + (r.cost ?? r.value ?? 0));
}

class TaxRecap {
  const TaxRecap({
    required this.year,
    required this.at,
    required this.income,
    required this.business,
    required this.turnover,
    required this.zakat,
    required this.spent,
    required this.assets,
    required this.debts,
    required this.firstRecord,
  });
  final int year;

  /// Tanggal posisi harta: 31 Desember, atau hari ini bila tahunnya berjalan.
  final DateTime at;
  final TaxSection income, debts;

  /// Omzet tiap buku usaha.
  final TaxSection business;

  /// Omzet usaha per bulan: semua buku usaha dan pemasukan pribadi yang
  /// ditandai usaha.
  final List<int> turnover;
  final int zakat;

  /// Pengeluaran pribadi setahun.
  final int spent;
  final List<TaxSection> assets;

  /// Tanggal catatan paling awal, null bila belum ada.
  final DateTime? firstRecord;

  int get assetTotal => assets.fold(0, (a, s) => a + s.total);
  int get assetCost => assets.fold(0, (a, s) => a + s.cost);
  int incomeOf(TaxKind k) =>
      income.rows.fold(0, (a, x) => x.kind == k ? a + (x.value ?? 0) : a);

  /// Pemasukan yang menambah harta. Jual barang atau uang kembali hanya
  /// menukar bentuknya.
  int get earned => income.total - incomeOf(TaxKind.none);

  bool get isEmpty =>
      income.rows.isEmpty &&
      business.rows.isEmpty &&
      debts.rows.isEmpty &&
      assets.every((s) => s.rows.isEmpty);
}

/// Sisa nota [i] pada [at]. [pays] = semua pembayarannya.
int _invoiceLeftAt(Invoice i, List<Txn> pays, DateTime at) {
  final later = pays
      .where((t) => dayOf(t.occurredAt).isAfter(at))
      .fold<int>(0, (a, t) => a + t.amount);
  return (i.total - i.paid + later).clamp(0, i.total);
}

TaxRecap taxRecap(Repository r, int year, DateTime now) {
  final last = DateTime(year, 12, 31);
  final today = DateTime(now.year, now.month, now.day);
  final at = today.isBefore(last) ? today : last;
  final end = DateTime(at.year, at.month, at.day, 23, 59, 59, 999);
  final biz = [
    for (final b in r.books)
      if (b.business) b,
  ];
  final bizIds = {for (final b in biz) b.id};
  final past = <Txn>[], own = <Txn>[], bizTxns = <Txn>[];
  final pays = <String, List<Txn>>{};
  DateTime? first;
  for (final t in r.allTxns) {
    if (t.invoiceId case final id?) (pays[id] ??= []).add(t);
    if (first == null || t.occurredAt.isBefore(first)) first = t.occurredAt;
    if (t.occurredAt.isAfter(end)) continue;
    past.add(t);
    if (t.occurredAt.year != year) continue;
    (bizIds.contains(t.bookId) ? bizTxns : own).add(t);
  }

  // Penghasilan pribadi per kategori dan omzet usaha per bulan.
  final income = [
    for (final e in byCategory(own, TxKind.income).entries)
      TaxRow(
        r.catLabel(e.key),
        e.value,
        kind: taxKindOf(r, e.key),
        ref: r.category(e.key),
      ),
  ]..sort((a, b) => b.value!.compareTo(a.value!));
  final turnover = List.filled(12, 0);
  for (final t in own) {
    if (t.kind != TxKind.income || !t.personal) continue;
    for (final (id, v) in t.parts) {
      if (taxKindOf(r, id) == TaxKind.trade) {
        turnover[t.occurredAt.month - 1] += v;
      }
    }
  }
  final shops = <TaxRow>[];
  for (final b in biz) {
    final months = monthlyOmzet(
      [
        for (final i in r.invoicesOf(b.id))
          if (!i.date.isAfter(end)) i,
      ],
      [
        for (final t in bizTxns)
          if (t.bookId == b.id) t,
      ],
      year,
    );
    var sum = 0;
    for (var i = 0; i < 12; i++) {
      turnover[i] += months[i];
      sum += months[i];
    }
    if (sum > 0) shops.add(TaxRow(b.name, sum, kind: TaxKind.trade));
  }
  // Infak dan sedekah biasa tidak mengurangi pajak, jadi hanya zakat.
  var zakat = 0, spent = 0;
  for (final e in byCategory(own, TxKind.expense).entries) {
    spent += e.value;
    final n = r.category(e.key)?.name.trim().toLowerCase() ?? '';
    // Hanya zakat penghasilan yang mengurangi pajak, bukan zakat fitrah,
    // emas, atau pertanian.
    if (n.startsWith('zakat') &&
        !n.contains('sedekah') &&
        !otherZakat.hasMatch(n)) {
      zakat += e.value;
    }
  }

  // Harta dan utang, dikelompokkan menurut kodenya.
  final tables = {for (final t in TaxTable.values) t: <TaxRow>[]};
  void add(
    Entity ref,
    String name,
    int? value, {
    int? cost,
    int? year,
    String note = '',
    bool owed = false,
    Map<String, String> info = const {},
  }) {
    final code = taxCodeOf(ref, owed: owed);
    tables[taxTableOf(code)]!.add(
      TaxRow(
        name,
        value,
        cost: cost,
        year: year,
        note: note,
        code: code,
        ref: ref,
        owed: owed,
        info: {...info, ...ref.taxInfo},
      ),
    );
  }

  final balances = accountBalances(r.accounts, past);
  for (final a in r.accounts) {
    final v = balances[a.id] ?? 0;
    // Kartu kredit yang lebih bayar adalah uangmu di bank.
    if (v != 0) add(a, a.name, v.abs(), owed: v < 0);
  }
  for (final i in r.investments) {
    final s = investStat(i, at);
    if (s.qty <= 0) continue;
    final buys = sortedTrades(i).where((t) => t.kind == TradeKind.buy);
    add(
      i,
      i.name,
      s.value,
      cost: s.cost,
      year: buys.firstOrNull?.at.year,
      note: qtyLabel(investKindOf(i.kind), s.qty),
    );
  }
  for (final d in r.debts) {
    final left = d.kind == DebtKind.owe
        ? principalLeftAt(d, at, now: now)
        : debtLeftAt(d, at, now: now);
    if (left <= 0) continue;
    add(
      d,
      d.person,
      left,
      cost: d.kind == DebtKind.lend ? d.amount : null,
      year: d.startDate.year,
      info: {
        d.kind == DebtKind.lend ? 'Nama peminjam' : 'Nama pemberi pinjaman':
            d.person,
      },
    );
  }
  // Barang yang dimiliki pada tanggal itu. Kendaraan yang sudah dicatat
  // sebagai aset tidak ditulis dua kali.
  final counted = <String?>{};
  for (final a in r.assets) {
    counted.add(a.vehicleId);
    if (!ownedAt(a, at)) continue;
    final plate = r.vehicle(a.vehicleId)?.plate ?? '';
    add(
      a,
      a.name,
      assetValue(a, at),
      cost: a.cost,
      year: a.boughtAt.year,
      info: {if (plate.isNotEmpty) 'Nomor polisi/registrasi': plate},
    );
  }
  for (final v in r.vehicles) {
    if (counted.contains(v.id)) continue;
    add(
      v,
      v.name,
      null,
      info: {if (v.plate.isNotEmpty) 'Nomor polisi/registrasi': v.plate},
    );
  }
  // Harta usaha: piutang dan utang nota, serta stok. Stok lama tidak
  // tersimpan, jadi tahun yang sudah lewat diisi sendiri.
  for (final b in biz) {
    var claim = 0, owe = 0;
    for (final i in r.invoicesOf(b.id)) {
      if (i.date.isAfter(end)) continue;
      final left = _invoiceLeftAt(i, pays[i.id] ?? const [], at);
      i.kind == InvoiceKind.sale ? claim += left : owe += left;
    }
    final goods = r
        .productsOf(b.id)
        .where((p) => p.trackStock && p.stock > 0)
        .fold<int>(0, (a, p) => a + (p.stock * p.cost).round());
    if (claim > 0) {
      tables[TaxTable.receivable]!.add(
        TaxRow(
          'Piutang usaha ${b.name}',
          claim,
          cost: claim,
          code: '0201',
          year: year,
        ),
      );
    }
    if (goods > 0) {
      tables[TaxTable.other]!.add(
        TaxRow(
          'Stok ${b.name}',
          at == today ? goods : null,
          cost: at == today ? goods : null,
          code: '0712',
          year: year,
          note: at == today ? '' : 'Isi stok per akhir tahun',
        ),
      );
    }
    if (owe > 0) {
      tables[TaxTable.debt]!.add(
        TaxRow('Utang dagang ${b.name}', owe, code: '109', year: year),
      );
    }
  }
  for (final rows in tables.values) {
    rows.sort((a, b) {
      final k = a.code.compareTo(b.code);
      return k != 0 ? k : (b.value ?? 0).compareTo(a.value ?? 0);
    });
  }

  TaxSection section(TaxTable t, {String hint = ''}) =>
      TaxSection(t.title, tables[t]!, hint: hint, table: t);
  return TaxRecap(
    year: year,
    at: at,
    firstRecord: first,
    income: TaxSection(
      'Penghasilan yang tercatat',
      income,
      hint: 'Uang yang diterima, sudah dipotong pajak. Pakai angka bruto dari bukti potong untuk SPT.',
    ),
    business: TaxSection(
      'Omzet usaha',
      shops,
      hint: 'Penjualan setahun, termasuk nota yang belum dibayar.',
    ),
    turnover: turnover,
    zakat: zakat,
    spent: spent,
    assets: [
      section(TaxTable.cash),
      section(TaxTable.receivable),
      section(TaxTable.invest),
      section(
        TaxTable.movable,
        hint: tables[TaxTable.movable]!.any((x) => x.value == null)
            ? 'Yang belum ada nilainya bisa dicatat di Aset & liabilitas.'
            : 'Untuk kendaraan, pakai nilai jual (NJKB) di STNK bila ada.',
      ),
      section(TaxTable.property, hint: 'Pakai NJOP di SPPT PBB bila ada.'),
      section(TaxTable.other),
    ],
    debts: section(TaxTable.debt),
  );
}

/// Omzet usaha per bulan dari semua buku usaha dan penjualan pribadi, angka
/// yang sama dengan Rekap SPT.
List<int> umkmTurnover(Repository r, int year, DateTime now) =>
    r.memo('omzet:$year:${ymd(now)}', () => taxRecap(r, year, now).turnover);

/// Hitungan pajak dari isian [t], dengan angka dari catatan untuk yang belum
/// diisi.
TaxResult taxResult(TaxRecap x, TaxYear t) {
  int f(TaxField k) => t.figures[k.name] ?? taxGuess(x, k);
  return taxCalc(
    year: x.year,
    ptkp: t.ptkp,
    gross: f(TaxField.gross),
    months: f(TaxField.months),
    pension: f(TaxField.pension),
    free: f(TaxField.free),
    norm: f(TaxField.norm),
    other: f(TaxField.other),
    zakat: f(TaxField.zakat),
    withheld: f(TaxField.withheld),
    paid: f(TaxField.paid),
    turnover: x.turnover,
  );
}

/// Angka awal [k] sebelum diisi sendiri.
int taxGuess(TaxRecap x, TaxField k) => switch (k) {
  TaxField.gross => x.incomeOf(TaxKind.job),
  TaxField.months => 12,
  TaxField.free => x.incomeOf(TaxKind.free),
  TaxField.norm => 5000,
  TaxField.other => x.incomeOf(TaxKind.other),
  TaxField.zakat => x.zakat,
  TaxField.pension || TaxField.withheld || TaxField.paid => 0,
};

// ---------------------------------------------------------------- pemeriksaan

/// Kenaikan harta bersih dibanding penghasilan. Fiskus membandingkan keduanya.
class TaxGrowth {
  const TaxGrowth(this.before, this.after, this.income, this.spent);
  final int before, after, income, spent;
  int get growth => after - before;
  int get saved => income - spent;

  /// Kenaikan yang tidak terjelaskan oleh penghasilan setahun.
  int get gap => growth - income;
}

/// Memakai harga perolehan, supaya kenaikan harga pasar tidak ikut dihitung.
TaxGrowth taxGrowth(TaxRecap before, TaxRecap after) => TaxGrowth(
  before.assetCost - before.debts.total,
  after.assetCost - after.debts.total,
  after.earned + after.business.total,
  after.spent,
);

/// Satu hal yang perlu dibereskan sebelum lapor.
class TaxIssue {
  const TaxIssue(this.title, this.text, {this.rows = const []});
  final String title, text;

  /// Baris yang dimaksud, supaya bisa langsung dibuka.
  final List<TaxRow> rows;
}

List<TaxIssue> taxIssues(TaxRecap x, TaxYear t, TaxGrowth g) {
  final all = [for (final s in x.assets) ...s.rows];
  final out = <TaxIssue>[];
  final first = x.firstRecord;
  if (first != null && dayOf(first).isAfter(x.at)) {
    out.add(
      const TaxIssue(
        'Saldo tahun ini belum pasti',
        'Catatan pertamamu dibuat setelah akhir tahun itu, jadi yang tampil saldo awal dompet. Cocokkan dengan mutasi bank per 31 Desember.',
      ),
    );
  }
  final blank = [
    for (final a in all)
      if (a.value == null) a,
  ];
  if (blank.isNotEmpty) {
    out.add(
      TaxIssue(
        '${blank.length} harta belum ada nilainya',
        'Isi harga beli dan nilainya supaya masuk hitungan.',
        rows: blank,
      ),
    );
  }
  final stale = [
    for (final a in all)
      if (a.ref case final Investment i
          when !investKindOf(i.kind).byValue && _stale(i, x.at))
        a,
  ];
  if (stale.isNotEmpty) {
    out.add(
      TaxIssue(
        '${stale.length} harga investasi belum diperbarui',
        'Yang dilaporkan nilai per akhir tahun, bukan harga beli.',
        rows: stale,
      ),
    );
  }
  final loans = [
    for (final d in x.debts.rows)
      if (d.ref case final Debt b when b.isInstallment && b.principal <= 0) d,
  ];
  if (loans.isNotEmpty) {
    out.add(
      TaxIssue(
        '${loans.length} cicilan masih termasuk bunga',
        'Isi pokok pinjamannya, atau pakai sisa pokok dari bank.',
        rows: loans,
      ),
    );
  }
  final kinds = [
    for (final d in x.debts.rows)
      if (d.ref case final Debt b when b.loanKind.isEmpty && b.taxCode == null)
        d,
  ];
  if (kinds.isNotEmpty) {
    out.add(
      TaxIssue(
        '${kinds.length} utang belum dipilih jenisnya',
        'Jenisnya menentukan kode utang di SPT.',
        rows: kinds,
      ),
    );
  }
  final sum = x.turnover.fold<int>(0, (a, v) => a + v);
  if (sum + x.incomeOf(TaxKind.free) > umkmTurnoverLimit) {
    out.add(
      const TaxIssue(
        'Omzet melewati Rp4,8 miliar',
        'PPh final UMKM 0,5% tidak bisa dipakai lagi. Pajaknya dihitung dengan pembukuan dan tarif umum.',
      ),
    );
  }
  if (x.incomeOf(TaxKind.job) > 0 &&
      (t.figures[TaxField.gross.name] == null ||
          t.figures[TaxField.withheld.name] == null)) {
    out.add(
      const TaxIssue(
        'Angka bukti potong belum diisi',
        'Bagian Pajak masih memakai gaji yang diterima. Isi bruto dan PPh yang dipotong dari BPA1 atau BPA2.',
      ),
    );
  }
  if (g.before > 0 && g.gap > 0) {
    out.add(
      const TaxIssue(
        'Harta naik melebihi penghasilan',
        'Siapkan penjelasannya, misalnya hibah, warisan, atau harta lama yang baru dicatat.',
      ),
    );
  }
  return out;
}

/// Harga terakhir [i] lebih dari 45 hari sebelum [at].
bool _stale(Investment i, DateTime at) {
  final from = dayOf(at).subtract(const Duration(days: 45));
  bool fresh(DateTime d) => !dayOf(d).isBefore(from) && !dayOf(d).isAfter(at);
  return !i.prices.any((p) => fresh(p.at)) &&
      !i.trades.any((t) => t.kind != TradeKind.income && fresh(t.at));
}

/// Dokumen yang disiapkan sendiri: (kunci, nama, untuk apa). Hanya yang
/// cocok dengan isi [x].
List<(String, String, String)> taxDocs(TaxRecap x) {
  bool has(TaxTable t) =>
      x.assets.any((s) => s.table == t && s.rows.isNotEmpty);
  return [
    (
      'account',
      'Akun Coretax dan kode otorisasi aktif',
      'Dipakai untuk menandatangani SPT',
    ),
    ('family', 'Data keluarga sudah sesuai KK', 'Tanggungan menentukan PTKP'),
    if (x.incomeOf(TaxKind.job) > 0)
      (
        'slip',
        'Bukti potong BPA1 atau BPA2',
        'Dari pemberi kerja, atau unduh di Coretax',
      ),
    if (x.incomeOf(TaxKind.free) > 0)
      (
        'norm',
        'Pemberitahuan norma (NPPN)',
        'Paling lambat tiga bulan pertama tahun pajak',
      ),
    if (x.turnover.any((v) => v > 0))
      ('sales', 'Rekap omzet per bulan', 'Untuk lampiran PPh final UMKM'),
    if (has(TaxTable.cash))
      ('bank', 'Saldo rekening per 31 Desember', 'Cocokkan dengan mutasi bank'),
    if (has(TaxTable.invest))
      (
        'broker',
        'Laporan investasi per 31 Desember',
        'Dari sekuritas, bank, atau aplikasinya',
      ),
    if (has(TaxTable.property))
      ('land', 'SPPT PBB dan sertifikat', 'Untuk NJOP, luas, dan alamat'),
    if (x.zakat > 0)
      ('zakat', 'Bukti bayar zakat', 'Dari BAZNAS atau lembaga resmi'),
  ];
}

/// Kunci di TaxYear.done bahwa SPT-nya sudah dilaporkan.
const taxFiled = 'filed';
