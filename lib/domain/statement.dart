/// Membaca mutasi rekening (PDF, Excel, CSV, atau teks yang ditempel) menjadi
/// baris transaksi. Semua terjadi di perangkat.
///
/// Tidak ada bank di Indonesia yang formatnya sama, jadi pembacanya tidak
/// menghafal format per bank. Ia mencari judul kolom (tanggal, keterangan,
/// debet, kredit, saldo), lalu memeriksa arah uangnya dengan perubahan saldo.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart' show ZipDecoder;

import 'csv_text.dart' show parseCsv;
import 'pdf_text.dart';

/// Satu baris mutasi. [amount] positif untuk uang masuk, negatif untuk keluar.
class StatementRow {
  StatementRow({
    required this.date,
    required this.amount,
    required this.raw,
    this.hasTime = false,
    this.balance,
  }) : memo = cleanMemo(raw);
  final DateTime date;

  /// Jam transaksinya tertulis di mutasi.
  final bool hasTime;
  final int amount;

  /// Keterangan asli dari bank, dan versi rapinya.
  final String raw, memo;

  /// Saldo setelah transaksi ini, bila tertulis.
  final int? balance;
}

class Statement {
  const Statement({
    this.rows = const [],
    this.account,
    this.bank,
    this.guessedSigns = 0,
    this.table,
  });

  /// Dari yang terlama ke yang terbaru.
  final List<StatementRow> rows;

  /// Nomor rekening (angkanya saja) dan nama bank, bila tertulis.
  final String? account, bank;

  /// Banyaknya baris yang arah uangnya tidak tertulis dan tidak bisa
  /// dihitung dari saldo, jadi hanya ditebak dari keterangannya.
  final int guessedSigns;

  /// Isi tabel mentah (CSV/Excel), untuk memilih kolom sendiri.
  final List<List<String>>? table;

  /// Saldo terakhir menurut bank.
  int? get closing {
    for (final r in rows.reversed) {
      if (r.balance != null) return r.balance;
    }
    return null;
  }
}

/// Berkas yang tidak bisa dibaca, dengan alasan untuk pengguna.
class StatementError implements Exception {
  const StatementError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Membaca berkas mutasi. Melempar [PdfLocked] bila PDF berkata sandi, dan
/// [StatementError] atau [PdfUnreadable] bila berkasnya tidak bisa dibaca.
Statement readStatement(
  Uint8List bytes, {
  String password = '',
  DateTime? today,
}) {
  bool magic(List<int> m) {
    if (bytes.length < m.length) return false;
    for (var i = 0; i < m.length; i++) {
      if (bytes[i] != m[i]) return false;
    }
    return true;
  }

  final head = latin1.decode(bytes.sublist(0, min(1024, bytes.length)));
  if (head.contains('%PDF-')) {
    final pages = readPdfWords(bytes, password: password);
    if (pages.every((p) => p.isEmpty)) {
      throw const StatementError(
        'PDF ini berisi gambar, bukan teks. Unduh e-statement asli dari bank, bukan hasil foto atau pindai.',
      );
    }
    return parseStatementPages(pages, today: today);
  }
  if (magic([0x50, 0x4B, 0x03, 0x04])) {
    var best = const Statement();
    for (final sheet in readXlsx(bytes)) {
      final s = parseStatementTable(sheet, today: today);
      if (best.table == null || s.rows.length > best.rows.length) best = s;
    }
    return best;
  }
  if (magic([0xD0, 0xCF, 0x11, 0xE0])) {
    throw const StatementError(
      'Berkas Excel lama (.xls) belum bisa dibaca. Buka di Excel atau Google Sheets, lalu simpan sebagai .xlsx atau .csv.',
    );
  }
  return parseStatementText(decodeText(bytes), today: today);
}

/// Teks dari byte: UTF-8, UTF-16, atau Latin-1.
String decodeText(Uint8List b) {
  if (b.length >= 2 &&
      ((b[0] == 0xFF && b[1] == 0xFE) || (b[0] == 0xFE && b[1] == 0xFF))) {
    final le = b[0] == 0xFF;
    return String.fromCharCodes([
      for (var i = 2; i + 1 < b.length; i += 2)
        le ? b[i] | b[i + 1] << 8 : b[i] << 8 | b[i + 1],
    ]);
  }
  try {
    final s = utf8.decode(b);
    return s.startsWith('\uFEFF') ? s.substring(1) : s;
  } on FormatException {
    return latin1.decode(b);
  }
}

/// CSV, tabel HTML (banyak bank menamainya .xls), atau teks yang ditempel.
Statement parseStatementText(String text, {DateTime? today}) {
  if (RegExp(r'<t[rd][\s>]', caseSensitive: false).hasMatch(text)) {
    return parseStatementTable(_htmlTable(text), today: today);
  }
  final table = parseCsv(text);
  final s = parseStatementTable(table, today: today);
  if (s.rows.isNotEmpty) return s;
  final lines = text.split(RegExp(r'\r\n?|\n'));
  final t = _parseLines(lines, _Years.of(lines, today));
  return t.rows.isNotEmpty ? t : s;
}

// ---------------------------------------------------------------- uang

/// Nominal dalam sen, dengan tanda dan penanda arah yang tertulis.
class _Money {
  const _Money(this.cents, {this.signed = false, this.mark});

  /// Sudah bertanda bila [signed].
  final int cents;
  final bool signed;

