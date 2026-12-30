/// Peringatan belanja: jenis belanja yang terlalu besar untuk pemasukan, atau
/// melonjak dari kebiasaan sendiri. Batas kos dan cicilan (30%) adalah patokan
/// umum perencana keuangan; selebihnya saran awal yang bisa diubah pengguna.
library;

import '../core/format.dart' show fmtPercent;
import '../data/models.dart';
import '../data/repository.dart';
import 'budget_alert.dart' show BudgetAlert;
import 'calc.dart';
import 'health.dart' show recordedFrom;
import 'spend_level.dart' show minSpendNotes;

/// Jenis belanja yang diawasi. Berobat, sekolah, sedekah, dan keluarga sengaja
/// tidak ada: itu bukan hal yang pantas disuruh dikurangi.
enum WatchGroup {
  rent('Kos & kontrakan', 'Kosmu', 'home', 0xFF0CA678, 30),
  coffee('Ngopi', 'Pengeluaran ngopimu', 'coffee', 0xFFCE4422, 5),
  snack('Jajan', 'Jajanmu', 'snack', 0xFFE8590C, 5),
  eatOut(
    'Makan di luar',
    'Pengeluaran makan di luarmu',
    'bowl',
    0xFFE8590C,
    10,
  ),
  food('Makan sehari-hari', 'Belanja makanmu', 'food', 0xFFE8590C, 30),
  smoke('Rokok', 'Belanja rokokmu', 'cigarette', 0xFF495057, 5),
  shopping('Belanja barang', 'Belanja barangmu', 'bag', 0xFFD6336C, 10),
  fun('Hiburan & game', 'Pengeluaran hiburanmu', 'popcorn', 0xFFAE3EC9, 10),
  subs('Langganan', 'Biaya langgananmu', 'app', 0xFF7822CE, 5),
  utility(
    'Listrik & internet',
    'Tagihan listrik dan internetmu',
    'bolt',
    0xFFF59F00,
    10,
  ),
  transport('Transportasi', 'Ongkos transportasimu', 'bus', 0xFF1C7ED6, 15),
  debt('Cicilan', 'Cicilanmu', 'credit', 0xFFC2255C, 30);

  const WatchGroup(
    this.label,
    this.subject,
    this.icon,
    this.color,
    this.percent,
  );
  final String label, subject, icon;
  final int color;

  /// Batas bawaan, persen dari pemasukan sebulan.
  final int percent;

  /// Kewajiban tetap: tidak dibandingkan dengan kebiasaan, karena naiknya
  /// berarti pindah kos atau ada cicilan baru, bukan kebablasan.
  bool get fixed => this == rent || this == debt;
}

const _roots = {
  'kopi': WatchGroup.coffee,
  'ngopi': WatchGroup.coffee,
  'jajan': WatchGroup.snack,
  'makanan': WatchGroup.food,
  'makan': WatchGroup.food,
  'rokok': WatchGroup.smoke,
  'belanja': WatchGroup.shopping,
  'pakaian': WatchGroup.shopping,
  'hiburan': WatchGroup.fun,
  'game': WatchGroup.fun,
  'langganan': WatchGroup.subs,
  'listrik': WatchGroup.utility,
  'internet & pulsa': WatchGroup.utility,
  'transportasi': WatchGroup.transport,
  'cicilan': WatchGroup.debt,
  'kos': WatchGroup.rent,
};

/// Subkategori yang berbeda dari kategori utamanya. Null = tidak diawasi.
const _subs = <String, WatchGroup?>{
  'sewa kos/kontrakan': WatchGroup.rent,
  'jajan & camilan': WatchGroup.snack,
  'minuman & es': WatchGroup.snack,
  'es krim & dessert': WatchGroup.snack,
  'gorengan': WatchGroup.snack,
  'cokelat & permen': WatchGroup.snack,
  'pesan antar': WatchGroup.eatOut,
  'makan di restoran': WatchGroup.eatOut,
  'makanan cepat saji': WatchGroup.eatOut,
  'makanan jepang & korea': WatchGroup.eatOut,
  'seafood': WatchGroup.eatOut,
  'nongkrong': WatchGroup.eatOut,
  // Kebutuhan rumah, bukan belanja yang bisa ditahan.
  'kebutuhan harian': null,
  'belanja pasar': null,
  'belanja bulanan': null,
};

