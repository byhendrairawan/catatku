/// Mengubah ucapan menjadi calon catatan: angka yang diucapkan dengan kata,
/// beberapa transaksi tanpa koma, nama dompet, dan "kemarin".
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'auto_rule.dart';
import 'calc.dart' show addMonths, daysBetween;
import 'quick_entry.dart';
import 'habits.dart';

const _digits = {
  'nol': 0,
  'satu': 1,
  'dua': 2,
  'tiga': 3,
  'empat': 4,
  'lima': 5,
  'enam': 6,
  'tujuh': 7,
  'delapan': 8,
  'sembilan': 9,
};

/// Kata yang sudah satu nilai utuh.
const _whole = {'sepuluh': 10, 'sebelas': 11, 'seratus': 100};
const _scales = {
  'ribu': 1000,
  'rb': 1000,
  'juta': 1000000,
  'jt': 1000000,
  'miliar': 1000000000,
  'milyar': 1000000000,
};

const spanCountPattern =
    r'\d{1,3}|satu|dua|tiga|empat|lima|enam|tujuh|delapan|sembilan|'
    'sepuluh|sebelas|dua belas';

/// Jumlah hari, minggu, bulan, atau tahun yang disebut: "3 bulan", "tiga
/// bulan", "sebulan". Kelompok pertama jumlahnya, kedua satuannya.
const spanPattern =
    '\\b(?:($spanCountPattern) |se)(hari|minggu|pekan|bulan|tahun)';

int spanCount(String? word) => switch (word?.toLowerCase()) {
  null => 1,
  'dua belas' => 12,
  final w => int.tryParse(w) ?? _digits[w] ?? _whole[w] ?? 1,
};

const _slang = {'goceng': '5000', 'ceban': '10000', 'noban': '20000'};

/// Nominal yang diucapkan dengan kata menjadi angka: "dua puluh lima ribu"
/// menjadi "25000". Angka tanpa ribu, juta, atau ratus dibiarkan, supaya
/// "makan bertiga di warung lima saudara" tidak berubah.
String spokenDigits(String text) {
  // "Rp" tidak perlu: nominalnya sudah dikenali dari angkanya.
  text = text.replaceAll(RegExp(r'\brp\.?\s*(?=\d)', caseSensitive: false), '');
  final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  final out = <String>[];
  var i = 0;
  while (i < words.length) {
    final hit = _number(words, i);
    if (hit == null) {
      out.add(_slang[words[i].toLowerCase()] ?? words[i]);
      i++;
    } else {
      out.add('${hit.$1}${hit.$3}');
      i = hit.$2;
    }
  }
  return out.join(' ');
}

final _numeral = RegExp(r'^(?:rp\.?)?(\d+(?:[.,]\d+)*)$', caseSensitive: false);

