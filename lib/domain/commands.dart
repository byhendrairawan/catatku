/// Perintah lewat asisten: membuat anggaran, target, tagihan, dan aturan, atau
/// merapikan banyak catatan sekaligus. Tidak ada yang berubah sebelum disetujui,
/// dan semuanya bisa dibatalkan.
library;

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'assistant.dart';
import 'auto_rule.dart';
import 'calc.dart';
import 'category_find.dart';
import 'quick_entry.dart';
import 'spoken.dart';

typedef Undo = Future<void> Function();

class AssistantAction {
  AssistantAction(this.title, this.run, {this.details = const []});

  /// Yang akan terjadi, mis. "Anggaran Makanan Rp1.500.000 per bulan".
  final String title;
  final List<String> details;

  /// Menjalankannya. Hasilnya cara membatalkan.
  final Future<Undo> Function() run;
}

/// Jawaban untuk sebuah perintah: yang siap dijalankan, atau alasan kenapa
/// belum bisa.
class CommandReply {
  CommandReply(this.text, [this.action]);
  final String text;
  final AssistantAction? action;
}

const _confirm = 'Aku siapkan. Periksa dulu, lalu tekan Jalankan.';

Future<Undo> _create(Repository r, Entity e) async {
  await r.upsert(e);
  return () async => r.upsert(r.live(e)..deleted = true);
}

/// Anggaran [category] (null = semua pengeluaran). Yang sudah ada diubah, bukan
/// dibuat dua kali.
CommandReply budgetCommand(
  Repository r,
  Category? category,
  int amount, {
  Cycle cycle = Cycle.month,
  int change = 0,
}) {
  final money = Money(r.settings);
  if (amount <= 0) {
    return CommandReply(
      'Sebutkan jumlahnya, mis. "buat anggaran makan 1,5 juta".',
    );
  }
  if (category?.kind == TxKind.income) {
    return CommandReply('${category!.name} itu pemasukan, bukan pengeluaran.');
  }
  final per = cycle == Cycle.week ? 'minggu' : 'bulan';
  final old = r.budgets
      .where(
        (b) =>
            b.cycle == cycle &&
            b.bookId == null &&
            (category == null
                ? b.items.isEmpty
                : b.items.length == 1 &&
                      b.items.single.categoryId == category.id),
      )
      .firstOrNull;
  // "Naikkan anggaran makan 200 ribu": ditambahkan ke batas yang sudah ada.
  if (old != null && change != 0) {
    amount = old.limit + amount * change;
    if (amount <= 0) {
      return CommandReply('Batas ${old.name} sekarang ${money(old.limit)}.');
    }
  }
  final name = category?.name ?? 'Semua pengeluaran';
  if (old == null && change < 0) {
    return CommandReply('Belum ada anggaran $name per $per.');
  }
  final now = DateTime.now();
  final fresh = Budget(
    id: newId(),
    name: name,
    cycle: cycle,
    limit: amount,
    items: [if (category != null) BudgetItem(category.id, amount)],
  );
  final spent = r.usageOf(old ?? fresh, now).spent;
  return CommandReply(
    _confirm,
    AssistantAction(
      old == null
          ? 'Anggaran baru: $name ${money(amount)} per $per'
          : 'Ubah anggaran ${old.name}: ${money(old.limit)} jadi ${money(amount)} per $per',
      () async {
        if (old == null) return _create(r, fresh);
        final b = r.live(old);
        final limit = b.limit;
        final items = [
          for (final i in b.items) BudgetItem(i.categoryId, i.limit),
        ];
        b
          ..limit = amount
          ..items = [if (category != null) BudgetItem(category.id, amount)];
        await r.upsert(b);
        return () async {
          final x = r.live(old);
          // Sudah diubah lagi sejak itu: biarkan.
          if (x.deleted || x.limit != amount) return;
          await r.upsert(
            x
              ..limit = limit
              ..items = items,
          );
        };
      },
      details: ['Terpakai $per ini ${money(spent)}'],
    ),
  );
}