  /// 'D' (keluar) atau 'K' (masuk) bila tertulis DB/CR/D/K.
  final String? mark;
}

String? _markOf(String s) {
  final t = s.trim().toUpperCase().replaceAll('.', '');
  if (RegExp(r'^(DB|DR|D|DEBET|DEBIT|KELUAR|OUT)$').hasMatch(t)) return 'D';
  if (RegExp(r'^(CR|K|C|KR|KREDIT|CREDIT|MASUK|IN)$').hasMatch(t)) return 'K';
  return null;
}

final _moneyRe = RegExp(
  r'^(\()?([+\-\u2212\u2013])?\s*(?:(?:Rp\.?|IDR)\s*)?([+\-\u2212\u2013])?\s*(\d{1,3}(?:([.,])\d{3})*|\d+)([.,]\d{1,2})?\s*(\))?\s*([+\-\u2212\u2013])?\s*(DB|DR|CR|KR|D|K|C)?$',
  caseSensitive: false,
);

/// Nominal bila [s] seluruhnya angka uang. [strict] menolak angka polos
/// (nomor referensi, kode cabang) yang tidak bertanda, berpemisah, atau
/// berdesimal.
_Money? _money(String s, {bool strict = false}) {
  final t = s.trim();
  if (t.isEmpty || t.length > 40) return null;
  final m = _moneyRe.firstMatch(t);
  if (m == null) return null;
  final sign = m[2] ?? m[3] ?? m[8];
  final paren = m[1] != null && m[7] != null;
  if ((m[1] == null) != (m[7] == null)) return null;
  // Desimal harus memakai pemisah yang berbeda dari ribuan.
  if (m[5] != null && m[6] != null && m[6]![0] == m[5]) return null;
  if (strict &&
      m[5] == null &&
      m[6] == null &&
      sign == null &&
      !paren &&
      m[9] == null &&
      !RegExp(r'^(Rp|IDR)', caseSensitive: false).hasMatch(t)) {
    return null;
  }
  final whole = m[4]!.replaceAll(RegExp(r'[.,]'), '');
  if (whole.length > 15) return null;
  final dec = (m[6]?.substring(1) ?? '').padRight(2, '0');
  final v = int.parse(whole) * 100 + int.parse(dec);
  final neg = paren || (sign != null && sign != '+');
  return _Money(
    neg ? -v : v,
    signed: sign != null || paren,
    mark: m[9] == null ? null : _markOf(m[9]!),
  );
}

int _round(int cents) => cents < 0 ? -_round(-cents) : (cents + 50) ~/ 100;

// ---------------------------------------------------------------- tanggal

const _months = {
  'jan': 1,
  'feb': 2,
  'peb': 2,
  'mar': 3,
  'apr': 4,
  'mei': 5,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'agu': 8,
  'agt': 8,
  'ags': 8,
  'aug': 8,
  'sep': 9,
  'okt': 10,
  'oct': 10,
  'nov': 11,
  'nop': 11,
  'des': 12,
  'dec': 12,
};
const _monthWord =
    r'(jan|feb|peb|mar|apr|mei|may|jun|jul|agu|agt|ags|aug|sep|okt|oct|nov|nop|des|dec)[a-z]*';

class _Date {
  const _Date(this.day, this.month, this.year, this.end);
  final int day, month;
  final int? year;

  /// Panjang teks yang dipakai.
  final int end;

  _Date get swapped => _Date(month, day, year, end);
  bool get valid {
    if (month < 1 || month > 12 || day < 1) return false;
    return day <= DateTime(year ?? 2024, month + 1, 0).day;
  }
}

final _dateRes = <(RegExp, _Date Function(RegExpMatch))>[
  (
    RegExp(r"^'?(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?!\d)"),
    (m) => _Date(_i(m[3]), _i(m[2]), _i(m[1]), m.end),
  ),
  (
    RegExp(r"^'?(\d{1,2})[/.-](\d{1,2})[/.-](\d{4}|\d{2})(?![\d.,])"),
    (m) => _Date(_i(m[1]), _i(m[2]), _year(m[3]), m.end),
  ),
  (
    RegExp(
      "^'?(\\d{1,2})[\\s/-]*$_monthWord\\.?(?:[\\s/,'-]*(\\d{4}|\\d{2})(?![\\d:.,/]))?",
      caseSensitive: false,
    ),
    (m) => _Date(
      _i(m[1]),
      _months[m[2]!.toLowerCase()]!,
      m[3] == null ? null : _year(m[3]),
      m.end,
    ),
  ),
  (
    RegExp(
      '^$_monthWord\\.?\\s+(\\d{1,2}),?\\s+(\\d{4})(?!\\d)',
      caseSensitive: false,
    ),
    (m) => _Date(_i(m[2]), _months[m[1]!.toLowerCase()]!, _i(m[3]), m.end),
  ),
  (
    RegExp(r"^'?(\d{1,2})[/-](\d{1,2})(?![\d/.,-])"),
    (m) => _Date(_i(m[1]), _i(m[2]), null, m.end),
  ),
];
int _i(String? s) => int.parse(s!);
int _year(String? s) => s!.length == 2 ? 2000 + _i(s) : _i(s);

/// Tanggal di awal [s]. Bulan-hari yang terbalik tetap dikembalikan supaya
/// bisa ditukar bila seluruh mutasinya memang memakai urutan itu.
_Date? _dateAt(String s) {
  final t = s.trimLeft();
  for (final (re, f) in _dateRes) {
    final m = re.firstMatch(t);
    if (m == null) continue;
    final d = f(m);
    if (d.year != null && (d.year! < 1990 || d.year! > 2100)) continue;
    if (d.valid || d.swapped.valid) {
      return _Date(d.day, d.month, d.year, d.end + s.length - t.length);
    }
  }
  return null;
}

final _timeRe = RegExp(
  r'(?<!\d)([01]?\d|2[0-3])[:.]([0-5]\d)(?:[:.]([0-5]\d))?(?![\d.,])',
);
(int, int, int)? _timeIn(String s) {
  for (final m in _timeRe.allMatches(s)) {
    if (m[0]!.contains(':')) {
      return (_i(m[1]), _i(m[2]), m[3] == null ? 0 : _i(m[3]));
    }
  }
  return null;
}

/// Menentukan tahun untuk tanggal yang hanya tertulis "05/12".
class _Years {
  _Years(this.last);

  /// Batas akhir: tidak ada transaksi setelah tanggal ini.
  final DateTime last;

  factory _Years.of(List<String> lines, DateTime? today) {
    final now = today ?? DateTime.now();
    final period = RegExp(
      r'periode|period|per tanggal|statement date|tanggal cetak|tgl cetak',
      caseSensitive: false,
    );
    for (var i = 0; i < lines.length && i < 80; i++) {
      final l = lines[i];
      final p = period.firstMatch(l);
      if (p == null) continue;
      final text =
          '${l.substring(p.end)} ${i + 1 < lines.length ? lines[i + 1] : ''}';
      DateTime? end;
      for (var k = 0; k < text.length; k++) {
        if (k > 0 && RegExp('[0-9A-Za-z]').hasMatch(text[k - 1])) continue;
        final d = _dateAt(text.substring(k));
        if (d?.year != null && d!.valid) {
          final v = DateTime(d.year!, d.month, d.day);
          if (end == null || v.isAfter(end)) end = v;
        }
      }
      if (end != null) return _Years(end);
      // "PERIODE : DESEMBER 2026"
      final m = RegExp(
        '\\b$_monthWord\\s+(20\\d\\d)',
        caseSensitive: false,
      ).allMatches(text).lastOrNull;
      if (m != null) {
        return _Years(DateTime(_i(m[2]), _months[m[1]!.toLowerCase()]! + 1, 0));
      }
    }
    return _Years(DateTime(now.year, now.month, now.day + 1));
  }