/// Kelompok tiap kategori pengeluaran, menurut namanya.
Map<String, WatchGroup> watchGroups(Repository r) => r.memo('watch:groups', () {
  final out = <String, WatchGroup>{};
  for (final c in r.allCategories) {
    if (c.kind != TxKind.expense) continue;
    final name = c.name.trim().toLowerCase();
    final root = r.category(r.rootId(c.id))?.name.trim().toLowerCase();
    final g = _subs.containsKey(name)
        ? _subs[name]
        : _roots[name] ?? _roots[root];
    if (g != null) out[c.id] = g;
  }
  return out;
});

enum WatchLevel { ok, high, severe }

class WatchItem {
  const WatchItem({
    required this.group,
    required this.spent,
    required this.count,
    required this.months,
    required this.income,
    required this.percent,
    required this.usual,
    required this.level,
    required this.byIncome,
    required this.start,
    this.categoryId,
  });
  final WatchGroup group;

  /// Belanja bulan ini sampai hari ini. Sewa yang dibayar untuk beberapa bulan
  /// ([months]) sudah dibagi rata.
  final int spent;

  /// Banyak catatannya.
  final int count;
  final int months;

  /// Pemasukan sebulan yang menjadi patokan, 0 bila belum bisa dipakai.
  final int income;

  /// Batas dalam persen pemasukan, 0 = tidak diawasi.
  final int percent;

  /// Rata-rata sebulan dari bulan-bulan sebelumnya, 0 bila belum ada.
  final int usual;
  final WatchLevel level;

  /// Peringatannya karena batas pemasukan; selain itu karena melonjak.
  final bool byIncome;
  final DateTime start;

  /// Kategori untuk membuka catatannya, bila cukup satu.
  final String? categoryId;

  bool get warn => level != WatchLevel.ok;
  double get share => income <= 0 ? 0 : spent / income;
  int get limit => income * percent ~/ 100;

  /// Yang sebaiknya tidak dilewati.
  int get goal => byIncome ? limit : usual;

  /// Sama untuk peringatan yang sama. Naik menjadi "sangat" berarti kunci baru.
  String get key =>
      'watch:${group.name}:${ymd(start)}:${level == WatchLevel.severe ? 100 : 80}';

  String get title {
    if (group.fixed) {
      return '${group.subject} ${level == WatchLevel.severe ? 'sangat' : 'terlalu'} '
          '${group == WatchGroup.rent ? 'mahal' : 'berat'} untuk pemasukanmu';
    }
    return '${group.subject} sudah '
        '${level == WatchLevel.severe ? 'sangat ' : ''}tinggi';
  }

  String why(String Function(int) money) {
    final sum = months > 1
        ? 'Setara ${money(spent)} sebulan'
        : '${money(spent)} bulan ini';
    return byIncome
        ? '$sum, ${_pct(share)} dari pemasukan. Batas wajarnya $percent%.'
        : '$sum, padahal biasanya sekitar ${money(usual)} sebulan.';
  }

  /// Saran yang bisa langsung dikerjakan.
  String tip(String Function(int) money) {
    if (group == WatchGroup.rent) {
      return 'Usahakan paling mahal ${money(goal)} sebulan. Coba tawar, cari '
          'teman sekamar, atau lihat tempat lain saat sewanya habis.';
    }
    if (group == WatchGroup.debt) {
      return 'Usahakan paling banyak ${money(goal)} sebulan. Tahan cicilan '
          'baru sampai ada yang lunas.';
    }
    final each = count == 0 ? 0 : spent / count;
    final times = each <= 0 ? 0 : (goal / each).floor();
    if (count >= 4 && times > 0 && times < count) {
      return 'Sudah $count kali, rata-rata ${money(each.round())}. Tahan dulu '
          'sampai akhir bulan. Bulan depan cukup $times kali.';
    }
    return 'Tahan dulu sampai akhir bulan. Bulan depan usahakan di bawah '
        '${money(goal)}.';
  }
}

/// Persen untuk kalimat: "9%", bukan "9,0%".
String _pct(double v) => fmtPercent(v).replaceAll(',0%', '%');
String watchPercent(double v) => _pct(v);

