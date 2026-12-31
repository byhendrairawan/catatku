/// Bertanya ke seluruh riwayat catatan di perangkat: berapa, berapa kali, kapan
/// terakhir, dan rata-ratanya. AI daring hanya menerima hasilnya.
library;

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'assistant.dart';
import 'calc.dart';
import 'category_find.dart';
import 'month.dart' show shownTxns;
import 'quick_entry.dart';
import 'secrets.dart';
import 'spoken.dart';
import 'txn_filter.dart';

enum QueryOp { sum, count, last, list, average, max }

enum QueryGroup { none, month, category }

class NoteQuery {
  const NoteQuery(
    this.op, {
    this.filter = const TxnFilter(),
    this.by = QueryGroup.none,
    this.label = 'sepanjang catatanmu',
  });
  final QueryOp op;
  final TxnFilter filter;
  final QueryGroup by;

  /// Periode dalam kata, mis. "bulan lalu".
  final String label;
}

/// Hasil [q] dalam kalimat. [money] menulis nominalnya.
String runQuery(
  Repository r,
  NoteQuery q,
  String Function(int) money, {
  DateTime? now,
}) {
  final at = now ?? DateTime.now();
  final f = q.filter;

  /// Awal bulan keuangan yang memuat [d], mengikuti tanggal mulai bulan.
  DateTime monthOf(DateTime d) =>
      DateTime(d.year, d.month - (d.day < r.settings.monthStart ? 1 : 0));
  final cats = f.categoryId == null
      ? null
      : {f.categoryId, for (final c in r.childrenOf(f.categoryId)) c.id};

  /// Bagian yang ditanyakan saja, bila satu catatan dibagi ke beberapa
  /// kategori.
  int value(Txn t) => cats == null
      ? t.amount
      : t.parts.fold(0, (a, p) => cats.contains(p.$1) ? a + p.$2 : a);
  final hits = [
    // Sama dengan Beranda: buku usaha tidak ikut saat semua buku dilihat.
    for (final t in f.apply(r, shownTxns(r)))
      if (t.kind != TxKind.transfer && t.personal) t,
  ];
  final what = [
    if (f.query.trim().isNotEmpty) '"${f.query.trim()}"',
    if (r.category(f.categoryId) case final c?) c.name,
    if (r.account(f.accountId) case final a?) 'lewat ${a.name}',
    if (f.min != null) 'mulai ${money(f.min!)}',
    if (f.max != null) 'sampai ${money(f.max!)}',
  ].join(' ');
  final subject = what.isEmpty
      ? (f.kind == TxKind.income ? 'Pemasukan' : 'Pengeluaran')
      : what;
  if (hits.isEmpty) return 'Tidak ada catatan $subject ${q.label}.';
  String line(Txn t) {
    final memo = t.memo.replaceAll('\n', ' ').trim();
    final name = secretKind(memo) != null
        ? '(disembunyikan)'
        : memo.isEmpty
        ? r.catLabel(t.categoryId)
        : clipText(memo, 60);
    return '${fdate(t.occurredAt)}: $name ${money(value(t))}';
  }

  final out = hits.where((t) => t.kind == TxKind.expense).toList();
  final into = hits.where((t) => t.kind == TxKind.income).toList();
  int sum(Iterable<Txn> l) => l.fold(0, (a, t) => a + value(t));
  // Pemasukan dan pengeluaran tidak pernah dijumlahkan jadi satu.
  String total() => [
    if (out.isNotEmpty) money(sum(out)),
    if (into.isNotEmpty) '${out.isEmpty ? '' : 'masuk '}${money(sum(into))}',
  ].join(', ');

  switch (q.op) {
    case QueryOp.count:
      return '$subject ${q.label}: ${hits.length} kali, total ${total()}.';
    case QueryOp.last:
      final past = hits.where((t) => !dayOf(t.occurredAt).isAfter(dayOf(at)));
      final t = past.firstOrNull ?? hits.last;
      final days = daysBetween(t.occurredAt, at);
      return 'Terakhir ${line(t)}'
          '${days > 0 ? ', $days hari lalu' : ''}.'
          '${hits.length > 1 ? ' Semuanya ${hits.length} kali.' : ''}';
    case QueryOp.max:
      final top = hits.reduce((a, b) => value(b) > value(a) ? b : a);
      return 'Terbesar ${q.label}: ${line(top)}.';
    case QueryOp.list:
      return [
        '$subject ${q.label}: ${hits.length} catatan, total ${total()}.',
        for (final t in hits.take(12)) '• ${line(t)}',
        if (hits.length > 12) 'dan ${hits.length - 12} lainnya.',
      ].join('\n');
    case QueryOp.average:
      // Bulan sebelum mulai mencatat tidak ikut membagi.
      final first = dayOf((r.txns.lastOrNull ?? hits.last).occurredAt);
      final start = f.range?.start;
      final from = start == null
          ? dayOf(hits.last.occurredAt)
          : start.isBefore(first)
          ? first
          : start;
      final end = f.range?.end ?? at;
      final to = end.isAfter(at) ? at : end;
      final a = monthOf(from), b = monthOf(to);
      final months = (b.year - a.year) * 12 + b.month - a.month + 1;
      final n = months < 1 ? 1 : months;
      final list = out.isNotEmpty ? out : into;
      return 'Rata-rata $subject ${q.label}: ${money((sum(list) / n).round())} '
          'per bulan ($n bulan), ${money((sum(list) / list.length).round())} '
          'sekali catat.';
    case QueryOp.sum:
      final head =
          '$subject ${q.label}: ${total()} dari ${hits.length} catatan.';
      final list = out.isNotEmpty ? out : into;
      switch (q.by) {
        case QueryGroup.none:
          return head;
        case QueryGroup.month:
          final m = <DateTime, int>{};
          for (final t in list) {
            final k = monthOf(t.occurredAt);
            m[k] = (m[k] ?? 0) + value(t);
          }
          return [
            head,
            for (final e in m.entries.take(12))
              '• ${bulanPanjang[e.key.month - 1]} ${e.key.year}: ${money(e.value)}',
          ].join('\n');
        case QueryGroup.category:
          final m = <String?, int>{};
          for (final t in list) {
            for (final (id, v) in t.parts) {
              if (cats != null && !cats.contains(id)) continue;
              m[id] = (m[id] ?? 0) + v;
            }
          }
          final top =
              (cats == null ? rollUp(m, r.parentMap) : m).entries.toList()
                ..sort((a, b) => b.value.compareTo(a.value));
          return [
            head,
            for (final e in top.take(10))
              '• ${r.category(e.key)?.name ?? 'Tanpa kategori'}: ${money(e.value)}',
          ].join('\n');
      }
  }
}