/// Memindahkan catatan yang berisi [text] ke [category], atau menambahi [tag].
CommandReply notesCommand(
  Repository r,
  String text, {
  Category? category,
  String tag = '',
  DateRange? range,
  String label = '',
}) {
  final money = Money(r.settings);
  final match = rulePhrases(text).join(', ');
  final clean = cleanTag(tag);
  if (match.isEmpty || category == null && clean.isEmpty) {
    return CommandReply(
      'Sebutkan catatan dan tujuannya, mis. "pindahkan semua Gojek ke '
      'Transportasi".',
    );
  }
  final rule = AutoRule(
    id: '',
    match: match,
    kind: category?.kind ?? TxKind.expense,
    categoryId: category?.id,
    tag: clean,
  );
  var list = ruleTargets(r, rule);
  // "Pindahkan semua Kopi ke Jajan": yang disebut nama kategori.
  final from = categoryNamed(r, text, kind: rule.kind);
  if (from != null && from.id != category?.id) {
    final ids = {for (final t in list) t.id};
    list = [
      ...list,
      for (final t in r.allTxns)
        if (t.categoryId == from.id && !ids.contains(t.id) && plainNote(t)) t,
    ];
  }
  if (range != null) {
    list = [
      for (final t in list)
        if (range.contains(t.occurredAt)) t,
    ];
  }
  final goal = category == null ? 'diberi tag #$clean' : 'ke ${category.name}';
  final when = label.isEmpty ? '' : ' $label';
  if (list.isEmpty) {
    return CommandReply(
      'Tidak ada catatan "$text"$when yang perlu dipindah. Mungkin sudah '
      'benar semua, atau katanya tertulis lain.',
    );
  }
  final ids = [for (final t in list) t.id];
  final total = list.fold(0, (a, t) => a + t.amount);
  return CommandReply(
    _confirm,
    AssistantAction(
      '${list.length} catatan "$text"$when $goal',
      () => applyRule(r, rule, [
        for (final id in ids)
          if (r.txn(id) case final t? when !t.deleted) t,
      ]),
      details: [
        'Total ${money(total)}',
        for (final t in list.take(4))
          '${fshort(t.occurredAt)} · ${t.memo.isEmpty ? r.catLabel(t.categoryId) : clipText(t.memo, 40)} · ${money(t.amount)}',
        if (list.length > 4) 'dan ${list.length - 4} lainnya',
      ],
    ),
  );
}

CommandReply ruleCommand(Repository r, String text, Category? category) {
  final match = rulePhrases(text).join(', ');
  if (match.isEmpty || category == null) {
    return CommandReply(
      'Kategorinya belum kukenali. Coba "setiap Gojek masuk Transportasi".',
    );
  }
  final x = AutoRule(
    id: newId(),
    match: match,
    kind: category.kind,
    categoryId: category.id,
  );
  return CommandReply(
    _confirm,
    AssistantAction(
      'Aturan baru: "$match" selalu masuk ${category.name}',
      () => _create(r, x),
      details: const ['Berlaku untuk catatan berikutnya'],
    ),
  );
}

CommandReply goalCommand(Repository r, String name, int amount) {
  if (name.trim().isEmpty || amount <= 0) {
    return CommandReply('Coba "buat target liburan 5 juta".');
  }
  final title = _title(name);
  final g = Goal(
    id: newId(),
    name: title,
    target: amount,
    sort: r.goals.length,
  );
  return CommandReply(
    _confirm,
    AssistantAction(
      'Target baru: $title ${Money(r.settings)(amount)}',
      () => _create(r, g),
    ),
  );
}

/// Yang bernama [name] di [list]: sama persis, atau satu-satunya yang memuatnya.
T? _named<T>(Iterable<T> list, String name, String Function(T) of) {
  final q = name.trim().toLowerCase();
  if (q.isEmpty) return null;
  final same = list.where((x) => of(x).toLowerCase() == q);
  if (same.isNotEmpty) return same.first;
  final near = list.where((x) => of(x).toLowerCase().contains(q));
  return near.length == 1 ? near.first : null;
}