  DateTime resolve(_Date d) {
    if (d.year != null) return DateTime(d.year!, d.month, d.day);
    final v = DateTime(last.year, d.month, d.day);
    return v.isAfter(last) ? DateTime(last.year - 1, d.month, d.day) : v;
  }
}

// ---------------------------------------------------------------- judul kolom

enum _Col { date, time, memo, debit, credit, amount, mark, balance, other }

/// Arti judul kolom. Null bila bukan judul yang dikenal.
_Col? _colOf(String s) {
  final t = s.toLowerCase().replaceAll(RegExp(r'[_\s]+'), ' ').trim();
  if (t.isEmpty || t.length > 48) return null;
  bool has(String re) => RegExp(re).hasMatch(t);
  if (has(
    r'^(db|d|dr|debe?i?t)\s*[/|]\s*(cr|k|c|kredit|credit)$|^(jenis|tipe|type|dk|d k|db cr)( transaksi| transaction| mutasi)?$|^transaction type$',
  )) {
    return _Col.mark;
  }
  if (has(r'saldo|balance')) return _Col.balance;
  if (has(r'debe?i?t|keluar|withdraw|money out|^db$|pengeluaran')) {
    return _Col.debit;
  }
  if (has(r'kredit|credit|masuk|deposit|money in|^cr$|pemasukan')) {
    return _Col.credit;
  }
  if (has(r'^(jam|pukul|time)\b')) return _Col.time;
  if (has(r'tanggal|\btgl\b|\bdate\b|^waktu')) return _Col.date;
  if (has(
    r'keterangan|deskripsi|descri|uraian|\bdesk\b|remark|rincian|detail|\bmemo\b|catatan|berita|merchant|\bnotes?\b|^transaksi$|^transactions?$|nama transaksi',
  )) {
    return _Col.memo;
  }
  if (has(r'jumlah|amount|nominal|mutasi|nilai')) return _Col.amount;
  if (has(
    r'cabang|branch|\bcbg\b|teller|\bref|reference|no\.? ?ref|user id|^no\.?$|nomor|status|kategori|category|akun|account|kode|code',
  )) {
    return _Col.other;
  }
  return null;
}

bool _enough(Iterable<_Col?> c) =>
    c.contains(_Col.date) &&
    (c.contains(_Col.amount) ||
        c.contains(_Col.debit) ||
        c.contains(_Col.credit));

// ---------------------------------------------------------------- merakit baris

/// Baris setengah jadi, sebelum arah uangnya dipastikan.
class _Draft {
  _Draft(
    this.date,
    this.time,
    this.raw,
    this.debit,
    this.credit,
    this.amount,
    this.mark,
    this.balance,
  );
  _Date date;
  final (int, int, int)? time;
  final String raw;

  /// Sen; [amount] bertanda bila sumbernya bertanda.
  final int? debit, credit, balance;
  final _Money? amount;
  final String? mark;

  int get size => (debit ?? 0) != 0
      ? debit!.abs()
      : (credit ?? 0) != 0
      ? credit!.abs()
      : (amount?.cents ?? 0).abs();
}

final _notTxn = RegExp(
  r'^(saldo (awal|akhir|lalu|sebelumnya)|(opening|closing|beginning|ending|previous) balance|total\b|sub ?total|jumlah (debe?i?t|kredit|mutasi)|mutasi (cr|db)\b|balance (brought|carried) forward)',
  caseSensitive: false,
);

Statement _finish(
  List<_Draft> drafts,
  _Years years, {
  String header = '',
  String footer = '',
  List<List<String>>? table,
}) {
  // Beberapa ekspor menulis bulan lebih dulu (12/25/2026).
  final numeric = drafts.map((d) => d.date);
  if (numeric.any((d) => !d.valid) && numeric.every((d) => d.swapped.valid)) {
    for (final d in drafts) {
      d.date = d.date.swapped;
    }
  }
  final list = [
    for (final d in drafts)
      if (d.date.valid && (d.size > 0 || d.balance != null)) d,
  ];
  if (list.isEmpty) return Statement(table: table);

  // Urutkan dari yang terlama. Bank yang menaruh terbaru di atas dibalik
  // utuh, supaya urutan di hari yang sama tetap benar.
  var up = 0, down = 0;
  DateTime? prev;
  for (final d in list) {
    final v = years.resolve(d.date);
    if (prev != null && v.isAfter(prev)) up++;
    if (prev != null && v.isBefore(prev)) down++;
    prev = v;
  }
  if (up == 0 &&
      down == 0 &&
      _balanceFits(list.reversed) > _balanceFits(list)) {
    down = 1;
  }
  final seq = down > up ? list.reversed.toList() : list;

  final marks = {
    for (final d in seq)
      if (d.mark != null) d.mark!,
  };
  final anySigned = seq.any((d) => (d.amount?.cents ?? 0) < 0);
  final signs = List<int>.filled(seq.length, 0);
  for (var i = 0; i < seq.length; i++) {
    final d = seq[i];
    if ((d.debit ?? 0) != 0) {
      signs[i] = -1;
    } else if ((d.credit ?? 0) != 0) {
      signs[i] = 1;
    } else if (d.mark != null) {
      signs[i] = d.mark == 'D' ? -1 : 1;
    } else if (d.amount?.signed ?? false) {
      signs[i] = d.amount!.cents < 0 ? -1 : 1;
    } else if (marks.length == 1) {
      // Hanya satu arah yang diberi tanda: sisanya arah sebaliknya.
      signs[i] = marks.first == 'D' ? 1 : -1;
    } else if (anySigned) {
      signs[i] = 1;
    }
  }
  // Perubahan saldo menentukan arah yang belum pasti.
  int? before;
  var gap = <int>[];
  for (var i = 0; i < seq.length; i++) {
    if (seq[i].size > 0) gap.add(i);
    final b = seq[i].balance;
    if (b == null) continue;
    final from = before;
    if (from != null) {
      final open = gap.where((k) => signs[k] == 0).toList();
      if (open.length == 1) {
        final known = gap.fold<int>(0, (s, k) => s + signs[k] * seq[k].size);
        final delta = b - from - known;
        if ((delta.abs() - seq[open[0]].size).abs() <= 100) {
          signs[open[0]] = delta < 0 ? -1 : 1;
        }
      }
    }
    before = b;
    gap = [];
  }
  var guessed = 0;
  final rows = <StatementRow>[];
  for (var i = 0; i < seq.length; i++) {
    final d = seq[i];
    final raw = d.raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (d.size == 0 || _notTxn.hasMatch(raw)) continue;
    if (signs[i] == 0) {
      signs[i] = _looksIncoming(raw) ? 1 : -1;
      guessed++;
    }
    final amount = signs[i] * _round(d.size);
    if (amount == 0) continue;
    final day = years.resolve(d.date);
    final t = d.time;
    rows.add(
      StatementRow(
        date: t == null
            ? day
            : DateTime(day.year, day.month, day.day, t.$1, t.$2, t.$3),
        hasTime: t != null,
        amount: amount,
        raw: raw,
        balance: d.balance == null ? null : _round(d.balance!),
      ),
    );
  }
  return Statement(
    rows: rows,
    account: _accountIn(header),
    bank:
        _bankIn(header) ??
        (rows.any((r) => _bcaMemo.hasMatch(r.raw)) ? 'BCA' : _bankIn(footer)),
    guessedSigns: guessed,
    table: table,
  );
}

/// Kode saluran yang hanya dipakai BCA; CSV-nya tidak menyebut nama bank.
final _bcaMemo = RegExp(r'trsf e-banking|/WS95\d{3}', caseSensitive: false);

/// Berapa banyak saldo yang cocok dengan saldo sebelumnya ± nominalnya.
int _balanceFits(Iterable<_Draft> l) {
  var n = 0;
  int? before;
  for (final d in l) {
    final b = d.balance;
    if (b != null &&
        before != null &&
        ((b - before).abs() - d.size).abs() <= 100) {
      n++;
    }
    before = b ?? before;
  }
  return n;
}

bool _looksIncoming(String s) => RegExp(
  r'\bcr\b|\bkr\b|masuk|diterima|terima|dari |received|incoming|refund|pengembalian|cashback|bunga|gaji|payroll|setor',
  caseSensitive: false,
).hasMatch(s);

String? _accountIn(String header) {
  for (final m in RegExp(
    r'(?:no\.?|nomor|number|account|rekening|rek\.?)[^\d\n*]{0,48}((?:[\dxX*][ -]?){7,24})',
    caseSensitive: false,
  ).allMatches(header)) {
    final d = m[1]!.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.length >= 4 && _dateAt(m[1]!) == null) return d;
  }
  return null;
}

