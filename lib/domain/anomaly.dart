/// Penjaga catatan: mencari yang tampak salah ketik di seluruh riwayat, yaitu
/// catatan kembar, nol yang kurang atau lebih, dan belanja jauh di atas
/// kebiasaan. Hanya menandai, tidak pernah mengubah sendiri.
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'auto_rule.dart' show plainNote;

enum OddKind { twin, zeros, high }

class Odd {
  const Odd(this.kind, this.txns, {this.usual = 0, this.fix = 0});
  final OddKind kind;

  /// Yang ditandai, terbaru dulu. Lebih dari satu hanya untuk yang kembar.
  final List<Txn> txns;

  /// Jumlah yang biasa.
  final int usual;

  /// Jumlah yang mungkin dimaksud (hanya untuk [OddKind.zeros]).
  final int fix;
  Txn get first => txns.first;
}

/// Sudah dibilang benar. Bila jumlahnya diubah lagi, diperiksa ulang.
bool _fine(Txn t) => t.extra['wajar'] == t.amount;

/// Tandai benar, supaya tidak ditanya lagi di perangkat mana pun.
Future<void> markFine(Repository r, Odd x) => r.upsertAll([
  for (final t in x.txns)
    if (r.txn(t.id) case final live? when !live.deleted)
      live..extra['wajar'] = live.amount,
]);

String _memo(Txn t) =>
    t.memo.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

int _at(List<int> sorted, double q) =>
    sorted[((sorted.length - 1) * q).floor()];

/// Jumlah biasa untuk satu keterangan. 0 bila belum ada kebiasaan yang jelas.
int _usual(List<int>? sorted) {
  if (sorted == null || sorted.length < 4) return 0;
  final low = _at(sorted, .25), high = _at(sorted, .75);
  return low > 0 && high <= low * 3 ? _at(sorted, .5) : 0;
}

/// Semua yang perlu dicek, terbaru dulu.
List<Odd> findOdd(Repository r, DateTime now) {
  final notes = [
    for (final t in r.allTxns)
      if (t.kind != TxKind.transfer && t.amount > 0 && t.personal) t,
  ];
  String? root(Txn t) => r.parentMap[t.categoryId] ?? t.categoryId;
  final byMemo = <String, List<int>>{}, byCat = <String, List<int>>{};
  final since = DateTime(now.year - 1, now.month, now.day);
  final twins = <String, Map<String, List<Txn>>>{};
  String memoKey(Txn t) => '${t.kind.name}|${_memo(t)}';
  for (final t in notes) {
    if (_memo(t).length >= 3) (byMemo[memoKey(t)] ??= []).add(t.amount);
    if (t.recurringId != null) continue;
    if (t.kind == TxKind.expense && t.occurredAt.isAfter(since)) {
      (byCat['${root(t)}'] ??= []).add(t.amount);
    }
    // Parkir dan jajan kecil memang sering sama persis.
    if (t.amount >= 10000 && plainNote(t)) {
      final d = t.occurredAt;
      final what =
          '${memoKey(t)}|${t.amount}|${t.accountId}|${t.categoryId}|${t.bookId}';
      ((twins[what] ??= {})['${d.year}-${d.month}-${d.day}'] ??= []).add(t);
    }
  }
  for (final l in [...byMemo.values, ...byCat.values]) {
    l.sort();
  }

  final out = <Odd>[];
  final seen = <String>{};
  for (final days in twins.values) {
    final pairs = [
      for (final l in days.values)
        if (l.length > 1) l,
    ];
    // Berulang di tiga hari atau lebih berarti kebiasaan, bukan salah catat.
    if (pairs.length >= 3) continue;
    for (final l in pairs) {
      if (l.every(_fine)) continue;
      out.add(Odd(OddKind.twin, l));
      seen.addAll([for (final t in l) t.id]);
    }
  }
  final recent = DateTime(now.year, now.month, now.day - 90);
  for (final t in notes) {
    if (_fine(t) || !plainNote(t) || seen.contains(t.id)) continue;
    // Jumlahnya dari rincian struk, bukan diketik.
    if (t.items.isNotEmpty) continue;
    final usual = _usual(byMemo[memoKey(t)]);
    if (usual > 0) {
      final fix = _zeroFix(t.amount, usual);
      if (fix != null) {
        out.add(Odd(OddKind.zeros, [t], usual: usual, fix: fix));
      }
      // Keterangan ini punya harga biasa sendiri, jadi tidak perlu
      // dibandingkan dengan seluruh kategorinya.
      if (fix != null || t.amount <= usual * 2) continue;
    }
    if (t.kind != TxKind.expense ||
        t.recurringId != null ||
        t.amount < 100000 ||
        t.occurredAt.isBefore(recent)) {
      continue;
    }
    final all = byCat['${root(t)}'];
    if (all == null || all.length < 10) continue;
    final most = _at(all, .9);
    if (t.amount >= most * 5) {
      out.add(Odd(OddKind.high, [t], usual: _at(all, .5)));
    }
  }
  return out..sort((a, b) => b.first.occurredAt.compareTo(a.first.occurredAt));
}

/// 180.000 padahal biasanya 18.000: kelebihan satu nol. Null bila bukan.
int? _zeroFix(int amount, int usual) {
  for (final k in const [10, 100, 1000]) {
    for (final (hit, fix) in [
      (amount % k == 0, amount ~/ k),
      (true, amount * k),
    ]) {
      final x = fix / usual;
      if (hit && x > .75 && x < 1.34) return fix;
    }
  }
  return null;
}

/// Membetulkan jumlah [x]. Hasilnya cara membatalkan.
Future<Future<void> Function()> fixZeros(Repository r, Odd x) async {
  final t = r.txn(x.first.id)!;
  final before = t.amount;
  await r.upsert(t..amount = x.fix);
  return () async {
    final now = r.txn(t.id);
    if (now == null || now.deleted || now.amount != x.fix) return;
    await r.upsert(now..amount = before);
  };
}