/// Mengubah target atau tagihan yang sudah ada, supaya "ubah target liburan
/// jadi 10 juta" tidak membuat target kedua. [change]: 1 menambah, -1
/// mengurangi, 0 mengganti.
CommandReply editCommand(
  Repository r,
  String name,
  int amount, {
  required bool bill,
  int change = 0,
}) {
  final money = Money(r.settings);
  final what = bill ? 'tagihan' : 'target';
  if (name.trim().isEmpty || amount <= 0) {
    return CommandReply(
      'Sebutkan nama dan jumlahnya, mis. "ubah $what '
      '${bill ? 'internet jadi 400 ribu' : 'liburan jadi 10 juta'}".',
    );
  }
  final Entity? e = bill
      ? _named<RecurringRule>(
          r.recurring.where((x) => x.kind == TxKind.expense),
          name,
          (x) => x.memo,
        )
      : _named<Goal>(r.goals, name, (x) => x.name);
  if (e == null) {
    return CommandReply('${_title(what)} "$name" belum ada.');
  }
  int valueOf(Entity x) =>
      bill ? (x as RecurringRule).amount : (x as Goal).target;
  Future<void> put(int v) {
    final x = r.live(e);
    bill ? (x as RecurringRule).amount = v : (x as Goal).target = v;
    return r.upsert(x);
  }

  final old = valueOf(e);
  final next = change == 0 ? amount : old + amount * change;
  final title = bill ? (e as RecurringRule).memo : (e as Goal).name;
  if (next <= 0) {
    return CommandReply('${_title(what)} $title sekarang ${money(old)}.');
  }
  return CommandReply(
    _confirm,
    AssistantAction(
      'Ubah $what $title: ${money(old)} jadi ${money(next)}',
      () async {
        await put(next);
        return () async {
          final x = r.live(e);
          // Sudah diubah lagi sejak itu: biarkan.
          if (!x.deleted && valueOf(x) == next) await put(old);
        };
      },
    ),
  );
}

CommandReply billCommand(
  Repository r,
  String name,
  int amount,
  int day, {
  Category? category,
  DateTime? now,
}) {
  if (name.trim().isEmpty || amount <= 0 || day < 1 || day > 31) {
    return CommandReply(
      'Coba "buat tagihan internet 350 ribu tiap tanggal 5".',
    );
  }
  final at = dayOf(now ?? DateTime.now());
  DateTime on(int month) {
    final last = DateTime(at.year, month + 1, 0).day;
    return DateTime(at.year, month, day > last ? last : day);
  }

  // Yang jatuh hari ini belum tentu sudah dibayar: mulai dari yang berikutnya
  // supaya tidak langsung tercatat dan mengubah saldo.
  final next = on(at.month).isAfter(at) ? on(at.month) : on(at.month + 1);
  final cat =
      category ??
      categoryLike(r, name, kind: TxKind.expense) ??
      r.fallbackCategory(TxKind.expense);
  final x = RecurringRule(
    id: newId(),
    bookId: r.defaultBookId,
    amount: amount,
    categoryId: cat?.id,
    accountId: r.mainAccount?.id,
    nextDate: next,
    anchorDay: day,
    memo: _title(name),
  );
  return CommandReply(
    _confirm,
    AssistantAction(
      'Tagihan baru: ${x.memo} ${Money(r.settings)(amount)} tiap tanggal $day',
      () => _create(r, x),
      details: [
        'Mulai ${fdate(next)}, dicatat otomatis',
        [
          cat?.name ?? 'Tanpa kategori',
          if (r.mainAccount case final a?) a.name,
        ].join(' · '),
      ],
    ),
  );
}

String _title(String s) {
  final t = s.trim();
  return t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);
}

// ------------------------------------------------------- membaca kalimatnya

const _make =
    r'(?:tolong\s+)?(?:buat(?:kan)?|bikin(?:kan)?|tambah(?:kan)?|'
    r'pasang|set|atur|ubah|ganti|naikkan|turunkan)';