/// Nama bank di kepala mutasi, memakai nama preset akun.
String? _bankIn(String header) {
  const names = <(String, String)>[
    ('blu', r'\bblu\b(?! ?ray)|bca digital'),
    (
      'BCA',
      r'klik ?bca|bank central asia|rekening (tahapan|tapres|giro)|\bbca\b',
    ),
    ('BSI', r'\bbsi\b|bank syariah indonesia'),
    (
      'BRI',
      r'\bbri\b|brimo|britama|simpedes|bank rakyat indonesia|laporan transaksi finansial',
    ),
    ('Mandiri', r'mandiri|livin'),
    ('BNI', r'\bbni\b|wondr|bank negara indonesia|taplus'),
    ('CIMB Niaga', r'cimb|octo'),
    ('Bank Jago', r'\bjago\b'),
    ('SeaBank', r'sea ?bank'),
    ('Superbank', r'super ?bank'),
    ('Permata', r'permata'),
    ('BTN', r'\bbtn\b|bank tabungan negara'),
    ('Jenius', r'jenius|btpn|smbc'),
    ('Allo Bank', r'allo ?bank'),
    ('Bank Neo', r'neo ?bank|bank neo'),
    ('OCBC', r'ocbc'),
    ('Danamon', r'danamon'),
    ('Maybank', r'maybank'),
    ('GoPay', r'go-?pay'),
    ('OVO', r'\bovo\b'),
    ('ShopeePay', r'shopee ?pay'),
    ('DANA', r'\bDANA\b'),
  ];
  for (final (name, re) in names) {
    if (RegExp(re, caseSensitive: name == 'DANA').hasMatch(header)) return name;
  }
  return null;
}

// ---------------------------------------------------------------- tabel

/// Membaca tabel (CSV/Excel). Judul kolomnya boleh didahului baris lain.
Statement parseStatementTable(List<List<String>> table, {DateTime? today}) {
  final lines = [for (final r in table.take(80)) r.join(' ')];
  var h = -1;
  var cols = <_Col?>[];
  for (var i = 0; i < table.length && i < 60; i++) {
    final c = [for (final x in table[i]) _colOf(x)];
    if (_enough(c) && table[i].every((x) => _dateAt(x) == null)) {
      h = i;
      cols = c;
      break;
    }
  }
  if (h < 0) return Statement(table: table);
  int? at(_Col k, {bool last = false}) {
    final i = last ? cols.lastIndexOf(k) : cols.indexOf(k);
    return i < 0 ? null : i;
  }

  final cDate = at(_Col.date)!;
  // "Tanggal" yang berisi tanggal, bukan kolom kosong di sebelahnya.
  final cTime = at(_Col.time);
  final cDebit = at(_Col.debit);
  final cCredit = at(_Col.credit);
  final cAmount = at(_Col.amount);
  final cBalance = at(_Col.balance, last: true);
  final cMark = at(_Col.mark);
  final memos = [
    for (var i = 0; i < cols.length; i++)
      if (cols[i] == _Col.memo) i,
  ];
  final drafts = <_Draft>[];
  for (final r in table.skip(h + 1)) {
    String cell(int? i) => i != null && i < r.length ? r[i].trim() : '';
    final d = _dateAt(cell(cDate)) ?? _serialDate(cell(cDate));
    if (d == null) continue;
    final amount = _money(cell(cAmount));
    // Kolom tanpa judul di sebelah nominal berisi DB/CR (KlikBCA).
    var mark = amount?.mark ?? _markOf(cell(cMark));
    if (mark == null && cAmount != null) {
      for (final k in [cAmount + 1, cAmount - 1]) {
        if (k >= 0 && (k >= cols.length || cols[k] == null)) {
          mark ??= _markOf(cell(k));
        }
      }
    }
    final memo = <String>{for (final i in memos) cell(i)}
      ..removeWhere((x) => x.isEmpty || x == '-');
    drafts.add(
      _Draft(
        d,
        _timeIn(cell(cTime)) ?? _midnight(_timeIn(cell(cDate))),
        memo.join(' '),
        _money(cell(cDebit))?.cents,
        _money(cell(cCredit))?.cents,
        amount,
        mark,
        _balance(cell(cBalance)),
      ),
    );
  }
  return _finish(
    drafts,
    _Years.of(lines, today),
    header: lines.take(h).join('\n'),
    table: table,
  );
}

/// 00:00:00 berarti jamnya tidak dicatat.
(int, int, int)? _midnight((int, int, int)? t) => t == (0, 0, 0) ? null : t;

int? _balance(String s) {
  final m = _money(s);
  if (m == null) return null;
  return m.mark == 'D' && m.cents > 0 ? -m.cents : m.cents;
}

/// Tanggal Excel: jumlah hari sejak 30 Desember 1899.
_Date? _serialDate(String s) {
  final v = double.tryParse(s);
  if (v == null || v < 30000 || v > 80000) return null;
  final d = DateTime.utc(1899, 12, 30).add(Duration(days: v.floor()));
  return _Date(d.day, d.month, d.year, s.length);
}

List<List<String>> _htmlTable(String html) {
  final rows = <List<String>>[];
  for (final tr in RegExp(
    r'<tr[\s>].*?(?=<tr[\s>]|</table|$)',
    caseSensitive: false,
    dotAll: true,
  ).allMatches(html)) {
    final cells = [
      for (final td in RegExp(
        r'<t[dh](?:\s[^>]*)?>(.*?)(?=<t[dh][\s>]|</t[dhr]>|$)',
        caseSensitive: false,
        dotAll: true,
      ).allMatches(tr[0]!))
        _unescape(td[1]!.replaceAll(RegExp(r'<[^>]*>'), ' '))
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim(),
    ];
    if (cells.any((c) => c.isNotEmpty)) rows.add(cells);
  }
  return rows;
}