/// Nilai, letak kata sesudahnya, dan tanda baca yang menempel di akhirnya.
(int, int, String)? _number(List<String> words, int from) {
  var total = 0.0; // yang sudah dikalikan ribu atau juta
  var group = 0.0; // ratusan yang sedang dibaca
  var pending = 0; // satuan terakhir, menunggu "belas", "puluh", atau "ratus"
  var any = false, scaled = false, spoken = false;
  var last = 0.0; // kelipatan terakhir, untuk "dua juta setengah"
  var i = from;
  var mark = from; // letak kata setelah kelipatan terakhir
  var tail = '';
  for (; i < words.length && tail.isEmpty; i++) {
    final m = RegExp(r'^(.*?)([.,;!?]*)$').firstMatch(words[i].toLowerCase())!;
    final w = m[1]!;
    if (_digits[w] case final d?) {
      // "dua tiga" bukan satu bilangan.
      if (pending > 0) break;
      pending = d;
      any = spoken = true;
    } else if (_whole[w] case final v?) {
      if (pending > 0) break;
      group += v;
      any = spoken = true;
      if (v == 100) scaled = true;
    } else if (w == 'belas' && pending > 0) {
      group += 10 + pending;
      pending = 0;
    } else if (w == 'puluh' && pending > 0) {
      group += pending * 10;
      pending = 0;
    } else if (w == 'ratus' && pending > 0) {
      group += pending * 100;
      pending = 0;
      scaled = true;
    } else if (w == 'setengah') {
      if (pending > 0 || group > 0) {
        group += pending + .5;
        pending = 0;
      } else if (last > 0) {
        total += last / 2;
        i++;
        tail = m[2]!;
        break;
      } else if (i + 1 < words.length &&
          _scales.containsKey(words[i + 1].toLowerCase())) {
        group = .5;
        any = true;
      } else {
        break;
      }
      spoken = true;
    } else if (_scales[w] case final k? when any) {
      // "50 ribu 20 ribu" dua harga, bukan satu bilangan.
      if (last > 0 && k >= last) {
        i = mark;
        group = 0;
        pending = 0;
        break;
      }
      total += (group + pending) * k;
      last = k.toDouble();
      mark = i + 1;
      group = 0;
      pending = 0;
      scaled = true;
    } else if (w == 'seribu' || w == 'sejuta') {
      final k = w == 'seribu' ? 1000.0 : 1000000.0;
      if (pending > 0 || group > 0 || last > 0 && k >= last) break;
      last = k;
      total += last;
      mark = i + 1;
      any = scaled = spoken = true;
    } else if (w == 'koma' && pending + group > 0 && last == 0) {
      // "satu koma lima juta" = 1,5 juta. Tanpa ribu atau juta sesudahnya,
      // "koma" bukan bagian nominal.
      var j = i + 1;
      var frac = '';
      while (j < words.length) {
        final x = words[j].toLowerCase();
        if (_digits[x] case final d?) {
          frac += '$d';
        } else if (RegExp(r'^\d+$').hasMatch(x)) {
          frac += x;
        } else {
          break;
        }
        j++;
      }
      final unit = j < words.length
          ? words[j].toLowerCase().replaceAll(RegExp(r'[.,;!?]+$'), '')
          : '';
      if (frac.isEmpty || !_scales.containsKey(unit)) break;
      group += pending + double.parse('0.$frac');
      pending = 0;
      any = spoken = true;
      i = j - 1;
    } else if (_numeral.firstMatch(w) case final n?
        when group == 0 && pending == 0) {
      // "1 juta 200 ribu" dari pengenal suara yang sudah menulis angkanya.
      final next = i + 1 < words.length
          ? words[i + 1].toLowerCase().replaceAll(RegExp(r'[.,;!?]+$'), '')
          : '';
      final t = commaIsDecimal(n[1]!, next)
          ? n[1]!
          : n[1]!.replaceAll(RegExp(r'[.,](?=\d{3}(?!\d))'), '');
      final v = double.tryParse(t.replaceAll(',', '.'));
      final followed = _scales.containsKey(next) || next == 'setengah';
      // "2 juta 500" di akhir ucapan berarti 2,5 juta.
      final short =
          last == 1000000 &&
          _halfMillion(v) &&
          (next.isEmpty || m[2]!.isNotEmpty);
      // Angka lepas sebelum nominal yang diucapkan ("tanggal 5 dua ratus
      // ribu") bukan bagian nominalnya.
      if (v == null || !followed && !short) break;
      group = v;
      any = true;
    } else {
      break;
    }
    tail = m[2]!;
  }
  // "Dua juta lima ratus" berarti 2.500.000, bukan 2.000.500.
  final rest = group + pending;
  final v =
      (total + (last == 1000000 && _halfMillion(rest) ? rest * 1000 : rest))
          .round();
  // Tanpa kata yang diterjemahkan, tulisan aslinya sudah benar.
  if (!any || !scaled || v <= 0) return null;
  if (!spoken && last == 0) return null;
  return (v, i, tail);
}

/// Sisa di belakang "juta" yang dimaksud ribuan: ratusan bulat.
bool _halfMillion(num? v) => v != null && v >= 100 && v < 1000 && v % 50 == 0;

final _token = RegExp(
  r'(?:rp\.?\s*)?\d+(?:[.,]\d+)*\s*(?:rb|ribu|k|jt|juta|miliar|milyar)?\b',
  caseSensitive: false,
);
final _sized = RegExp(r'rp|rb|ribu|k$|jt|juta|mil', caseSensitive: false);

