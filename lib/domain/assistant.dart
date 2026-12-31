/// Asisten keuangan: mencatat lewat chat dan menjawab pertanyaan tentang
/// pengeluaran. Bagian ini berjalan sepenuhnya di perangkat (tanpa internet);
/// mode AI daring ada di lib/platform/ai.dart dan memakai ringkasan dari sini.
library;

import 'invest.dart';
import 'invest_return.dart';
import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart';
import 'commands.dart';
import 'month.dart';
import 'quick_entry.dart';
import 'note_query.dart';
import 'spend_watch.dart';
import 'secrets.dart';
import 'spoken.dart' show dayAgo, markDays, spanCount, spanPattern, takeDay;

class AssistantReply {
  AssistantReply(
    this.text, {
    this.drafts = const [],
    this.suggestions = const [],
    this.action,
  });
  final String text;

  /// Perintah yang siap dijalankan (pengguna menekan Jalankan dulu).
  final AssistantAction? action;

  /// Transaksi yang siap dicatat (pengguna menekan Simpan dulu).
  final List<TxDraft> drafts;
  final List<String> suggestions;
}

/// Calon transaksi dari chat. [date] null = sekarang.
class TxDraft {
  TxDraft({
    required this.kind,
    required this.amount,
    this.categoryId,
    this.memo = '',
    this.date,
  });
  factory TxDraft.fromQuick(QuickParse p, {DateTime? date}) => TxDraft(
    kind: p.kind,
    amount: p.amount,
    categoryId: p.categoryId,
    memo: p.memo,
    date: date,
  );

  /// Calon catatan dari [text]. "Kemarin makan 20rb, bensin 50rb": harinya
  /// berlaku sampai disebut hari lain.
  static List<TxDraft> many(
    String text,
    List<Category> categories,
    DateTime now,
  ) {
    int? ago;
    return [
      for (final p in parseQuickMany(markDays(text, now), categories))
        () {
          final day = takeDay(p.memo);
          ago = day.ago ?? ago;
          return TxDraft.fromQuick(
            QuickParse(
              kind: p.kind,
              amount: p.amount,
              categoryId: p.categoryId,
              memo: day.rest,
            ),
            date: (ago ?? 0) == 0 ? null : dayAgo(now, ago!),
          );
        }(),
    ];
  }

  TxKind kind;
  int amount;
  String? categoryId;
  String memo;
  DateTime? date;
}

const assistantStarters = [
  'Insight bulan ini',
  'Pengeluaran minggu ini?',
  'Kategori terbesar bulan ini',
  'Sisa anggaran',
  'Tips hemat',
  'Kapan terakhir belanja?',
  'makan siang 25rb, parkir 2rb',
];

final _questionRe = RegExp(
  r'\?|^(berapa|apa|apakah|kapan|mana|gimana|bagaimana|kenapa|mengapa|tolong|coba|bisa|tunjukkan|lihat|cek)\b|'
  r'\b(insight|ringkas|ringkasan|rangkum|laporan|analisis|analisa|evaluasi|review|tips|saran|hemat|saldo|anggaran|budget|terbesar|paling|total|rata)\b',
  caseSensitive: false,
);

/// Nominal yang jelas uang ("25rb", "25.000"), bukan tahun atau jumlah hari.
final _moneyRe = RegExp(
  r'\d\s*(rb|ribu|k|jt|juta)\b|\d\.\d{3}\b',
  caseSensitive: false,
);
final _asksRe = RegExp(
  r'\?|^(berapa|apa|apakah|kapan|mana|gimana|bagaimana|kenapa|mengapa|tolong|coba|bisa|tunjukkan|lihat|cek|insight|ringkas|ringkasan|rangkum|laporan|analisis|analisa|evaluasi|tips|saran)\b|'
  r'\b(saldo|anggaran|budget)\b',
  caseSensitive: false,
);

bool _has(String s, List<String> words) =>
    words.any((w) => RegExp('\\b$w', caseSensitive: false).hasMatch(s));