String _unescape(String s) => s.replaceAllMapped(
  RegExp(r'&(#x?[0-9a-fA-F]+|amp|lt|gt|quot|apos|nbsp);'),
  (m) {
    final k = m[1]!;
    if (k.startsWith('#')) {
      final v = k[1] == 'x' || k[1] == 'X'
          ? int.tryParse(k.substring(2), radix: 16)
          : int.tryParse(k.substring(1));
      return v == null || v > 0x10FFFF ? ' ' : String.fromCharCode(v);
    }
    return const {
      'amp': '&',
      'lt': '<',
      'gt': '>',
      'quot': '"',
      'apos': "'",
      'nbsp': ' ',
    }[k]!;
  },
);

/// Isi setiap lembar .xlsx sebagai teks.
List<List<List<String>>> readXlsx(Uint8List bytes) {
  final files = <String, Uint8List>{};
  try {
    for (final f in ZipDecoder().decodeBytes(bytes)) {
      if (f.isFile && f.name.endsWith('.xml')) {
        files[f.name] = f.content;
      }
    }
  } catch (_) {
    throw const StatementError('Berkas Excel ini rusak atau tidak lengkap.');
  }
  String text(Uint8List? b) =>
      b == null ? '' : utf8.decode(b, allowMalformed: true);
  final tRe = RegExp(
    r'<(?:\w+:)?t(?:\s[^>]*)?>(.*?)</(?:\w+:)?t>',
    dotAll: true,
  );
  String joined(String x) =>
      [for (final m in tRe.allMatches(x)) _unescape(m[1]!)].join();
  final shared = [
    for (final m in RegExp(
      r'<(?:\w+:)?si(?:\s[^>]*)?>(.*?)</(?:\w+:)?si>|<(?:\w+:)?si/>',
      dotAll: true,
    ).allMatches(text(files['xl/sharedStrings.xml'])))
      joined(m[1] ?? ''),
  ];
  final names =
      files.keys
          .where((k) => RegExp(r'^xl/worksheets/[^/]+\.xml$').hasMatch(k))
          .toList()
        ..sort();
  if (names.isEmpty) {
    throw const StatementError('Berkas ini bukan Excel (.xlsx).');
  }
  return [
    for (final n in names)
      [
        for (final row in RegExp(
          r'<(?:\w+:)?row(?:\s[^>]*)?>(.*?)</(?:\w+:)?row>',
          dotAll: true,
        ).allMatches(text(files[n])))
          _xlsxRow(row[1]!, shared, joined),
      ],
  ];
}

List<String> _xlsxRow(
  String xml,
  List<String> shared,
  String Function(String) joined,
) {
  final out = <String>[];
  for (final c in RegExp(
    r'<(?:\w+:)?c(\s[^>]*?)?(?:/>|>(.*?)</(?:\w+:)?c>)',
    dotAll: true,
  ).allMatches(xml)) {
    final attr = c[1] ?? '';
    final ref = RegExp(r'\sr="([A-Z]+)\d*"').firstMatch(attr)?[1];
    var at = out.length;
    if (ref != null) {
      at = ref.codeUnits.fold(0, (n, u) => n * 26 + u - 64) - 1;
    }
    if (at > 300) continue;
    while (out.length <= at) {
      out.add('');
    }
    final body = c[2] ?? '';
    final type = RegExp(r'\st="(\w+)"').firstMatch(attr)?[1];
    final v = RegExp(
      r'<(?:\w+:)?v(?:\s[^>]*)?>(.*?)</(?:\w+:)?v>',
      dotAll: true,
    ).firstMatch(body)?[1];
    if (type == 'inlineStr') {
      out[at] = joined(body).trim();
    } else if (type == 's') {
      final i = int.tryParse(v ?? '') ?? -1;
      out[at] = i >= 0 && i < shared.length ? shared[i].trim() : '';
    } else {
      final t = _unescape(v ?? '').trim();
      final n = type == null || type == 'n' ? double.tryParse(t) : null;
      // 1.5E7 atau 87500.10000000001 dirapikan dulu.
      out[at] = n == null
          ? t
          : n == n.roundToDouble() && n.abs() < 1e15
          ? '${n.round()}'
          : n.abs() < 1e13
          ? n.toStringAsFixed(2)
          : t;
    }
  }
  return out;
}

// ---------------------------------------------------------------- PDF

/// Kata-kata yang sejajar.
class _Line {
  _Line(this.y, this.words);
  final double y;
  final List<PdfWord> words;
  double get size => words.fold(0, (s, w) => max(s, w.size));
  String get text => words.map((w) => w.text).join(' ');
}

List<_Line> _linesOf(List<PdfWord> words) {
  final sorted = [...words]..sort((a, b) => a.y.compareTo(b.y));
  final out = <_Line>[];
  for (final w in sorted) {
    if (w.text.trim().isEmpty) continue;
    if (out.isNotEmpty && w.y - out.last.y <= max(1.2, w.size * .28)) {
      out.last.words.add(w);
    } else {
      out.add(_Line(w.y, [w]));
    }
  }
  for (final l in out) {
    l.words.sort((a, b) => a.x0.compareTo(b.x0));
  }
  return out;
}

/// Potongan teks di satu baris: kata, tanggal utuh, atau nominal utuh
/// beserta tanda "Rp", "+", dan "DB"-nya.
class _Tok {
  _Tok(this.text, this.x0, this.x1, {this.money, this.date});
  final String text;
  final double x0, x1;
  final _Money? money;
  final _Date? date;
}

List<_Tok> _tokens(_Line l) {
  final w = l.words;
  final out = <_Tok>[];
  for (var i = 0; i < w.length;) {
    var used = 0;
    _Tok? tok;
    // Paling panjang empat kata: "- Rp 150.000 DB" atau "05 Des 2026".
    for (var n = min(4, w.length - i); n > 0 && tok == null; n--) {
      final part = w.sublist(i, i + n);
      var near = true;
      for (var k = 1; k < n; k++) {
        if (part[k].x0 - part[k - 1].x1 > part[k].size * 1.6) near = false;
      }
      if (!near) continue;
      final t = part.map((x) => x.text).join(' ');
      final d = _dateAt(t);
      if (d != null && d.end == t.length) {
        tok = _Tok(t, part.first.x0, part.last.x1, date: d);
      } else {
        // Dua angka berdampingan bukan satu nominal.
        final digits = part.where((x) => RegExp(r'\d').hasMatch(x.text));
        final m = digits.length == 1 ? _money(t, strict: true) : null;
        if (m != null) {
          // Posisi kolom ditentukan angkanya, bukan "DB" di belakangnya.
          tok = _Tok(t, part.first.x0, digits.first.x1, money: m);
        }
      }
      used = n;
    }
    if (tok == null) {
      tok = _Tok(w[i].text, w[i].x0, w[i].x1);
      used = 1;
    }
    out.add(tok);
    i += used;
  }
  return out;
}