bool _isMoney(String s) =>
    _sized.hasMatch(s) ||
    (int.tryParse(s.replaceAll(RegExp(r'\D'), '')) ?? 0) >= 500;

final _breaks = RegExp(
  r'\n|;|,(?!\d)|\.(?=\s|$)|\s+(?:dan|lalu|terus|kemudian|sama)\s+(?=[^,;\n]*\d)',
  caseSensitive: false,
);

/// Dipisah di tanda baca dan kata sambung, tetapi hanya setelah ada nominal:
/// "sate, es teh, dan nasi 50 ribu" tetap satu catatan.
Iterable<String> _sentences(String text) sync* {
  var from = 0;
  for (final m in _breaks.allMatches(text)) {
    final head = text.substring(from, m.start);
    if (!_token.allMatches(head).any((t) => _isMoney(t[0]!.trim()))) continue;
    yield head;
    from = m.end;
  }
  yield text.substring(from);
}

/// Memisahkan "makan 25 ribu bensin 50 ribu" menjadi dua. Yang diawali
/// nominal ("25 ribu makan 50 ribu bensin") dipisah sebelum nominalnya.
List<String> splitSpoken(String text) {
  final out = <String>[];
  for (final part in _sentences(text)) {
    final hits = [
      for (final m in _token.allMatches(part))
        if (_isMoney(m[0]!.trim())) m,
    ];
    if (hits.length < 2) {
      out.add(part);
      continue;
    }
    final first = part.substring(0, hits.first.start).trim().isEmpty;
    var from = 0;
    for (final (i, m) in hits.indexed) {
      if (i == hits.length - 1) break;
      final to = first ? hits[i + 1].start : m.end;
      out.add(part.substring(from, to));
      from = to;
    }
    out.add(part.substring(from));
  }
  return [
    for (final s in out)
      if (s.trim().isNotEmpty) s.trim(),
  ];
}

final _via = RegExp(
  r'\b(?:pakai|pake|lewat|via|dari|ke|masuk ke|dengan)\s+',
  caseSensitive: false,
);

/// Dompet yang disebut di [text] ("pakai gopay") dan sisa kalimatnya.
({String? id, String rest}) walletSaid(Repository r, String text) {
  for (final m in _via.allMatches(text)) {
    final after = text.substring(m.end).toLowerCase();
    Account? best;
    var length = 0;
    var tie = false, exact = false;
    for (final a in r.accounts) {
      final name = a.name.toLowerCase();
      // "Pakai BCA" cukup untuk dompet bernama "BCA Tabungan".
      final words = [
        name,
        for (final w in name.split(' '))
          if (w.length > 2) w,
      ];
      for (final w in words) {
        if (!RegExp('^${RegExp.escape(w)}(?![a-z0-9])').hasMatch(after)) {
          continue;
        }
        // Nama yang disebut utuh menang: "pakai BCA" adalah dompet "BCA",
        // bukan "Flazz BCA".
        final whole = w == name;
        if (w.length > length || w.length == length && whole && !exact) {
          best = a;
          length = w.length;
          tie = false;
          exact = whole;
        } else if (w.length == length && a.id != best?.id && whole == exact) {
          tie = true;
        }
      }
    }
    if (best == null || tie) continue;
    final rest = text.substring(0, m.start) + text.substring(m.end + length);
    return (id: best.id, rest: rest.replaceAll(RegExp(r'\s+'), ' ').trim());
  }
  return (id: null, rest: text);
}

/// "Bulan kemarin" adalah periode, bukan hari kemarin.
final _yesterday = RegExp(
  r'(?<!\b(?:minggu|pekan|bulan|tahun) )\bkemarin\b',
  caseSensitive: false,
);
final _dayBefore = RegExp(r'\bkemarin lusa\b', caseSensitive: false);
final _todaySaid = RegExp(r'\bhari ini\b', caseSensitive: false);
final _daysAgo = RegExp('$spanPattern(?: yang)? lalu\\b', caseSensitive: false);

/// Tanda pengganti "3 hari lalu" selama nominalnya dibaca, supaya "dua puluh
/// ribu tiga hari lalu" tidak menjadi 20.003 dan "lalu" tidak memecah kalimat.
/// Banyaknya x adalah berapa hari yang lalu.
final _agoMark = RegExp('\uE000(x*)');