final _periodRe = RegExp(
  r'\b(?:hari ini|kemarin|(?:minggu|pekan|bulan|tahun) (?:ini|lalu|kemarin)|'
  r'tahun 20\d\d|(?:januari|jan|februari|feb|maret|mar|april|apr|mei|juni|jun|'
  r'juli|jul|agustus|agu|agt|september|sept|sep|oktober|okt|november|nov|'
  r'desember|des)(?: 20\d\d)?|20\d\d)\b',
);
final _since = RegExp(r'\b(?:sejak|mulai|dari)\s+$');
final _above = RegExp(
  r'(?:\b(?:di ?atas|lebih dari)|>)\s*(rp\.?\s*)?(\d[\d.,]*\s*(?:rb|ribu|k|jt|juta)?)',
);
final _below = RegExp(
  r'(?:\b(?:di ?bawah|kurang dari)|<)\s*(rp\.?\s*)?(\d[\d.,]*\s*(?:rb|ribu|k|jt|juta)?)',
);
final _noise = RegExp(
  r'\b(?:berapa|kali|kapan|terakhir|total|semua|jumlah|rata-rata|rata rata|'
  r'rerata|rata|per ?bulan|sebulan|tiap bulan|per ?kategori|pengeluaran|'
  r'pemasukan|pendapatan|uang|habis|keluar|masuk|beli|belanja|bayar|membayar|'
  r'aku|saya|ku|untuk|buat|di|ke|dari|yang|sudah|udah|pernah|itu|sih|ya|dong|'
  r'apa|saja|aja|catatan|transaksi|daftar|tampilkan|tunjukkan|lihat|cari|'
  r'carikan|tolong|coba|cek|selama|dalam|pada|dan|nya|paling|terbesar|mahal|'
  r'besar|sejak|mulai|sampai|sekarang|kategori|ada|adalah|jadi|kalau)\b',
);