class _Label {
  _Label(this.col, this.x0, this.x1);
  final _Col col;
  final double x0, x1;
}

/// Judul kolom mulai dari baris [i]; mengembalikan kolom dan baris isinya.
(List<_Label>, int)? _headerAt(List<_Line> lines, int i) {
  final stacks = <(double, double, List<String>)>[];
  void add(_Line l) {
    var x0 = 0.0, x1 = 0.0;
    final buf = <String>[];
    void flush() {
      if (buf.isEmpty) return;
      final k = stacks.indexWhere((s) => x0 < s.$2 && s.$1 < x1);
      if (k < 0) {
        stacks.add((x0, x1, [buf.join(' ')]));
      } else {
        final s = stacks[k];
        stacks[k] = (min(x0, s.$1), max(x1, s.$2), [...s.$3, buf.join(' ')]);
      }
      buf.clear();
    }

    for (final w in l.words) {
      if (buf.isNotEmpty && w.x0 - x1 > w.size * .45) flush();
      if (buf.isEmpty) x0 = w.x0;
      x1 = w.x1;
      buf.add(w.text);
    }
    flush();
  }

  _Col? meaning(List<String> t) => _colOf(t.join(' ')) ?? _colOf(t.first);
  bool complete() {
    final c = [for (final s in stacks) meaning(s.$3)];
    return _enough(c) && c.contains(_Col.memo);
  }

  if (lines[i].words.length > 24) return null;
  var end = i, done = false;
  for (var k = i; k < lines.length && k < i + 5; k++) {
    if (k > i && lines[k].y - lines[k - 1].y > lines[k].size * 1.9) break;
    final toks = _tokens(lines[k]);
    if (toks.any((t) => t.date != null || t.money != null)) break;
    if (done && !lines[k].words.any((w) => _colOf(w.text) != null)) break;
    add(lines[k]);
    end = k + 1;
    done = done || complete();
  }
  if (!done) return null;
  final labels = [
    for (final s in stacks)
      if (meaning(s.$3) != null) _Label(meaning(s.$3)!, s.$1, s.$2),
  ]..sort((a, b) => a.x0.compareTo(b.x0));
  return (labels, end);
}

/// Satu transaksi di halaman, sebelum keterangannya dikumpulkan.
class _Anchor {
  _Anchor(this.line, this.date, this.nums);
  final int line;
  final _Date date;
  final Map<_Col, _Tok> nums;
}

final _pageEnd = RegExp(
  r'^(bersambung|halaman \d|page \d|saldo (awal|akhir) ?:|mutasi (cr|db) ?:|total\b|sub ?total|disclaimer|catatan ?:|dokumen ini|this (document|statement))',
  caseSensitive: false,
);

/// Membaca kata-kata PDF. Bila judul kolomnya tidak ketemu, dibaca per baris.
Statement parseStatementPages(List<List<PdfWord>> pages, {DateTime? today}) {
  final all = [for (final p in pages) _linesOf(p)];
  final texts = [
    for (final p in all)
      for (final l in p) l.text,
  ];
  final years = _Years.of(texts, today);
  final drafts = <_Draft>[];
  List<_Label>? labels;
  double? dateX;
  var headerText = '', footerText = '';
  bool? centered;
  for (final lines in all) {
    var top = 0;
    for (var i = 0; i < lines.length; i++) {
      final h = _headerAt(lines, i);
      if (h == null) continue;
      if (labels == null) {
        headerText = [for (final l in lines.take(i)) l.text].join('\n');
        footerText = [
          for (final l in lines.skip(max(i, lines.length - 4))) l.text,
        ].join('\n');
      }
      labels = h.$1;
      top = h.$2;
      break;
    }
    if (labels == null) continue;
    final page = _readPage(lines, top, labels, dateX, centered);
    drafts.addAll(page.$1);
    dateX ??= page.$2;
    centered ??= page.$3;
  }
  final s = _finish(drafts, years, header: headerText, footer: footerText);
  if (s.rows.isNotEmpty) return s;
  return _parseLines(texts, years);
}