/// Lonjakan di bawah jumlah ini tidak perlu diributkan.
const minWatchRise = 50000;

/// Semua kelompok untuk bulan yang memuat [now], yang paling parah lebih dulu.
/// Buku usaha, transfer, dan uang kantor tidak ikut.
List<WatchItem> spendWatch(Repository r, DateTime now) =>
    // Batasnya ikut kunci: mengubah pengaturan tidak menghapus hitungan data.
    r.memo(
      'watch:${ymd(now)}:${r.settings.monthStart}:'
      '${r.settings.watchLimits}:${r.settings.rentMonths}',
      () => _watch(r, now),
    );

List<WatchItem> watchWarnings(Repository r, DateTime now) => [
  for (final x in spendWatch(r, now))
    if (x.warn) x,
];

List<WatchItem> _watch(Repository r, DateTime now) {
  final s = r.settings;
  final groups = watchGroups(r);
  final biz = {
    for (final b in r.books)
      if (b.business) b.id,
  };
  DateRange month(int o) =>
      periodRange(PeriodType.month, o, now, monthStart: s.monthStart);
  List<Txn> list(DateTime from, DateTime to) => [
    for (final t in r.allBetween(from, to))
      if (t.personal && !biz.contains(t.bookId)) t,
  ];
  Map<WatchGroup, int> sums(List<Txn> l) {
    final out = <WatchGroup, int>{};
    for (final e in byCategory(l, TxKind.expense).entries) {
      if (groups[e.key] case final g?) out[g] = (out[g] ?? 0) + e.value;
    }
    return out;
  }

  final cur = month(0);
  final mine = list(cur.start, dayOf(now));
  final spent = sums(mine);
  final counts = <WatchGroup, int>{};
  final cats = <WatchGroup, Set<String>>{};
  for (final t in mine) {
    if (t.kind != TxKind.expense) continue;
    final hit = <WatchGroup>{};
    for (final (c, _) in t.parts) {
      if (groups[c] case final g?) {
        hit.add(g);
        (cats[g] ??= {}).add(c!);
      }
    }
    for (final g in hit) {
      counts[g] = (counts[g] ?? 0) + 1;
    }
  }

  final past = <Map<WatchGroup, int>>[];
  // Bulan yang uang masuknya tidak dicatat dilewati, supaya patokannya tidak
  // terlalu kecil. Bulan yang baru dicatat dari tengah hanya dipakai bila
  // belum ada bulan lain.
  final paid = <({bool whole, int income, int expense})>[];
  for (var i = 1; i <= 3; i++) {
    final m = month(-i);
    final l = list(m.start, m.end);
    final whole = recordedFrom(r, m);
    final got = sumKind(l, TxKind.income);
    if (got > 0) {
      paid.add((
        whole: whole,
        income: got,
        expense: sumKind(l, TxKind.expense),
      ));
    }
    if (whole &&
        l.where((t) => t.kind == TxKind.expense).length >= minSpendNotes) {
      past.add(sums(l));
    }
  }
  if (paid.any((x) => x.whole)) paid.removeWhere((x) => !x.whole);
  int mean(Iterable<int> l) =>
      l.isEmpty ? 0 : (l.fold<int>(0, (a, v) => a + v) / l.length).round();

  // Pemasukan yang jauh di bawah belanja berarti belum lengkap dicatat, jadi
  // tidak adil dijadikan patokan.
  final before = mean(paid.map((x) => x.income));
  final current = sumKind(mine, TxKind.income);
  var income = before > current ? before : current;
  final need = before > current
      ? mean(paid.map((x) => x.expense))
      : sumKind(mine, TxKind.expense);
  if (income * 2 < need) income = 0;

  final out = <WatchItem>[];
  for (final g in WatchGroup.values) {
    var v = spent[g] ?? 0;
    var months = 1;
    if (g == WatchGroup.rent && v > 0) {
      months = _rentMonths(r, now, cur, groups);
      v = (v / months).round();
    }
    final percent = s.watchLimits[g.name] ?? g.percent;
    final usual = past.length < 2 || g.fixed
        ? 0
        : mean(past.map((m) => m[g] ?? 0));
    // Sewa melebihi pemasukan sebulan hampir pasti dibayar untuk setahun.
    final unclear =
        g == WatchGroup.rent && months == 1 && s.rentMonths == 0 && v > income;
    final byIncome =
        percent > 0 && income > 0 && !unclear && v * 100 > income * percent;
    final jump =
        percent > 0 &&
        usual > 0 &&
        v >= usual * 1.5 &&
        v - usual >= minWatchRise;
    final severe = byIncome
        ? v * 100 >= income * percent * 1.5
        : v >= usual * 2.5;
    final ids = cats[g] ?? const <String>{};
    final rootsOf = {for (final c in ids) r.rootId(c)};
    final root = rootsOf.length == 1 ? rootsOf.first : null;
    out.add(
      WatchItem(
        group: g,
        spent: v,
        count: counts[g] ?? 0,
        months: months,
        income: income,
        percent: percent,
        usual: usual,
        level: !byIncome && !jump
            ? WatchLevel.ok
            : severe
            ? WatchLevel.severe
            : WatchLevel.high,
        byIncome: byIncome,
        start: cur.start,
        categoryId: ids.length == 1
            ? ids.first
            // Seluruh isi kategori utamanya satu kelompok, mis. Kopi.
            : root != null &&
                  groups[root] == g &&
                  r.childrenOf(root).every((c) => groups[c.id] == g)
            ? root
            : null,
      ),
    );
  }
  double weight(WatchItem x) => !x.warn
      ? x.share - 1000
      : (x.level == WatchLevel.severe ? 100 : 0) +
            (x.goal <= 0 ? 0 : x.spent / x.goal);
  return out..sort((a, b) => weight(b).compareTo(weight(a)));
}