const _monthRe =
    'januari|jan|februari|feb|maret|mar|april|apr|mei|juni|jun|juli|jul|agustus|'
    'agu|agt|september|sept|sep|oktober|okt|november|nov|desember|des';
const _monthKeys = [
  'jan', 'feb', 'mar', 'apr', 'mei', 'jun', //
  'jul', 'agu', 'sep', 'okt', 'nov', 'des',
];

/// "november 2025" atau "tahun 2025": angkanya tahun, bukan nominal.
final _yearRe = RegExp('\\b(?:tahun|$_monthRe) 20\\d\\d\\b');

/// Periode yang disebut di pesan; bawaan bulan berjalan. Nama bulan tanpa
/// tahun berarti yang terakhir sudah dimulai.
(PeriodType, int, String) periodOf(
  String msg, {
  DateTime? now,
  int monthStart = 1,
}) {
  final s = msg.toLowerCase();
  final today = now ?? DateTime.now();
  final year = RegExp(r'\b20\d\d\b').firstMatch(s)?[0];
  final name = RegExp('\\b($_monthRe)\\b').firstMatch(s)?[1];
  if (name != null) {
    final key = name == 'agt' ? 'agu' : name.substring(0, 3);
    final month = _monthKeys.indexOf(key) + 1;
    final cur = periodRange(
      PeriodType.month,
      0,
      today,
      monthStart: monthStart,
    ).start;
    final y = year != null
        ? int.parse(year)
        : RegExp('tahun (lalu|kemarin)').hasMatch(s)
        ? today.year - 1
        : month > cur.month
        ? cur.year - 1
        : cur.year;
    return (
      PeriodType.month,
      (y - cur.year) * 12 + month - cur.month,
      '${bulanPanjang[month - 1]} $y',
    );
  }
  if (year != null) {
    return (PeriodType.year, int.parse(year) - today.year, 'tahun $year');
  }
  if (agoRe.firstMatch(s) case final m?) {
    final n = spanCount(m[1]);
    final type = switch (m[2]) {
      'hari' => PeriodType.day,
      'minggu' || 'pekan' => PeriodType.week,
      'bulan' => PeriodType.month,
      _ => PeriodType.year,
    };
    if (n > 1 || type == PeriodType.day) {
      return (type, -n, n == 1 ? 'kemarin' : '$n ${m[2]} lalu');
    }
  }
  // "bulan/minggu/tahun kemarin" = periode lalu, jadi dicek sebelum "kemarin".
  bool last(String unit) => RegExp('$unit (lalu|kemarin)').hasMatch(s);
  if (last('(minggu|pekan)')) return (PeriodType.week, -1, 'minggu lalu');
  if (last('bulan')) return (PeriodType.month, -1, 'bulan lalu');
  if (last('tahun')) return (PeriodType.year, -1, 'tahun lalu');
  if (s.contains('kemarin')) return (PeriodType.day, -1, 'kemarin');
  if (s.contains('hari ini')) return (PeriodType.day, 0, 'hari ini');
  if (s.contains('minggu') || s.contains('pekan')) {
    return (PeriodType.week, 0, 'minggu ini');
  }
  if (s.contains('tahun')) return (PeriodType.year, 0, 'tahun ini');
  return (PeriodType.month, 0, 'bulan ini');
}

/// "3 bulan lalu": satu hari, minggu, bulan, atau tahun itu saja.
final agoRe = RegExp('$spanPattern(?: yang)? lalu\\b');

/// "3 bulan terakhir": rentang sampai hari ini.
final lastSpanRe = RegExp('$spanPattern(?: yang)? terakhir\\b');

/// Rentang dari [lastSpanRe]. Bulan dan tahun dihitung per bulan keuangan
/// termasuk bulan ini, kecuali "sebulan terakhir" yang berarti 30 hari.
DateRange lastSpan(RegExpMatch m, DateTime now, {int monthStart = 1}) {
  final n = spanCount(m[1]).clamp(1, 366);
  final today = dayOf(now);
  DateRange days(int d) =>
      DateRange(DateTime(today.year, today.month, today.day - d + 1), today);
  DateRange months(int k) => DateRange(
    periodRange(PeriodType.month, 1 - k, now, monthStart: monthStart).start,
    today,
  );
  return switch (m[2]) {
    'hari' => days(n),
    'minggu' || 'pekan' => days(7 * n),
    'bulan' => n == 1 ? days(30) : months(n),
    _ => months(12 * n),
  };
}

