/// Aturan otomatis: kata di catatan menentukan kategori, dompet, dan tag.
/// Aturan buatan sendiri selalu menang atas tebakan dari kebiasaan.
library;

import '../data/models.dart';
import '../data/repository.dart';

final _space = RegExp(r'\s+');

/// Frasa yang dicari sebuah aturan, huruf kecil.
List<String> rulePhrases(String match) => [
  for (final p in match.split(','))
    if (p.trim().toLowerCase().replaceAll(_space, ' ') case final s
        when s.length > 1)
      s,
];

final _patterns = <String, RegExp>{};

/// [phrase] ada di [text] sebagai kata utuh: "tol" tidak cocok dengan "botol".
bool _has(String text, String phrase) =>
    text.contains(phrase) &&
    (_patterns[phrase] ??= RegExp(
      '(?<![\\p{L}\\p{N}])${RegExp.escape(phrase)}(?![\\p{L}\\p{N}])',
      unicode: true,
    )).hasMatch(text);

/// Aturan untuk catatan [memo]. Bila beberapa cocok, frasa terpanjang yang
/// menang karena paling khusus, lalu aturan yang paling baru diubah.
AutoRule? ruleFor(Repository r, TxKind kind, String memo) {
  if (kind == TxKind.transfer || memo.isEmpty || r.autoRules.isEmpty) {
    return null;
  }
  final text = memo.toLowerCase().replaceAll(_space, ' ');
  AutoRule? best;
  var length = 0;
  for (final x in r.autoRules) {
    if (x.kind != kind) continue;
    for (final p in rulePhrases(x.match)) {
      if (p.length > length && _has(text, p)) {
        best = x;
        length = p.length;
      }
    }
  }
  return best;
}

/// Kategori dari aturan. Null bila tidak ada, atau kategorinya sudah dihapus.
String? ruleCategory(Repository r, TxKind kind, String memo) {
  final c = r.liveCategory(ruleFor(r, kind, memo)?.categoryId);
  return c?.kind == kind ? c?.id : null;
}

/// Dompet dari aturan. Null bila tidak ada, atau dompetnya sudah dihapus.
String? ruleWallet(Repository r, TxKind kind, String memo) {
  final a = r.account(ruleFor(r, kind, memo)?.accountId);
  return a == null || a.deleted ? null : a.id;
}

/// Tag yang bisa dibaca kembali dari catatan: tanpa pagar dan spasi.
String cleanTag(String s) => s
    .trim()
    .replaceAll(_space, '-')
    .replaceAll(RegExp(r'[^\p{L}\p{N}_-]', unicode: true), '')
    .toLowerCase();

/// [memo] dengan tag dari aturannya, bila belum ada.
String ruleMemo(Repository r, TxKind kind, String memo) =>
    _tagged(memo, ruleFor(r, kind, memo)?.tag ?? '');

String _tagged(String memo, String tag) =>
    tag.isEmpty || tagsOf(memo).contains(tag) ? memo : '$memo #$tag'.trim();

/// Catatan biasa: kategorinya boleh diganti tanpa merusak pasangannya (split,
/// reimburse, investasi, nota, modal, utang).
bool plainNote(Txn t) =>
    t.splits.isEmpty &&
    t.reimburseOf == null &&
    t.investId == null &&
    t.invoiceId == null &&
    t.equity == null &&
    t.loanOf == null &&
    t.extra['debt_id'] == null;

/// Catatan lama yang akan berubah bila [x] diterapkan. Dompetnya tidak
/// disentuh, karena itu mengubah saldo.
List<Txn> ruleTargets(Repository r, AutoRule x) {
  final phrases = rulePhrases(x.match);
  final category = r.liveCategory(x.categoryId)?.id;
  return [
    for (final t in r.allTxns)
      if (t.kind == x.kind &&
          plainNote(t) &&
          (category != null && t.categoryId != category ||
              _tagged(t.memo, x.tag) != t.memo))
        if (t.memo.toLowerCase().replaceAll(_space, ' ') case final text
            when phrases.any((p) => _has(text, p)))
          t,
  ];
}

/// Menerapkan [x] ke [list]. Hasilnya cara membatalkannya: catatan yang sejak
/// itu diubah lagi atau dihapus dibiarkan.
Future<Future<void> Function()> applyRule(
  Repository r,
  AutoRule x,
  List<Txn> list,
) async {
  final category = r.liveCategory(x.categoryId)?.id;
  final before = [
    for (final t in list) (id: t.id, category: t.categoryId, memo: t.memo),
  ];
  for (final t in list) {
    if (category != null) t.categoryId = category;
    t.memo = _tagged(t.memo, x.tag);
  }
  await r.upsertAll(list);
  return () async {
    final back = <Txn>[];
    for (final b in before) {
      final t = r.txn(b.id);
      if (t == null || t.deleted) continue;
      if (category != null && t.categoryId != category) continue;
      if (t.memo != _tagged(b.memo, x.tag)) continue;
      back.add(
        t
          ..categoryId = b.category
          ..memo = b.memo,
      );
    }
    await r.upsertAll(back);
  };
}