/// Pembayaran sewa bulan ini untuk berapa bulan: pilihan pengguna, tagihan
/// berulangnya, atau jarak dari pembayaran sebelumnya.
int _rentMonths(
  Repository r,
  DateTime now,
  DateRange cur,
  Map<String, WatchGroup> groups,
) {
  if (r.settings.rentMonths > 0) return r.settings.rentMonths;
  for (final x in r.recurring) {
    if (!x.active ||
        x.kind != TxKind.expense ||
        groups[x.categoryId] != WatchGroup.rent) {
      continue;
    }
    if (x.frequency == Frequency.year) return 12 * x.every;
    if (x.frequency == Frequency.month) return x.every;
  }
  final from = DateTime(cur.start.year - 1, cur.start.month - 1);
  final before = DateTime(cur.start.year, cur.start.month, cur.start.day - 1);
  for (final t in r.allBetween(from, before)) {
    if (t.kind != TxKind.expense || !t.personal) continue;
    if (!t.parts.any((p) => groups[p.$1] == WatchGroup.rent)) continue;
    // Dari jarak harinya: 31 Oktober ke 1 Desember tetap sewa sebulan.
    final paid = r
        .allBetween(cur.start, now)
        .lastWhere(
          (x) =>
              x.personal && x.parts.any((p) => groups[p.$1] == WatchGroup.rent),
        );
    final gap = (daysBetween(t.occurredAt, paid.occurredAt) / 30.4).round();
    return gap.clamp(1, 12);
  }
  return 1;
}

/// Untuk notifikasi, sekali per bulan dan sekali lagi bila makin parah.
List<BudgetAlert> watchAlerts(
  Repository r,
  DateTime now,
  String Function(int) money,
) => [
  for (final x in watchWarnings(r, now))
    (key: x.key, title: x.title, body: x.why(money)),
];

/// Pesan setelah [t] disimpan bila jenis belanjanya sudah terlalu tinggi. Null
/// bila masih wajar atau [t] bukan belanja pribadi bulan ini.
String? watchWarning(
  Repository r,
  Txn t,
  DateTime now,
  String Function(int) money,
) {
  if (t.kind != TxKind.expense ||
      !t.personal ||
      r.book(t.bookId)?.business == true ||
      dayOf(t.occurredAt).isAfter(dayOf(now))) {
    return null;
  }
  final groups = watchGroups(r);
  final mine = {for (final (c, _) in t.parts) ?groups[c]};
  for (final x in watchWarnings(r, now)) {
    if (!mine.contains(x.group) || t.occurredAt.isBefore(x.start)) continue;
    return '${x.title}. ${x.why(money)}';
  }
  return null;
}