(List<_Draft>, double?, bool?) _readPage(
  List<_Line> lines,
  int top,
  List<_Label> labels,
  double? dateX,
  bool? centered,
) {
  final toks = [for (final l in lines) _tokens(l)];
  final memo = labels.firstWhere((l) => l.col == _Col.memo);
  const numeric = {_Col.debit, _Col.credit, _Col.amount, _Col.balance};
  final nums = labels.where((l) => numeric.contains(l.col)).toList();
  final numLeft = nums.map((l) => l.x0).reduce(min);

  // Kolom tanggal: posisi kiri yang paling sering dipakai tanggal.
  final starts = <double, int>{};
  for (var i = top; i < lines.length; i++) {
    for (final t in toks[i]) {
      if (t.date == null || t.x0 >= numLeft || t.x0 > memo.x1) continue;
      final k = starts.keys.where((x) => (x - t.x0).abs() < 7).firstOrNull;
      starts[k ?? t.x0] = (starts[k] ?? 0) + 1;
    }
  }
  if (starts.isNotEmpty) {
    final best = starts.values.reduce(max);
    dateX ??= starts.keys.where((k) => starts[k]! * 2 > best).reduce(min);
  }
  if (dateX == null) return (const [], null, null);

  final dates = <(int, _Tok)>[];
  final rows = <(int, Map<_Col, _Tok>)>[];
  for (var i = top; i < lines.length; i++) {
    final cells = <_Col, _Tok>{};
    for (final t in toks[i]) {
      if (t.date != null && (t.x0 - dateX).abs() < 9) dates.add((i, t));
      if (t.x1 < numLeft - 5 || t.x0 <= memo.x0 + 3) continue;
      // Angka polos seperti "0" atau "-" juga isi kolom nominal.
      final m =
          t.money ??
          (RegExp(r'^\d{1,9}$').hasMatch(t.text) ? _money(t.text) : null);
      if (m == null) continue;
      double dist(_Label l) => [
        (t.x0 - l.x0).abs(),
        (t.x1 - l.x1).abs(),
        ((t.x0 + t.x1 - l.x0 - l.x1) / 2).abs(),
      ].reduce(min);
      final near = labels.reduce((a, b) => dist(b) < dist(a) ? b : a);
      if (!numeric.contains(near.col)) continue;
      cells.putIfAbsent(near.col, () => _Tok(t.text, t.x0, t.x1, money: m));
    }
    if (cells.isNotEmpty) rows.add((i, cells));
  }

  // Pasangkan baris angka dengan tanggalnya: sebaris, atau yang terdekat
  // (Mandiri dan BRI menaruh nominal di tengah sel yang beberapa baris).
  final anchors = <_Anchor>[];
  final taken = <int>{};
  for (final (i, cells) in rows) {
    var best = -1;
    for (var k = 0; k < dates.length; k++) {
      if (taken.contains(k)) continue;
      final gap = (lines[dates[k].$1].y - lines[i].y).abs();
      if (gap > lines[i].size * 2.2) continue;
      if (best < 0 || gap < (lines[dates[best].$1].y - lines[i].y).abs()) {
        best = k;
      }
    }
    final date = best >= 0
        ? dates[best].$2.date
        : cells.keys.any((c) => c != _Col.balance) &&
              !_notTxn.hasMatch(lines[i].text) &&
              toks[i].any((t) => t.money == null && t.x0 >= memo.x0 - 40)
        // Tanggal hanya ditulis sekali untuk beberapa transaksi.
        ? dates.where((d) => d.$1 < i).lastOrNull?.$2.date
        : null;
    if (date == null) continue;
    if (best >= 0) taken.add(best);
    anchors.add(_Anchor(i, date, cells));
  }
  if (anchors.isEmpty) return (const [], dateX, centered);

  // Teks keterangan di baris [i], tanpa tanggal, jam, dan nominal.
  final others = labels.where(
    (l) =>
        l.col == _Col.other ||
        l.col == _Col.mark ||
        l.col == _Col.date && l.x0 > dateX! + 30,
  );
  final dateEnd = dates.map((d) => d.$2.x1).fold<double>(dateX, max);
  String memoOf(int i) => [
    for (final t in toks[i])
      if (t.x0 > min(dateEnd, memo.x0) - 2 &&
          !(t.date != null && (t.x0 - dateX!).abs() < 9) &&
          !(t.x0 < memo.x0 - 2 &&
              t.x0 < dateEnd + 12 &&
              RegExp(r'^([\d:.]+|WIB|WITA|WIT)$').hasMatch(t.text)) &&
          !(t.x1 >= numLeft - 5 &&
              t.x0 > memo.x0 + 3 &&
              (t.money != null ||
                  _markOf(t.text) != null ||
                  RegExp(r'^[\d\-]{1,9}$').hasMatch(t.text))) &&
          !(t.x0 > memo.x0 + 3 &&
              RegExp(r'^[\d/.-]+$').hasMatch(t.text) &&
              others.any((l) => t.x0 < l.x1 + 4 && l.x0 - 4 < t.x1)))
        t.text,
  ].join(' ');
  final memos = {for (var i = top; i < lines.length; i++) i: memoOf(i)};

  // Keterangan yang mulai di atas baris nominal berarti selnya rata tengah.
  final first = anchors.first.line;
  final above = [
    for (var i = top; i < first; i++)
      if (memos[i]!.isNotEmpty) i,
  ];
  centered ??= above.isNotEmpty && !_notTxn.hasMatch(memos[above.last]!);
  int stopAfter(int from, int until) {
    var last = from;
    for (var i = from + 1; i < until; i++) {
      if (lines[i].y - lines[last].y > lines[i].size * 2.6) break;
      if (_pageEnd.hasMatch(lines[i].text)) break;
      last = i;
    }
    return last;
  }

  final spans = [for (final a in anchors) (a.line, a.line)];
  if (centered) {
    var from = first;
    for (var i = first - 1; i >= top; i--) {
      if (lines[from].y - lines[i].y > lines[i].size * 2.6) break;
      from = i;
    }
    spans[0] = (from, first);
    for (var k = 0; k + 1 < anchors.length; k++) {
      var cut = anchors[k].line, widest = -1.0;
      for (var i = anchors[k].line; i < anchors[k + 1].line; i++) {
        final g = lines[i + 1].y - lines[i].y;
        if (g > widest + .5) {
          widest = g;
          cut = i;
        }
      }
      spans[k] = (spans[k].$1, cut);
      spans[k + 1] = (cut + 1, anchors[k + 1].line);
    }
    final z = anchors.length - 1;
    spans[z] = (spans[z].$1, stopAfter(anchors[z].line, lines.length));
  } else {
    for (var k = 0; k < anchors.length; k++) {
      final until = k + 1 < anchors.length ? anchors[k + 1].line : lines.length;
      // Baris bertanggal tanpa nominal (mis. saldo awal) memulai baris baru.
      final cut = dates
          .where((d) => d.$1 > anchors[k].line && d.$1 < until)
          .map((d) => d.$1)
          .fold(until, min);
      spans[k] = (anchors[k].line, stopAfter(anchors[k].line, cut));
    }
  }

  final drafts = <_Draft>[];
  for (var k = 0; k < anchors.length; k++) {
    final a = anchors[k];
    final (from, to) = spans[k];
    (int, int, int)? time;
    for (var i = from; i <= to && time == null; i++) {
      time = _timeIn(
        [
          for (final t in toks[i])
            if (t.x0 < max(memo.x0, dateEnd) + 2) t.text,
        ].join(' '),
      );
    }
    _Money? m(_Col c) => a.nums[c]?.money;
    final amount = m(_Col.amount);
    drafts.add(
      _Draft(
        a.date,
        _midnight(time),
        [
          for (var i = from; i <= to; i++)
            if (memos[i]!.isNotEmpty) memos[i]!,
        ].join(' '),
        m(_Col.debit)?.cents,
        m(_Col.credit)?.cents,
        amount,
        amount?.mark ?? _rowMark(toks[a.line], labels),
        m(_Col.balance) == null ? null : _balance(a.nums[_Col.balance]!.text),
      ),
    );
  }
  return (drafts, dateX, centered);
}

/// Kolom D/K tersendiri.
String? _rowMark(List<_Tok> toks, List<_Label> labels) {
  final l = labels.where((x) => x.col == _Col.mark).firstOrNull;
  if (l == null) return null;
  for (final t in toks) {
    if (t.x0 < l.x1 + 6 && l.x0 - 6 < t.x1 && _markOf(t.text) != null) {
      return _markOf(t.text);
    }
  }
  return null;
}

// ---------------------------------------------------------------- teks bebas

final _moneyInText = RegExp(
  r'(?<![\w./:,-])(?:[+\-\u2212\u2013]\s?)?(?:(?:Rp\.?|IDR)\s?[+\-\u2212\u2013]?\s?\d+(?:[.,]\d{3})*(?:[.,]\d{2})?|\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{2})?|\d+[.,]\d{2})(?![\d/:]|[.,]\d)(?:\s?(?:DB|CR|DR|KR|D|K)\b)?',
  caseSensitive: false,
);