String _pct(double v) => '${(v * 100).abs().round()}%';

class Assistant {
  Assistant(this.r, {DateTime? now}) : now = now ?? DateTime.now();
  final Repository r;
  final DateTime now;

  Money get m => Money(r.settings);
  Settings get s => r.settings;

  DateRange range(PeriodType t, int offset) => periodRange(
    t,
    offset,
    now,
    monthStart: s.monthStart,
    weekStart: s.weekStart,
  );

  /// Pencarian biner di catatan yang sudah urut, bukan menyisir semuanya:
  /// ringkasan bot memanggil ini belasan kali tiap sinkron.
  Iterable<Txn> inRange(DateRange d) => shownBetween(r, d.start, d.end);

  /// Catatan periode [d] sampai hari ini, tanpa yang bertanggal nanti.
  List<Txn> _soFar(DateRange d) => [
    for (final t in inRange(d))
      if (!dayOf(t.occurredAt).isAfter(dayOf(now))) t,
  ];

  String catName(String? id) => r.category(id)?.name ?? 'Tanpa kategori';

  /// Total per kategori utama (subkategori digabung ke induknya).
  Map<String?, int> perRoot(Iterable<Txn> txns, TxKind k) =>
      rollUp(byCategory(txns, k), r.parentMap);

  List<MapEntry<String?, int>> topCats(Iterable<Txn> txns, [int n = 3]) =>
      (perRoot(txns, TxKind.expense).entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value)))
          .take(n)
          .toList();

  /// Kategori pengeluaran yang namanya disebut di pesan (paling panjang dulu).
  Category? mentionedCategory(String msg) {
    final s = msg.toLowerCase();
    final cs = r.categoriesOf(TxKind.expense).toList()
      ..sort((a, b) => b.name.length.compareTo(a.name.length));
    for (final c in cs) {
      final n = c.name.toLowerCase();
      if (n.length > 2 && RegExp('\\b${RegExp.escape(n)}').hasMatch(s)) {
        return c;
      }
    }
    return null;
  }

  // -------------------------------------------------------------- jawaban

  AssistantReply answer(String msg) {
    final text = msg.trim();
    if (text.isEmpty) return help();
    if (parseCommand(r, text, now: now) case final c?) {
      return AssistantReply(c.text, action: c.action);
    }
    // "Pengeluaran 3 bulan lalu": angkanya waktu, bukan nominal.
    final low = text.toLowerCase();
    final onlySpan =
        (agoRe.hasMatch(low) || lastSpanRe.hasMatch(low)) &&
        !RegExp(r'\d')
            .hasMatch(low.replaceAll(agoRe, '').replaceAll(lastSpanRe, ''));
    final drafts = onlySpan
        ? const <TxDraft>[]
        : TxDraft.many(text, r.categories, now);
    if (parseQuery(r, text, now: now) case final q?
        when drafts.isEmpty ||
            q.filter.min != null ||
            q.filter.max != null ||
            _asksRe.hasMatch(text)) {
      return AssistantReply(runQuery(r, q, m.call, now: now));
    }
    // "makan paket hemat 25rb" itu catatan walau ada kata "hemat".
    // "pengeluaran november 2025" bertanya, bukan mencatat Rp2.025.
    final onlyYear =
        _yearRe.hasMatch(text.toLowerCase()) &&
        !RegExp(r'\d').hasMatch(text.toLowerCase().replaceAll(_yearRe, ''));
    if (drafts.isNotEmpty &&
        !onlyYear &&
        (!_questionRe.hasMatch(text) ||
            _moneyRe.hasMatch(text) && !_asksRe.hasMatch(text))) {
      return AssistantReply(
        drafts.length == 1
            ? 'Siap dicatat. Periksa dulu, lalu tekan Simpan.'
            : '${drafts.length} catatan siap disimpan. Periksa dulu, lalu tekan Simpan semua.',
        drafts: drafts,
      );
    }
    final l = text.toLowerCase();
    if (_has(l, [
      'insight',
      'ringkas',
      'rangkum',
      'laporan',
      'analis',
      'evaluasi',
      'review',
    ])) {
      return AssistantReply(
        monthlyInsights().map((e) => '• $e').join('\n'),
        suggestions: const ['Tips hemat', 'Kategori terbesar bulan ini'],
      );
    }
    if (_has(l, ['peringatan', 'terlalu', 'kemahalan', 'berlebihan'])) {
      final high = watchWarnings(r, now);
      return AssistantReply(
        high.isEmpty
            ? 'Belum ada belanja yang terlalu tinggi bulan ini.'
            : [
                for (final x in high)
                  '• ${x.title}. ${x.why(m.call)} ${x.tip(m.call)}',
              ].join('\n'),
        suggestions: const ['Tips hemat', 'Sisa anggaran'],
      );
    }
    if (_has(l, ['tips', 'saran', 'hemat'])) {
      return AssistantReply(
        tips().map((e) => '• $e').join('\n'),
        suggestions: const ['Sisa anggaran', 'Insight bulan ini'],
      );
    }
    if (_has(l, ['portofolio', 'investasi', 'investasiku']) &&
        !_has(l, ['pengeluaran', 'pemasukan', 'keluar', 'masuk'])) {
      return investments();
    }
    if (_has(l, ['saldo', 'uangku', 'uang saya', 'kekayaan'])) {
      return balances();
    }
    if (_has(l, ['anggaran', 'budget', 'sisa'])) return budgets();
    var (pt, off, label) = periodOf(l, now: now, monthStart: s.monthStart);
    var d = range(pt, off);
    if (lastSpanRe.firstMatch(l) case final p?) {
      d = lastSpan(p, now, monthStart: s.monthStart);
      label = p[0]!.trim();
    }
    if (_has(l, ['terbesar', 'paling', 'boros', 'kategori'])) {
      final tops = topCats(inRange(d), 5);
      if (tops.isEmpty) return AssistantReply('Belum ada pengeluaran $label.');
      final total = sumKind(inRange(d), TxKind.expense);
      return AssistantReply(
        'Pengeluaran terbesar $label:\n${[for (final e in tops) '• ${catName(e.key)}: ${m(e.value)} (${_pct(total == 0 ? 0 : e.value / total)})'].join('\n')}',
      );
    }
    if (_has(l, ['pemasukan', 'pendapatan', 'penghasilan', 'masuk', 'gaji'])) {
      final inc = sumKind(inRange(d), TxKind.income);
      if (!_has(l, ['pengeluaran', 'keluar'])) {
        return AssistantReply('Pemasukan $label: ${m(inc)}.');
      }
      final out = sumKind(inRange(d), TxKind.expense);
      return AssistantReply(
        'Pemasukan $label: ${m(inc)}. Pengeluaran: ${m(out)}. '
        '${inc >= out ? 'Sisa' : 'Kurang'} ${m((inc - out).abs())}.',
      );
    }
    if (_has(l, [
      'pengeluaran',
      'belanja',
      'habis',
      'keluar',
      'jajan',
      'spend',
      'total',
      'berapa',
    ])) {
      final cat = mentionedCategory(l);
      final txns = inRange(d);
      if (cat != null) {
        // Subkategori yang disebut ("parkir") dijawab untuk itu saja, bukan
        // seluruh kategori utamanya.
        bool mine(String? id) => id == cat.id || r.parentMap[id] == cat.id;
        var v = 0, n = 0;
        for (final t in txns) {
          if (t.kind != TxKind.expense || !t.personal) continue;
          final hit = t.parts.where((p) => mine(p.$1));
          if (hit.isEmpty) continue;
          n++;
          v += hit.fold(0, (a, p) => a + p.$2);
        }
        return AssistantReply(
          'Pengeluaran ${cat.name} $label: ${m(v)} dari $n catatan.',
        );
      }
      final v = sumKind(txns, TxKind.expense);
      final before = range(pt, off - 1);
      // Periode yang masih berjalan dibandingkan sampai hari yang sama.
      final running = d.contains(now);
      // Catatan bertanggal besok dan seterusnya belum ikut dibandingkan.
      final done = running ? sumKind(_soFar(d), TxKind.expense) : v;
      final cut = running
          ? DateRange(
              before.start,
              DateTime(
                before.start.year,
                before.start.month,
                before.start.day + daysBetween(d.start, now),
              ),
            )
          : before;
      final prev = sumKind(
        inRange(before).where((t) => cut.contains(t.occurredAt)),
        TxKind.expense,
      );
      final cmp = prev == 0
          ? ''
          : '${done == v ? '' : ' Sampai hari ini ${m(done)}.'}'
                ' Periode sebelumnya${running ? ' di hari yang sama' : ''} ${m(prev)} (${done >= prev ? 'naik' : 'turun'} ${_pct((done - prev) / prev)}).';
      return AssistantReply('Pengeluaran $label: ${m(v)}.$cmp');
    }
    return help();
  }

  AssistantReply help() => AssistantReply(
    'Aku bisa mencatat dan menjawab soal keuanganmu. Contoh:\n'
    '• "makan siang 25rb, parkir 2rb" untuk mencatat\n'
    '• "pengeluaran kopi bulan ini?" atau "berapa kali beli kopi tahun ini?"\n'
    '• "buat anggaran makan 1,5 juta" atau "pindahkan semua Gojek ke Transportasi"\n'
    '• "insight bulan ini" atau "tips hemat"',
    suggestions: assistantStarters,
  );

  AssistantReply investments() {
    final list = r.investments;
    final s = portfolio(list, now);
    if (!s.held) {
      return AssistantReply(
        'Belum ada investasi yang kamu miliki. Catat di Dompet, bagian Investasi.',
      );
    }
    final year = yearlyReturn(investFlows(list, until: now), s.value, now);
    final top = [for (final i in list) (i, investStat(i, now))]
      ..removeWhere((x) => !x.$2.held)
      ..sort((a, b) => b.$2.value.compareTo(a.$2.value));
    return AssistantReply(
      [
        'Nilai investasimu ${m(s.value)} dari modal ${m(s.cost)}, '
            '${s.gain < 0 ? 'rugi' : 'untung'} ${m(s.gain.abs())} (${fmtPercent(s.gainRatio.abs())}).',
        if (year != null) 'Hasil per tahun ${fmtPercent(year)}.',
        for (final (i, x) in top.take(5))
          '• ${i.name}: ${m(x.value)} (${x.gain < 0 ? '−' : '+'}${fmtPercent(x.gainRatio.abs())})',
      ].join('\n'),
    );
  }

  AssistantReply balances() {
    final list = [for (final a in r.accounts) (a, r.balanceToday(a))]
      ..sort((a, b) => b.$2.compareTo(a.$2));
    final total = list.fold(0, (s, e) => s + e.$2);
    return AssistantReply(
      'Total saldo semua dompet: ${m(total)}.\n${[for (final e in list.take(6)) '• ${e.$1.name}: ${m(e.$2)}'].join('\n')}',
    );
  }

  AssistantReply budgets() {
    if (r.budgets.isEmpty) {
      return AssistantReply(
        'Belum ada anggaran. Buat di tab Rencana supaya aku bisa memantau sisanya.',
      );
    }
    final lines = <String>[];
    for (final b in r.budgets) {
      final u = r.usageOf(b, now);
      final cap = u.cap(b.limit);
      final left = cap - u.spent;
      lines.add(
        left >= 0
            ? '• ${b.name}: sisa ${m(left)} dari ${m(cap)} (${_pct(u.ratio(b.limit))} terpakai)'
            : '• ${b.name}: lewat ${m(-left)} dari batas ${m(cap)}',
      );
    }
    return AssistantReply('Anggaranmu:\n${lines.join('\n')}');
  }

  // -------------------------------------------------------------- insight

  /// Insight bulanan dalam kalimat pendek.
  List<String> monthlyInsights() {
    final cur = range(PeriodType.month, 0);
    final prev = range(PeriodType.month, -1);
    final ins = currentMonthInsight(r, now);
    final txns = _soFar(cur);
    final spent = ins.spentToDate;
    final out = <String>[];
    if (ins.spent == 0 && ins.income == 0) {
      return ['Belum ada catatan bulan ini. Coba ketik "makan siang 25rb".'];
    }
    final ch = ins.changePct;
    out.add(
      'Bulan ini kamu belanja ${m(spent)}'
      '${ch == null ? '.' : ', ${ch >= 0 ? 'naik' : 'turun'} ${_pct(ch)} dibanding bulan lalu di tanggal yang sama.'}',
    );
    final income = sumKind(txns, TxKind.income);
    if (income > 0) {
      final rate = (income - spent) / income;
      out.add(
        rate >= 0
            ? 'Pemasukan ${m(income)}, tersisa ${m(income - spent)} (${_pct(rate)} ditabung).'
            : 'Pengeluaran sudah melebihi pemasukan ${m(income)} sebesar ${m(spent - income)}.',
      );
    }
    final tops = topCats(txns);
    if (tops.isNotEmpty && spent > 0) {
      out.add(
        'Terbesar: ${tops.map((e) => '${catName(e.key)} ${_pct(e.value / spent)}').join(', ')}.',
      );
    }
    // Kategori yang paling melonjak dibanding bulan lalu (pada titik yang sama).
    final elapsed = daysBetween(cur.start, now);
    // Tanggal 31 dibandingkan dengan seluruh bulan lalu yang lebih pendek,
    // tidak sampai masuk ke bulan ini.
    final same = DateTime(
      prev.start.year,
      prev.start.month,
      prev.start.day + elapsed,
    );
    final prevCut = DateRange(
      prev.start,
      same.isAfter(prev.end) ? prev.end : same,
    );
    final before = perRoot(inRange(prevCut), TxKind.expense);
    final nowCats = perRoot(txns, TxKind.expense);
    MapEntry<String?, int>? jump;
    for (final e in nowCats.entries) {
      final d = e.value - (before[e.key] ?? 0);
      if (d > 0 && (jump == null || d > jump.value)) jump = MapEntry(e.key, d);
    }
    if (jump != null && jump.value >= spent * .1 && before.isNotEmpty) {
      out.add(
        '${catName(jump.key)} naik paling banyak: +${m(jump.value)} dari bulan lalu.',
      );
    }
    final biggest = txns
        .where((t) => t.kind == TxKind.expense && t.personal && !t.deleted)
        .fold<Txn?>(null, (a, t) => a == null || t.amount > a.amount ? t : a);
    if (biggest != null) {
      out.add(
        'Transaksi terbesar: ${biggest.memo.isEmpty || secretKind(biggest.memo) != null ? catName(biggest.categoryId) : biggest.memo} ${m(biggest.amount)} (${fdate(biggest.occurredAt)}).',
      );
    }
    final spentDays = {
      for (final t in txns)
        if (t.kind == TxKind.expense && t.personal) ymd(t.occurredAt),
    };
    // Hari sebelum catatan pertama belum tentu tanpa belanja.
    final first = shownTxns(r).lastOrNull?.occurredAt;
    final skipped = first == null || !dayOf(first).isAfter(cur.start)
        ? 0
        : DateRange(cur.start, dayOf(first)).days.length - 1;
    final free = elapsed + 1 - skipped - spentDays.length;
    if (free > 0) out.add('$free hari tanpa belanja bulan ini. Mantap!');
    out.add(
      'Rata-rata ${m(ins.dailyAvg)}/hari; kalau begini terus, akhir bulan sekitar ${m(ins.projected)}.',
    );
    if (ins.safePerDay > 0) {
      out.add(
        'Aman dibelanjakan sekitar ${m(ins.safePerDay)}/hari sampai akhir bulan.',
      );
    }
    return out;
  }

  List<String> tips() {
    final txns = _soFar(range(PeriodType.month, 0));
    final ins = currentMonthInsight(r, now);
    final spent = ins.spentToDate;
    final out = <String>[];
    final tops = topCats(txns, 1);
    if (tops.isNotEmpty && spent > 0 && tops.first.value / spent > .3) {
      final c = tops.first;
      out.add(
        '${catName(c.key)} memakan ${_pct(c.value / spent)} pengeluaran. Pasang anggaran khusus untuknya di tab Rencana.',
      );
    }
    if (ins.income > 0 && ins.projected > ins.income) {
      out.add(
        'Dengan laju sekarang, belanja bulan ini (${m(ins.projected)}) bisa melebihi pemasukan. Coba tahan belanja hingga ${m(ins.safePerDay)}/hari.',
      );
    }
    for (final x in watchWarnings(r, now).take(3)) {
      out.add('${x.title}. ${x.why(m.call)} ${x.tip(m.call)}');
    }
    final small = txns.where(
      (t) => t.kind == TxKind.expense && t.personal && t.amount <= 30000,
    );
    final smallSum = small.fold(0, (s, t) => s + t.amount);
    if (small.length >= 8) {
      out.add(
        'Ada ${small.length} jajan kecil (≤ ${m(30000)}) senilai ${m(smallSum)}. Kecil-kecil, tapi kalau dikurangi separuh bisa hemat ${m(smallSum ~/ 2)}.',
      );
    }
    final subs = r.recurring.where(
      (x) => !x.deleted && x.active && x.kind == TxKind.expense,
    );
    final subCost = subs.fold(0, (s, x) => s + monthlyCost(x));
    if (subCost > 0) {
      out.add(
        'Tagihan rutin ${m(subCost)}/bulan dari ${subs.length} langganan. Cek apakah semuanya masih dipakai.',
      );
    }
    if (r.goals.isEmpty) {
      out.add(
        'Buat target tabungan (dana darurat 3-6 kali pengeluaran bulanan) di tab Rencana.',
      );
    }
    if (out.isEmpty) {
      out.add('Keuanganmu bulan ini terlihat sehat. Pertahankan!');
    }
    return out;
  }

  // -------------------------------------------------------------- untuk AI

  /// Ringkasan data untuk model AI daring: total, kategori, anggaran, dan
  /// saldo. Catatannya sendiri tidak ikut: bila perlu, AI meminta pencarian
  /// yang dijalankan di perangkat (lihat note_query.dart).
  String summaryForAi() {
    final b = StringBuffer();
    final cur = range(PeriodType.month, 0);
    final prev = range(PeriodType.month, -1);
    b.writeln('Tanggal hari ini: ${ymd(now)}. Mata uang: ${s.currencySymbol}.');
    for (final (label, d) in [('Bulan ini', cur), ('Bulan lalu', prev)]) {
      final t = inRange(d);
      b.writeln(
        '$label (${ymd(d.start)} s/d ${ymd(d.end)}): pengeluaran ${sumKind(t, TxKind.expense)}, pemasukan ${sumKind(t, TxKind.income)}.',
      );
      final cats = topCats(t, 12);
      if (cats.isNotEmpty) {
        b.writeln(
          '  Per kategori: ${cats.map((e) => '${catName(e.key)}=${e.value}').join('; ')}',
        );
      }
    }
    b.writeln('Insight: ${monthlyInsights().join(' ')}');
    if (r.budgets.isNotEmpty) b.writeln(budgets().text);
    b.writeln(balances().text);
    final first = r.txns.lastOrNull;
    if (first != null) {
      b.writeln(
        'Ada ${r.txns.length} catatan sejak ${ymd(first.occurredAt)}. '
        'Dompet: ${r.accounts.map((a) => a.name).join(', ')}.',
      );
    }
    return b.toString();
  }
}