/// Mengganti hari yang disebut di [text] dengan tanda yang dibaca [takeDay].
String markDays(String text, DateTime now) {
  String mark(int days) => '\uE000${'x' * days}';
  return text
      .replaceAllMapped(_daysAgo, (m) {
        final n = spanCount(m[1]);
        final then = switch (m[2]!.toLowerCase()) {
          'hari' => DateTime(now.year, now.month, now.day - n),
          'minggu' || 'pekan' => DateTime(now.year, now.month, now.day - 7 * n),
          'bulan' => addMonths(now, -n),
          _ => addMonths(now, -12 * n),
        };
        return mark(daysBetween(then, now));
      })
      .replaceAll(_dayBefore, mark(2))
      .replaceAll(_yesterday, mark(1))
      .replaceAll(_todaySaid, mark(0));
}

/// Berapa hari lalu yang ditandai [markDays] di [text], dan sisa kalimatnya.
({int? ago, String rest}) takeDay(String text) {
  final m = _agoMark.firstMatch(text);
  if (m == null) return (ago: null, rest: text);
  return (
    ago: m[1]!.length,
    rest: text.replaceAll(_agoMark, ' ').replaceAll(RegExp(' +'), ' ').trim(),
  );
}

/// Hari [ago] hari sebelum [now], dengan jam yang sama.
DateTime dayAgo(DateTime now, int ago) =>
    DateTime(now.year, now.month, now.day - ago, now.hour, now.minute);

final _filler = RegExp(
  r'^(?:(?:tadi|barusan|tolong|catat(?:kan)?|aku|saya|habis|abis)\s+)+',
  caseSensitive: false,
);
final _edge = RegExp(r'^[\s,.]+|[\s,.]+$');

/// Calon catatan dari satu ucapan. Tidak ada yang tersimpan sebelum disetujui.
List<Txn> txnsFromSpeech(Repository r, String speech, {DateTime? now}) {
  final at = now ?? DateTime.now();
  final parts = splitSpoken(spokenDigits(markDays(speech, at)));
  final out = <Txn>[];
  // "Makan 25 ribu pakai GoPay bensin 50 ribu": dompetnya terbawa ke potongan
  // berikutnya, padahal milik yang sebelumnya.
  for (var i = 1; i < parts.length; i++) {
    final m = _via.matchAsPrefix(parts[i]);
    if (m == null) continue;
    final said = walletSaid(r, parts[i]);
    if (said.id == null || said.rest == parts[i]) continue;
    final used = parts[i].length - said.rest.length;
    final head = parts[i].substring(0, used).trim();
    if (!parts[i].endsWith(said.rest) || head.isEmpty) continue;
    parts[i - 1] = '${parts[i - 1]} $head';
    parts[i] = said.rest;
  }
  var ago = 0;
  for (var part in parts) {
    // "Kemarin makan 20 ribu, bensin 50 ribu": berlaku sampai disebut lain.
    final day = takeDay(part);
    if (day.ago != null) {
      ago = day.ago!;
      part = day.rest;
    }
    final said = walletSaid(r, part.trim());
    final text = said.rest.replaceAll(_edge, '').replaceFirst(_filler, '');
    final p = parseQuick(text, r.categories);
    if (p == null) {
      // Sisa tanpa nominal ("sama teman") melengkapi catatan sebelumnya.
      if (out.isNotEmpty) {
        final t = out.last;
        if (text.isNotEmpty) t.memo = '${t.memo} $text'.trim();
        if (said.id != null) t.accountId = said.id;
      }
      continue;
    }
    final memo = p.memo.replaceAll(_edge, '');
    final category =
        guessCategory(r, p.kind, memo) ??
        p.categoryId ??
        r.fallbackCategory(p.kind)?.id;
    out.add(
      Txn(
        id: newId(),
        bookId: r.defaultBookId,
        kind: p.kind,
        amount: p.amount,
        categoryId: category,
        accountId: said.id ?? usualAccount(r, p.kind, category, memo: memo),
        occurredAt: dayAgo(at, ago),
        memo: ruleMemo(r, p.kind, memo),
      ),
    );
  }
  return out;
}
