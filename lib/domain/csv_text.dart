/// Membaca CSV dari aplikasi lain: baris, tanggal, dan jumlahnya.
library;

import '../data/models.dart';

final _quoted = RegExp('"[^"]*"');

/// Baris impor yang belum tercatat: hari, jenis, nominal, dompet, dan
/// catatannya berbeda dari semua yang ada di [have]. Dua belanja kembar di
/// berkas hanya dianggap sudah ada bila yang tercatat juga dua.
List<Txn> notRecorded(List<Txn> incoming, Iterable<Txn> have) {
  Object key(Txn t, [int? part]) => (
    dayOf(t.occurredAt),
    t.kind,
    part ?? t.amount,
    t.accountId,
    t.memo.trim().toLowerCase(),
  );
  final want = {for (final t in incoming) key(t)};
  final left = <Object, int>{};
  for (final t in have) {
    if (t.deleted) continue;
    final k = key(t);
    if (want.contains(k)) left[k] = (left[k] ?? 0) + 1;
    // Hasil ekspor menulis catatan yang dibagi per kategori.
    for (final x in t.splits) {
      final p = key(t, x.amount);
      if (want.contains(p)) left[p] = (left[p] ?? 0) + 1;
    }
  }
  return incoming.where((t) {
    final k = key(t);
    final n = left[k] ?? 0;
    if (n > 0) left[k] = n - 1;
    return n == 0;
  }).toList();
}

/// Memecah CSV (koma, titik koma, atau tab). Sel berkutip boleh memuat pemisah
/// dan baris baru, seperti hasil ekspor aplikasi ini sendiri.
List<List<String>> parseCsv(String text) {
  final lines = text
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n');
  // Mutasi bank sering diawali beberapa baris nama dan nomor rekening, jadi
  // pemisah kolom dipilih dari banyak baris, bukan baris pertama saja.
  final some = lines.where((l) => l.trim().isNotEmpty).take(40).toList();
  int score(String sep) {
    final n = [
      for (final l in some) sep.allMatches(l.replaceAll(_quoted, '')).length,
    ];
    return n.fold(0, (s, x) => s + x);
  }

  final sep = [';', '\t', ','].reduce((a, b) => score(b) > score(a) ? b : a);
  // Kutip yang tidak ditutup jangan sampai menelan sisa berkas: baca per baris.
  return _csvRows(lines.join('\n'), sep) ??
      [for (final l in lines) ...?_csvRows(l, sep, strict: false)];
}

/// Membuang tanda petik pengaman rumus yang ditambahkan `csvEscape`.
String _unguard(String s) =>
    RegExp(r"^'[=+\-@]").hasMatch(s) ? s.substring(1) : s;

/// Null bila [strict] dan ada tanda kutip yang tidak ditutup.
List<List<String>>? _csvRows(String text, String sep, {bool strict = true}) {
  final rows = <List<String>>[];
  var cells = <String>[];
  final buf = StringBuffer();
  var q = false, blank = true;
  void endRow() {
    cells.add(_unguard(buf.toString().trim()));
    buf.clear();
    if (!blank) rows.add(cells);
    cells = [];
    blank = true;
  }

  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (ch == '\n' && !q) {
      endRow();
      continue;
    }
    if (blank && ch.trim().isNotEmpty) blank = false;
    if (ch == '"') {
      if (q && i + 1 < text.length && text[i + 1] == '"') {
        buf.write('"');
        i++;
      } else {
        q = !q;
      }
    } else if (ch == sep && !q) {
      cells.add(_unguard(buf.toString().trim()));
      buf.clear();
    } else {
      buf.write(ch);
    }
  }
  if (q && strict) return null;
  endRow();
  return rows;
}

/// Tanggal yang benar-benar ada, atau null (31/02 jangan bergeser ke Maret).
DateTime? _realDate(int y, int m, int d) {
  final t = DateTime(y, m, d);
  return t.month == m && t.day == d ? t : null;
}