/// Teks tanpa posisi kolom: hasil salin dari aplikasi bank atau PDF tanpa
/// judul kolom. Setiap baris yang memuat nominal adalah satu transaksi.
Statement _parseLines(List<String> lines, _Years years) {
  final info = <(String, _Date?, List<_Money>, String)>[];
  for (final raw in lines) {
    var l = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    // Nomor urut di depan tanggal.
    var d = _dateAt(l);
    if (d == null) {
      final no = RegExp(
        r'^(\d{1,4}[.)]?|sen\w*|sel\w*|rab\w*|kam\w*|jum\w*|sab\w*|min\w*|mon\w*|tue\w*|wed\w*|thu\w*|fri\w*|sat\w*|sun\w*|hari ini|kemarin),? ',
        caseSensitive: false,
      ).firstMatch(l);
      if (no != null) d = _dateAt(l.substring(no.end));
      if (d != null) l = l.substring(no!.end);
    }
    var rest = d == null ? l : l.substring(d.end);
    final ms = <_Money>[];
    rest = rest.replaceAllMapped(_moneyInText, (m) {
      final v = _money(m[0]!, strict: true);
      if (v == null) return m[0]!;
      ms.add(v);
      return ' ';
    });
    info.add((l, d, ms, rest.replaceAll(RegExp(r'\s+'), ' ').trim()));
  }
  bool txn((String, _Date?, List<_Money>, String) x) =>
      x.$3.any((m) => m.cents != 0) && !_notTxn.hasMatch(x.$4);
  final withDate = info.where((x) => x.$2 != null && txn(x)).length;
  final loose = info.where((x) => x.$2 == null && txn(x)).length;
  // Tanggal dan nominal sebaris: baris lanjutannya ada di bawah. Selain itu
  // tanggal adalah judul kelompok, dan nama transaksinya di atas nominal.
  final below = withDate > 0 && withDate * 2 >= loose;
  final counts = [
    for (final x in info)
      if (txn(x) && (!below || x.$2 != null)) x.$3.length,
  ];
  final columns = counts.isEmpty
      ? 1
      : (counts..sort())[counts.length ~/ 2].clamp(1, 3);

  final drafts = <_Draft>[];
  _Date? day;
  var pending = <String>[];
  final before = <String>[];
  for (var i = 0; i < info.length; i++) {
    final x = info[i];
    if (x.$2 != null) day = x.$2;
    if (day == null || (below && x.$2 == null) || !txn(x)) {
      if (x.$2 == null && x.$3.isEmpty && x.$4.isNotEmpty) pending.add(x.$4);
      if (x.$2 != null) pending = [if (x.$4.isNotEmpty) x.$4];
      if (day == null) before.add(x.$1);
      continue;
    }
    final memo = [if (!below) ...pending, x.$4];
    pending = [];
    if (below) {
      for (var k = i + 1; k < info.length; k++) {
        final y = info[k];
        if (y.$2 != null || y.$1.isEmpty || _pageEnd.hasMatch(y.$1)) break;
        memo.add(y.$1);
      }
    }
    final n = x.$3;
    int? debit, credit;
    _Money? amount;
    final bal = columns >= 2 && n.length >= 2 ? n.last.cents : null;
    if (columns == 3 && n.length >= 3) {
      debit = n[n.length - 3].cents;
      credit = n[n.length - 2].cents;
      if (debit != 0 && credit != 0) debit = credit = null;
    }
    if (debit == null && credit == null) {
      amount = n[bal == null ? n.length - 1 : n.length - 2];
    }
    final text = memo.join(' ');
    drafts.add(
      _Draft(
        day,
        _timeIn(text),
        text.replaceAll(_clock, ' '),
        debit,
        credit,
        amount,
        amount?.mark,
        bal,
      ),
    );
  }
  return _finish(drafts, years, header: before.join('\n'));
}

final _clock = RegExp(
  r'(?<!\d)\d{1,2}:\d{2}(:\d{2})?( ?(WIB|WITA|WIT))?\b',
  caseSensitive: false,
);

// ---------------------------------------------------------------- keterangan

const _keepUpper = {
  'ATM', 'BCA', 'BRI', 'BNI', 'BSI', 'BTN', 'PLN', 'PDAM', 'QRIS', 'KRL', //
  'MRT', 'LRT', 'SPBU', 'BPJS', 'PT', 'CV', 'UD', 'TBK', 'OVO', 'DANA', 'KFC',
  'XL', 'PBB', 'SPP', 'KPR', 'EDC', 'CIMB', 'OCBC', 'RS', 'SMS', 'BBM', 'UKT',
  'HP', 'TV', 'II', 'III',
};

/// Keterangan bank yang enak dibaca: kode referensi dibuang, huruf besar
/// semua dirapikan. Aslinya tetap disimpan terpisah.
String cleanMemo(String raw) {
  var s = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  final original = s;
  void cut(String re, [String to = ' ']) => s = s
      .replaceAll(RegExp(re, caseSensitive: false), to)
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  cut(r'\b\d{4}/[A-Z]{3,}/[A-Z0-9]+'); // 0212/FTSCY/WS95051
  cut(r'\btgl ?:? ?\d{1,2}/\d{1,2}\b|\btanggal ?: ?\d{1,2}/\d{1,2}\b');
  cut(r'\b(qrc?|qris)\s?\d{3}\b', ' ');
  cut(
    r'(?<!\S)\d{4,}[.,]\d{2}(?!\S)|(?<!\S)0{3,}[.,]0{2}|(?<!\S)0{3,}(?!\S)',
  ); // 150000.00
  cut(r'\b(ref|no\.? ?ref|trx ?id|rrn|trace)[ .:#]*[A-Z0-9]*\d[A-Z0-9]*\b');
  cut(r'(?<!\S)[A-Z]{0,6}\d[\dA-Z/_-]*\d{6,}[A-Z0-9]*(?!\S)');
  cut(r'(?<!\S)\d{7,}(?!\S)');
  // Awalan yang hanya menyebut saluran bank.
  cut(r'^trsf e-?banking (db|cr)\b', 'Transfer');
  cut(
    r'^(bi-?fast|switching|kliring|rtgs|llg) (db|cr|kr)\b( (transfer|biaya txn))?( (ke|dr|dari) \d{3})?',
    'Transfer',
  );
  cut(r'^Transfer( \d{1,2}/\d{1,2})?( ?\d{5}\b/?)?( - )?', 'Transfer ');
  cut(r'^kr otomatis( (llg|rtgs)(-\w+)?)?', 'Transfer masuk');
  cut(
    r'^(kartu debit|transaksi debit|debit domestik|pembayaran debit)\b(?=.*\S)',
  );
  cut(r'^tarikan atm( \d{1,2}/\d{1,2})?', 'Tarik tunai ATM');
  cut(r'^setoran tunai( \d{1,2}/\d{1,2})?', 'Setor tunai');
  cut(r'^biaya adm\b\.?', 'Biaya admin');
  cut(r'\b(db|cr)$');
  cut(r'^[\s:;,/|.-]+|[\s:;,/|-]+$', '');
  if (s.length < 3) return original;
  return s.replaceAllMapped(RegExp(r"[A-Za-z][A-Za-z']*"), (m) {
    final w = m[0]!;
    if (w.length < 2 ||
        w != w.toUpperCase() ||
        _keepUpper.contains(w) ||
        // Singkatan tanpa huruf hidup: KFC, BSM, SPBU punya daftar sendiri.
        w.length < 5 && !RegExp('[AIUEO]').hasMatch(w)) {
      return w;
    }
    return w[0] + w.substring(1).toLowerCase();
  });
}