final _elsewhere = RegExp(
  r'\b(?:saldo|anggaran|budget|sisa|insight|hemat|saran|tips|target|kekayaan)\b',
);

int? _amount(String s) => parseQuick('x $s', const [])?.amount;

/// Pertanyaan tentang riwayat. Null bila bukan, atau sudah dijawab dengan cara
/// lain oleh asisten.
NoteQuery? parseQuery(Repository r, String message, {DateTime? now}) {
  final at = now ?? DateTime.now();
  var s = spokenDigits(message.toLowerCase()).replaceAll(RegExp('[?!]'), ' ');
  DateRange? range;
  var label = 'sepanjang catatanmu';
  var since = false;
  // Dibaca lebih dulu: "terakhir" di sini bukan "kapan terakhir".
  if (lastSpanRe.firstMatch(s) case final p?) {
    range = lastSpan(p, at, monthStart: r.settings.monthStart);
    label = p[0]!.trim();
    since = true;
    s = s.replaceRange(p.start, p.end, ' ');
  }
  final QueryOp? asked = RegExp(r'\bberapa kali\b').hasMatch(s)
      ? QueryOp.count
      : RegExp(r'\b(?:kapan|terakhir (?:kali )?)\b').hasMatch(s)
      ? QueryOp.last
      : RegExp(r'\b(?:rata-rata|rata rata|rerata)\b').hasMatch(s)
      ? QueryOp.average
      : RegExp(r'\b(?:paling (?:mahal|besar)|termahal)\b').hasMatch(s) &&
            !s.contains('kategori')
      ? QueryOp.max
      : null;
  int? min, max;
  if (_above.firstMatch(s) case final m?) {
    min = _amount(m[2]!);
    s = s.replaceRange(m.start, m.end, ' ');
  }
  if (_below.firstMatch(s) case final m?) {
    max = _amount(m[2]!);
    s = s.replaceRange(m.start, m.end, ' ');
  }
  final search = RegExp(
    r'^\s*(?:cari|carikan|tampilkan|tunjukkan|lihat|daftar)\b',
  ).hasMatch(s);
  final op =
      asked ??
      (min != null || max != null || search
          ? QueryOp.list
          : RegExp(r'\b(?:berapa|total|habis|pengeluaran|pemasukan)\b')
                .hasMatch(s)
          ? QueryOp.sum
          : null);
  if (op == null) return null;
  // Punya jawaban sendiri yang lebih lengkap.
  if (op == QueryOp.sum && _elsewhere.hasMatch(s)) return null;

  final monthly = RegExp(r'\b(?:per|tiap|setiap) ?bulan\b').hasMatch(s);
  s = s.replaceAll(RegExp(r'\b(?:per|tiap|setiap) ?bulan\b'), ' ');
  if (range != null) {
    // Rentangnya sudah disebut.
  } else if ((agoRe.firstMatch(s) ?? _periodRe.firstMatch(s)) case final p?) {
    final (type, offset, name) = periodOf(
      p[0]!,
      now: at,
      monthStart: r.settings.monthStart,
    );
    range = periodRange(
      type,
      offset,
      at,
      monthStart: r.settings.monthStart,
      weekStart: r.settings.weekStart,
    );
    label = name;
    if (_since.hasMatch(s.substring(0, p.start))) {
      since = true;
      range = DateRange(range.start, dayOf(at));
      label = 'sejak $name';
    }
    s = s.replaceRange(p.start, p.end, ' ');
  }
  final income = RegExp(
    r'\b(?:pemasukan|pendapatan|penghasilan|gaji|diterima)\b',
  ).hasMatch(s);
  final expense = RegExp(r'\b(?:pengeluaran|habis|keluar|beli|belanja|bayar)\b')
      .hasMatch(s);
  final said = walletSaid(r, s);
  final rest = said.rest
      .replaceAll(_noise, ' ')
      .replaceAll(RegExp(r'[^\p{L}\p{N}#\s-]', unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  // Pertanyaan umum ("berapa pengeluaran bulan ini") punya jawaban sendiri.
  final bare = rest.isEmpty && said.id == null && min == null && max == null;
  if (bare &&
      !since &&
      (op == QueryOp.sum || op == QueryOp.list || op == QueryOp.count)) {
    return null;
  }
  final category = categoryNamed(r, rest);
  // Kategori per periode juga sudah dijawab, lengkap dengan perbandingannya.
  if (op == QueryOp.sum &&
      category != null &&
      said.id == null &&
      !monthly &&
      !since) {
    return null;
  }
  final q = NoteQuery(
    op,
    label: label,
    by: monthly && op == QueryOp.sum ? QueryGroup.month : QueryGroup.none,
    filter: TxnFilter(
      query: category == null ? rest : '',
      categoryId: category?.id,
      accountId: said.id,
      kind: income && !expense
          ? TxKind.income
          : expense || bare
          ? TxKind.expense
          : null,
      range: range,
      min: min,
      max: max,
    ),
  );
  // Kata yang tidak ada di catatan mana pun: mungkin bukan pertanyaan riwayat.
  if (rest.isNotEmpty &&
      category == null &&
      asked == null &&
      TxnFilter(query: rest).apply(r, r.txns).isEmpty) {
    return null;
  }
  return q;
}

/// Pertanyaan dari AI daring. Null bila tidak ada yang perlu dicari.
NoteQuery? queryFromAi(Repository r, Object? j) {
  if (j is! Map) return null;
  final op = QueryOp.values.asNameMap()['${j['op']}'];
  if (op == null) return null;
  DateTime? day(String k) => DateTime.tryParse('${j[k] ?? ''}');
  int? money(String k) => switch (j[k]) {
    final num n when n > 0 => n.round(),
    _ => null,
  };
  final kind = switch (j['kind']) {
    'expense' => TxKind.expense,
    'income' => TxKind.income,
    _ => null,
  };
  final from = day('from'), to = day('to');
  final wallet = '${j['wallet'] ?? ''}'.trim().toLowerCase();
  final name = '${j['category'] ?? ''}'.trim();
  final category = categoryNamed(r, name, kind: kind);
  final text = [
    '${j['text'] ?? ''}'.trim(),
    // Nama yang bukan kategori tetap dicari, supaya jawabannya tidak melebar.
    if (category == null) name,
  ].where((x) => x.isNotEmpty).join(' ');
  return NoteQuery(
    op,
    by: QueryGroup.values.asNameMap()['${j['group']}'] ?? QueryGroup.none,
    label: from == null && to == null
        ? 'sepanjang catatan'
        : '${from == null ? 'sampai' : '${ymd(from)} s/d'} ${to == null ? 'sekarang' : ymd(to)}',
    filter: TxnFilter(
      query: text,
      kind: kind,
      categoryId: category?.id,
      accountId: wallet.isEmpty
          ? null
          : r.accounts
                .where((a) => a.name.toLowerCase().contains(wallet))
                .firstOrNull
                ?.id,
      range: from == null && to == null
          ? null
          : DateRange(from ?? DateTime(1970), to ?? DateTime(2200)),
      min: money('min'),
      max: money('max'),
    ),
  );
}
