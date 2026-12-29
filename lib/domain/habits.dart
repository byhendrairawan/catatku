/// Kebiasaan mencatat: dompet yang biasa dipakai per kategori, kategori yang
/// biasa dipilih untuk catatan tertentu, dan tanggal gajian. Semuanya dihitung
/// di perangkat dari catatan yang sudah ada, tanpa menyimpan data baru.
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'auto_rule.dart';
import 'quick_entry.dart' show parseQuick;

/// Banyaknya catatan terakhir yang dilihat.
const _window = 1500;

/// Catatan yang dibuat sendiri, terbaru dulu: yang otomatis, uang investasi,
/// modal usaha, dan penggantian bukan pilihan sehari-hari.
Iterable<Txn> _recent(Repository r) => r.allTxns
    .take(_window)
    .where(
      (t) =>
          t.kind != TxKind.transfer &&
          t.recurringId == null &&
          t.investId == null &&
          t.reimburseOf == null &&
          t.equity == null &&
          !t.loan &&
          t.extra['sample'] != true,
    );

/// Dompet untuk catatan baru: dari aturan otomatis untuk [memo], yang terakhir
/// dipakai untuk kategori ini, lalu untuk kategori utamanya, selain itu dompet
/// utama.
String? usualAccount(
  Repository r,
  TxKind kind,
  String? categoryId, {
  String memo = '',
}) {
  if (ruleWallet(r, kind, memo) case final id?) return id;
  if (categoryId != null && kind != TxKind.transfer) {
    final last = r.memo('habit:wallet:${kind.name}', () {
      final out = <String, String>{};
      for (final t in _recent(r)) {
        final a = r.account(t.accountId);
        if (t.kind != kind || a == null || a.deleted) continue;
        for (final (c, _) in t.parts) {
          if (c == null) continue;
          out.putIfAbsent(c, () => a.id);
          if (r.rootId(c) case final root?) {
            out.putIfAbsent('/$root', () => a.id);
          }
        }
      }
      return out;
    });
    final id = last[categoryId] ?? last['/${r.rootId(categoryId)}'];
    if (id != null) return id;
  }
  return r.mainAccount?.id;
}

final _noise = RegExp(r'#\S+|[^\p{L}\s]+', unicode: true);

/// Catatan tanpa angka, tanda baca, dan tag: "Kopi Tuku 18rb #kantor" menjadi
/// "kopi tuku rb".
String _phrase(String memo) => memo
    .toLowerCase()
    .replaceAll(_noise, ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class _MemoIndex {
  final phrases = <String, String>{};
  final words = <String, Map<String, int>>{};
}

/// Menebak kategori dari [memo]: aturan otomatis, yang pernah dipilih untuk catatan yang sama,
/// lalu kata yang hampir selalu masuk satu kategori, lalu kata kunci umum.
/// Null bila tidak ada petunjuk yang cukup kuat.
String? guessCategory(Repository r, TxKind kind, String memo) {
  if (ruleCategory(r, kind, memo) case final id?) return id;
  final q = _phrase(memo);
  if (kind == TxKind.transfer || q.length < 3) return null;
  final x = r.memo('habit:memo:${kind.name}', () {
    final out = _MemoIndex();
    for (final t in _recent(r)) {
      final c = r.liveCategory(t.categoryId);
      if (t.kind != kind || c == null || t.splits.isNotEmpty) continue;
      final p = _phrase(t.memo);
      if (p.length < 3) continue;
      out.phrases.putIfAbsent(p, () => c.id);
      for (final w in p.split(' ').toSet()) {
        if (w.length < 4) continue;
        final n = out.words[w] ??= {};
        n[c.id] = (n[c.id] ?? 0) + 1;
      }
    }
    return out;
  });
  if (x.phrases[q] case final id?) return id;
  String? best;
  var votes = 0;
  for (final w in q.split(' ')) {
    final n = x.words[w];
    if (n == null) continue;
    final total = n.values.fold(0, (a, b) => a + b);
    final top = n.entries.reduce((a, b) => b.value > a.value ? b : a);
    // Kata seperti "bayar" tersebar di banyak kategori: bukan petunjuk.
    if (top.value >= 3 && top.value / total >= .8 && top.value > votes) {
      best = top.key;
      votes = top.value;
    }
  }
  if (best != null) return best;
  // Angka 1 hanya supaya teks tanpa nominal tetap diurai.
  final p = parseQuick('$q 1', r.categories);
  return p?.kind == kind ? p?.categoryId : null;
}

/// Tanggal gajian yang terlihat dari tiga bulan terakhir, bila hitungan bulan
/// masih mulai tanggal 1. Null bila polanya tidak jelas atau gajinya memang
/// masuk di awal bulan.
int? paydayPattern(Repository r, DateTime now) {
  if (r.settings.monthStart != 1) return null;
  final from = DateTime(now.year, now.month - 3, 1);
  final biz = {
    for (final b in r.books)
      if (b.business) b.id,
  };
  // Pemasukan terbesar tiap bulan, dengan hari ini sebagai batasnya.
  final top = <int, Txn>{};
  for (final t in r.allBetween(from, now)) {
    if (t.kind != TxKind.income || !t.personal || biz.contains(t.bookId)) {
      continue;
    }
    if (t.extra['sample'] == true) continue;
    final m = t.occurredAt.year * 12 + t.occurredAt.month;
    final had = top[m];
    if (had == null || t.amount > had.amount) top[m] = t;
  }
  final last = [
    for (var i = 3; i >= 1; i--)
      top[DateTime(now.year, now.month - i).year * 12 +
          DateTime(now.year, now.month - i).month],
  ];
  if (last.contains(null)) return null;
  final days = [for (final t in last) t!.occurredAt.day]..sort();
  final pays = [for (final t in last) t!.amount]..sort();
  // Gaji maju sehari dua hari saat libur; selebihnya bukan pola.
  if (days.last - days.first > 3 || days.first < 5) return null;
  if (pays.first < pays.last * .6) return null;
  // Tanggal paling awal, supaya gaji selalu jatuh di awal periodenya.
  return days.first.clamp(1, 28);
}