final _budget = RegExp('^$_make\\s+(?:anggaran|budget)\\b(.*)\$');
final _edit = RegExp(
  r'^(?:tolong\s+)?(ubah|ganti|naikkan|turunkan)\s+'
  r'(target|tagihan|langganan)\b(.*)$',
);
final _onDay = RegExp(
  r'\b(?:tiap|setiap|per)\s+(?:bulan\s+)?(?:tanggal|tgl)\b',
);
final _goal = RegExp('^$_make\\s+target\\b(.*)\$');
final _bill = RegExp(
  '^$_make\\s+(?:tagihan|langganan)\\b(.*?)'
  r'\s+(?:tiap|setiap|per)\s+(?:bulan\s+)?(?:tanggal|tgl)\s+(\d{1,2})\b(.*)$',
);
final _move = RegExp(
  r'^(?:tolong\s+)?(?:pindah(?:kan)?|masuk(?:kan|in)?|ubah|ganti)\s+'
  r'(?:semua\s+)?(?:catatan\s+|transaksi\s+)?(.+?)\s+'
  r'(?:ke|jadi|menjadi)\s+(?:kategori\s+)?(.+)$',
);
final _tag = RegExp(
  r'^(?:tolong\s+)?(?:tandai|tag|beri tag|kasih tag)\s+(?:semua\s+)?'
  r'(?:catatan\s+|transaksi\s+)?(.+?)\s+'
  r'(?:(?:dengan|pakai|sebagai|jadi)\s+)?(?:tag\s+)?#([\p{L}\p{N}_-]+)$',
  unicode: true,
);
final _rule = RegExp(
  r'^(?:setiap|tiap|kalau ada|jika ada)\s+(.+?)\s+(?:selalu\s+)?'
  r'(?:masuk(?:kan)?|ke)\s+(?:ke\s+)?(?:kategori\s+)?(.+)$',
);
final _joints = RegExp(
  r'\b(?:jadi|menjadi|untuk|buat|sebesar|senilai|per|se|tiap|setiap|bulan|'
  r'sebulan|bulanan|minggu|seminggu|mingguan|kategori|ke|rp|baru)\b',
);
final _all = RegExp(
  r'^(?:total|semua|keseluruhan|pengeluaran|belanja total)?$',
);
final _period = RegExp(
  '\\s+(hari ini|kemarin|(?:minggu|bulan|tahun) (?:ini|lalu|kemarin)|'
  '(?:$spanCountPattern) (?:hari|minggu|pekan|bulan|tahun)(?: yang)? lalu)\\b',
);