/// Tanggal dari format umum mutasi bank: 2026-12-05, 2026/12/05, 20261205,
/// 05/12/2026, 05-12-26, 05 Des 2026, 05-Des-26. Tanpa tahun ("28/12") dibaca
/// sebagai tanggal terakhir yang sudah lewat menurut [now].
DateTime? parseLooseDate(String s, {DateTime? now}) {
  s = s.trim();
  final iso =
      RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?!\d)').firstMatch(s) ??
      RegExp(r'^(20\d{2})(\d{2})(\d{2})(?!\d)').firstMatch(s);
  if (iso != null) {
    return _realDate(
      int.parse(iso[1]!),
      int.parse(iso[2]!),
      int.parse(iso[3]!),
    );
  }
  // Tidak diikuti angka lagi, supaya nominal "12.100" bukan 12 Oktober.
  final dmy = RegExp(
    r'^(\d{1,2})[/.-](\d{1,2})(?:[/.-](\d{4}|\d{2}))?(?!\d|[.]\d)',
  ).firstMatch(s);
  if (dmy != null) {
    final today = now ?? DateTime.now();
    var y = dmy[3] == null ? today.year : int.parse(dmy[3]!);
    if (y < 100) y += 2000;
    final d = int.parse(dmy[1]!), m = int.parse(dmy[2]!);
    // "12/25/2026" hanya masuk akal sebagai bulan/tanggal (gaya Amerika).
    DateTime? at(int y) =>
        m > 12 && d <= 12 ? _realDate(y, d, m) : _realDate(y, m, d);
    final res = at(y);
    // Mutasi Desember yang diimpor di bulan Januari milik tahun lalu.
    return dmy[3] == null &&
            res != null &&
            res.isAfter(today.add(const Duration(days: 7)))
        ? at(y - 1)
        : res;
  }
  const bulan = [
    'jan',
    'feb',
    'mar',
    'apr',
    'mei',
    'jun',
    'jul',
    'agu',
    'sep',
    'okt',
    'nov',
    'des',
  ];
  const month = [
    'jan',
    'feb',
    'mar',
    'apr',
    'may',
    'jun',
    'jul',
    'aug',
    'sep',
    'oct',
    'nov',
    'dec',
  ];
  final txt = RegExp(
    r"^(\d{1,2})[\s/.-]+([A-Za-z]{3})[A-Za-z]{0,6}[\s/.,'-]+(\d{4}|\d{2})(?!\d)",
  ).firstMatch(s);
  if (txt != null) {
    final k = txt[2]!.toLowerCase();
    var mi = bulan.indexOf(k);
    if (mi < 0) mi = month.indexOf(k);
    if (k == 'agt' || k == 'ags') mi = 7;
    if (mi >= 0) {
      final y = int.parse(txt[3]!);
      return _realDate(y < 100 ? 2000 + y : y, mi + 1, int.parse(txt[1]!));
    }
  }
  return null;
}

/// Nominal dari teks mutasi: "1.250.000", "-25,000.00", "25000 DB", "(15.000)".
int? parseLooseAmount(String s) {
  var t = s.trim().replaceAll(RegExp('[\u2212\u2012\u2013]'), '-');
  if (t.isEmpty) return null;
  final neg =
      // "-25.000", "Rp -25.000", dan "25.000-" (bukan "25.000,-").
      RegExp(r'^([A-Za-z]{1,3}\.?\s*)?-').hasMatch(t) ||
      RegExp(r'\d\s*-$').hasMatch(t) ||
      RegExp(r'\([^)]*\d[^)]*\)$').hasMatch(t) ||
      // "25000 DB" maupun "25000DB".
      RegExp(r'(?<![A-Za-z])(DB|D|DR)\b', caseSensitive: false).hasMatch(t);
  t = t.replaceAll(RegExp(r'[^0-9.,]'), '');
  if (t.isEmpty) return null;
  final v = wholeRupiah(t);
  if (v == null) return null;
  return neg ? -v : v;
}

/// Angka berpemisah ("1.250,50", "1,250.50", "25.000") jadi rupiah utuh.
/// Desimal 1–2 angka di akhir adalah sen dan dibulatkan (",50" naik, ",49"
/// turun), sama di catat cepat, impor CSV, struk, dan notifikasi bank.
int? wholeRupiah(String raw) {
  final m = RegExp(r'^(.*)[.,](\d{1,2})$').firstMatch(raw);
  final whole = int.tryParse((m?[1] ?? raw).replaceAll(RegExp('[.,]'), ''));
  if (whole == null) return null;
  final cents = m == null ? 0 : int.parse(m[2]!.padRight(2, '0'));
  return whole + (cents >= 50 ? 1 : 0);
}