/// Perintah di [message]. Null bila bukan perintah.
CommandReply? parseCommand(Repository r, String message, {DateTime? now}) {
  var s = spokenDigits(message.trim().toLowerCase())
      .replaceAll(RegExp(r'[.!?]+$'), '')
      .trim();
  ({int amount, String rest}) money(String text) {
    final p = parseQuick(text, const []);
    return (
      amount: p?.amount ?? 0,
      rest: (p?.memo ?? text)
          .replaceAll(_joints, ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim(),
    );
  }

  if (_budget.firstMatch(s) case final m?) {
    final x = money(m[1]!);
    final whole = _all.hasMatch(x.rest);
    final c = whole ? null : categoryLike(r, x.rest, kind: TxKind.expense);
    if (!whole && c == null) {
      return CommandReply(
        'Kategori "${x.rest}" belum ada. Buat dulu di Pengaturan › Kategori, '
        'atau sebutkan nama kategori yang sudah ada.',
      );
    }
    return budgetCommand(
      r,
      c,
      x.amount,
      cycle: s.contains('minggu') ? Cycle.week : Cycle.month,
      change: RegExp(r'\b(?:jadi|menjadi|ke)\b').hasMatch(m[1]!)
          ? 0
          : RegExp(r'^(?:tolong\s+)?(?:naikkan|tambah)').hasMatch(s)
          ? 1
          : RegExp(r'^(?:tolong\s+)?turunkan').hasMatch(s)
          ? -1
          : 0,
    );
  }
  // Mengganti tanggal tagihan dilakukan di Rencana, bukan lewat kalimat.
  if (_edit.firstMatch(s) case final m?) {
    final bill = m[2] != 'target';
    if (bill && _onDay.hasMatch(m[3]!)) {
      return CommandReply(
        'Tanggal tagihan bisa diubah di Rencana, Tagihan & langganan. Di sini '
        'aku bisa mengubah jumlahnya, mis. "ubah tagihan internet jadi 400 '
        'ribu".',
      );
    }
    final x = money(m[3]!);
    return editCommand(
      r,
      x.rest,
      x.amount,
      bill: bill,
      change: RegExp(r'\b(?:jadi|menjadi|ke)\b').hasMatch(m[3]!)
          ? 0
          : switch (m[1]) {
              'naikkan' => 1,
              'turunkan' => -1,
              _ => 0,
            },
    );
  }
  if (_goal.firstMatch(s) case final m?) {
    final x = money(m[1]!);
    return goalCommand(r, x.rest, x.amount);
  }
  if (_bill.firstMatch(s) case final m?) {
    final x = money('${m[1]} ${m[3]}');
    return billCommand(r, x.rest, x.amount, int.parse(m[2]!), now: now);
  }
  if (_tag.firstMatch(s) case final m?) {
    return notesCommand(r, m[1]!, tag: m[2]!);
  }
  if (_rule.firstMatch(s) case final m?) {
    final c = categoryLike(r, m[2]!);
    if (c != null) return ruleCommand(r, m[1]!, c);
  }
  DateRange? range;
  var label = '';
  if (_period.firstMatch(s) case final p?) {
    final (type, offset, name) = periodOf(
      p[1]!,
      now: now,
      monthStart: r.settings.monthStart,
    );
    range = periodRange(
      type,
      offset,
      now ?? DateTime.now(),
      monthStart: r.settings.monthStart,
      weekStart: r.settings.weekStart,
    );
    label = name;
    s = s.replaceRange(p.start, p.end, '');
  }
  if (_move.firstMatch(s) case final m?) {
    // "Pindahkan 500 ribu ke GoPay" itu transfer, bukan merapikan kategori.
    if ((parseQuick(s, const [])?.amount ?? 0) > 0) return null;
    final c = categoryNamed(r, m[2]!);
    if (c == null) {
      return r.accounts.any((a) => a.name.toLowerCase() == m[2])
          ? null
          : CommandReply(
              'Kategori "${m[2]}" belum ada. Sebutkan nama kategori yang '
              'sudah ada, atau buat dulu di Pengaturan › Kategori.',
            );
    }
    return notesCommand(r, m[1]!, category: c, range: range, label: label);
  }
  return null;
}

/// Perintah dari AI daring, sudah dicocokkan dengan data di perangkat.
CommandReply? commandFromAi(Repository r, Object? j, {DateTime? now}) {
  if (j is! Map) return null;
  final text = '${j['text'] ?? ''}'.trim();
  final name = '${j['category'] ?? ''}'.trim();
  int number(String k) => switch (j[k]) {
    final num n when n.isFinite => n.round(),
    _ => 0,
  };
  final amount = number('amount');
  final category = categoryNamed(r, name);
  switch (j['type']) {
    case 'budget':
      if (category == null && name.isNotEmpty) {
        return CommandReply('Kategori "$name" belum ada.');
      }
      return budgetCommand(r, category, amount);
    case 'move':
      if (category == null) return CommandReply('Kategori "$name" belum ada.');
      final from = DateTime.tryParse('${j['from'] ?? ''}');
      final to = DateTime.tryParse('${j['to'] ?? ''}');
      return notesCommand(
        r,
        text,
        category: category,
        range: from == null && to == null
            ? null
            : DateRange(from ?? DateTime(1970), to ?? DateTime(2200)),
        label: from == null ? '' : 'sejak ${fdate(from)}',
      );
    case 'tag':
      return notesCommand(r, text, tag: '${j['tag'] ?? ''}');
    case 'rule':
      return ruleCommand(r, text, category);
    case 'goal':
      return goalCommand(r, text, amount);
    case 'bill':
      return billCommand(
        r,
        text,
        amount,
        number('day'),
        category: category,
        now: now,
      );
    default:
      return null;
  }
}
