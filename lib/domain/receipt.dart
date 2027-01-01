/// Membaca hasil OCR struk: total, tanggal, nama toko, dan barangnya.
library;

import 'dart:math';

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'auto_rule.dart';
import 'csv_text.dart' show wholeRupiah;
import 'quick_entry.dart';

class ReceiptGuess {
  ReceiptGuess({
    this.total,
    this.date,
    this.merchant = '',
    this.time,
    this.payment,
    this.tax,
    this.discount,
  });
  final int? total;
  final DateTime? date;
  final String merchant;

  /// Jam belanja, bila tercetak.
  final ({int hour, int minute})? time;

  /// Cara bayar yang tercetak, mis. "QRIS", "GoPay", "Debit BCA", "Tunai".
  final String? payment;

  /// Pajak (PPN atau PB1) dan layanan, serta potongan harga, bila tercetak.
  final int? tax, discount;
}

/// Jam belanja: dari baris yang juga menyebut tanggal atau kata jam/waktu.
({int hour, int minute})? _findTime(List<String> lines) {
  final re = RegExp(r'(?<!\d)([01]?\d|2[0-3])[:.]([0-5]\d)(?::[0-5]\d)?(?!\d)');
  ({int hour, int minute})? loose;
  for (final l in lines) {
    final low = l.toLowerCase();
    if (_otherDate.hasMatch(low)) continue;
    final dated =
        _datesIn(l).isNotEmpty ||
        RegExp(r'\b(jam|waktu|time|pukul)\b').hasMatch(low);
    // Titik hanya dipercaya di baris bertanggal: "12.500" biasanya harga.
    // Titik dua lebih dulu: "29.12.26-14:32" memuat tanggal bertitik.
    final ms = re.allMatches(l).toList()
      ..sort(
        (a, b) => (a[0]!.contains(':') ? 0 : 1) - (b[0]!.contains(':') ? 0 : 1),
      );
    for (final m in ms) {
      if (!m[0]!.contains(':') && (!dated || _datesIn(m[0]!).isNotEmpty)) {
        continue;
      }
      // Bagian dari tanggal bertitik ("29.12.26"), bukan jam.
      final before = m.start > 0 ? l[m.start - 1] : '';
      final after = m.end < l.length ? l[m.end] : '';
      if (!m[0]!.contains(':') && (before == '.' || after == '.')) continue;
      final t = (hour: int.parse(m[1]!), minute: int.parse(m[2]!));
      if (dated) return t;
      loose ??= t;
    }
  }
  return loose;
}

/// Cara bayar, dari yang paling khusus.
const _payments = [
  ('qris', 'QRIS'),
  ('gopay', 'GoPay'),
  ('go-pay', 'GoPay'),
  ('ovo', 'OVO'),
  ('dana', 'DANA'),
  ('shopeepay', 'ShopeePay'),
  ('linkaja', 'LinkAja'),
  ('flazz', 'Flazz'),
  ('e-money', 'e-Money'),
  ('emoney', 'e-Money'),
  ('brizzi', 'Brizzi'),
  ('tapcash', 'TapCash'),
  ('kartu kredit', 'Kartu kredit'),
  ('credit card', 'Kartu kredit'),
  ('debit', 'Debit'),
  ('edc', 'Debit'),
  ('tunai', 'Tunai'),
  ('cash', 'Tunai'),
];

const _payBanks = [
  'bca',
  'bri',
  'bni',
  'mandiri',
  'bsi',
  'btn',
  'cimb',
  'danamon',
  'permata',
  'mega',
  'ocbc',
  'jago',
];

String? _findPayment(List<String> low) {
  for (final (word, label) in _payments) {
    for (final l in low) {
      if (!RegExp('(?<![a-z])${RegExp.escape(word)}(?![a-z])').hasMatch(l)) {
        continue;
      }
      // "Tunai" dan "Kembali" ada di struk tunai; "dana" bisa kata biasa.
      if (word == 'dana' &&
          !RegExp(r'\bdana\b.*\d|bayar|pembayaran|payment').hasMatch(l)) {
        continue;
      }
      if (label == 'Debit' || label == 'Kartu kredit') {
        for (final b in _payBanks) {
          if (RegExp('(?<![a-z])$b(?![a-z])').hasMatch(l)) {
            return '$label ${b.toUpperCase()}';
          }
        }
      }
      return label;
    }
  }
  return null;
}

/// Jumlah di baris yang cocok dengan [re], dijumlahkan.
int? _sumOf(List<String> lines, List<String> low, RegExp re) {
  var sum = 0;
  var any = false;
  // Baris ringkasan ("Total diskon", "Anda hemat") sudah memuat potongan per
  // barang di atasnya, jadi dipakai sendiri supaya tidak terhitung dua kali.
  for (final (i, l) in low.indexed) {
    if (re.hasMatch(l) &&
        RegExp(r'\btotal\b|\banda\b|\bjumlah\b').hasMatch(l)) {
      final v = _amountIn(lines[i]);
      if (v != null && v > 0) return v;
    }
  }
  for (final (i, l) in low.indexed) {
    if (!re.hasMatch(l)) continue;
    // Baris "DPP" atau "termasuk" hanya menerangkan, bukan tambahan.
    if (RegExp(r'\bdpp\b|termasuk|incl').hasMatch(l)) continue;
    final v = _amountIn(lines[i]);
    if (v == null || v <= 0) continue;
    sum += v;
    any = true;
  }
  return any ? sum : null;
}

/// Angka uang: ribuan bertitik atau berkoma, boleh dengan sen di belakangnya.
final _num = RegExp(
  r'(?<!\d|\d[.,])(\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{2})?|\d{4,9}(?:[.,]\d{2})?)(?![\d%]|[.,]\d)',
);

/// Huruf yang sering tertukar dengan angka, dan spasi di tengah nominal.
final _spacedNumber = RegExp(r'(\d) ?([.,]) ?(?=\d{3}(?!\d))');
final _mixedNumber = RegExp(
  r'(?<![A-Za-z0-9])(?=[^ ]*\d)[\dOoIil|SB]{1,3}(?:[.,][\dOoIil|SB]{3})+(?![A-Za-z0-9])',
);
final _dashed = RegExp(
  r'(total\D{0,12}\d{1,3})-(?=\d{3}(?!\d))',
  caseSensitive: false,
);
final _lastZero = RegExp(r'(?<=\d[.,]\d\d)[eoOQD](?![A-Za-z0-9])');
final _zeroInWord = RegExp(
  '(?<=[A-Za-z]{2})0(?=[A-Za-z])|(?<=[A-Za-z])0(?=[A-Za-z]{2})',
);

/// Membetulkan salah baca yang umum: "94.9OO" menjadi "94.900", "T0TAL"
/// menjadi "TOTAL", "27 .500" menjadi "27.500".
String cleanReceiptText(String text) => text
    .replaceAll('×', 'x')
    .replaceAllMapped(
      _mixedNumber,
      (m) => m[0]!
          .replaceAll(RegExp('[Oo]'), '0')
          .replaceAll(RegExp('[Iil|]'), '1')
          .replaceAll('S', '5')
          .replaceAll('B', '8'),
    )
    .replaceAll(_lastZero, '0')
    .replaceAllMapped(_dashed, (m) => '${m[1]}.')
    .replaceAllMapped(_spacedNumber, (m) => '${m[1]}${m[2]}')
    .replaceAllMapped(_zeroInWord, (m) {
      // Ikut besar kecilnya huruf di sebelah kirinya.
      final before = m.input[m.start - 1];
      return before == before.toUpperCase() ? 'O' : 'o';
    });

/// Kata kunci yang salah baca satu huruf (dua untuk kata panjang) ("TOTAI", "KEMBAL1") tetap dikenali.
const _words = [
  'total', 'subtotal', 'tunai', 'kembali', 'kembalian', 'jumlah', //
  'belanja', 'diskon', 'pembayaran', 'tagihan', 'grand', 'grandtotal', 'subttl',
];

bool _near(String a, String b) {
  final slack = b.length >= 8 ? 2 : 1;
  if ((a.length - b.length).abs() > slack) return false;
  var i = 0;
  while (i < a.length && i < b.length && a[i] == b[i]) {
    i++;
  }
  var j = 0;
  while (j < a.length - i &&
      j < b.length - i &&
      a[a.length - 1 - j] == b[b.length - 1 - j]) {
    j++;
  }
  return a.length - i - j <= slack && b.length - i - j <= slack;
}

String _keyText(String line) => line
    .toLowerCase()
    .replaceAllMapped(RegExp('[a-z][a-z0-9]{3,}'), (m) {
      final w = m[0]!;
      if (_words.contains(w)) return w;
      return _words.firstWhere((k) => _near(w, k), orElse: () => w);
    })
    .replaceFirst(_likeSub, 'sub total');

/// "Cub Total", "SUS TOTAL": subtotal yang huruf depannya salah baca.
final _likeSub = RegExp(r'\b(?:s[a-z0-9]{2}|[a-z0-9]ub)\W{1,2}total');

/// Kata kunci total, dari yang paling meyakinkan.
const _totalKeys = [
  'grand total',
  'total bayar',
  'total pembayaran',
  'total yang dibayar',
  'jumlah bayar',
  'jumlah pembayaran',
  'total tagihan',
  'harus dibayar',
  'amount due',
  'total belanja',
  'total harga',
  'total transaksi',
  'total',
  'jumlah',
  'tagihan',
  'netto',
  'nominal',
  // "Total (termasuk PPN)", "Total debit": dipakai bila tidak ada yang lebih
  // jelas di atas.
  _looseTotal,
  _beforeTax,
  'subtotal',
  'sub total',
  'subttl',
];

const _looseTotal = 'total ', _beforeTax = 'harga jual';

/// Baris "total ..." yang jelas bukan jumlah belanja.
const _neverTotal = [
  'diskon', 'disc', 'hemat', 'poin', 'point', 'kembali', 'saldo', 'sisa', //
];

const _notTotal = [
  'kembali',
  'kembalian',
  'change',
  'tunai',
  'cash',
  'diskon',
  'disc',
  'hemat',
  'ppn',
  'dpp',
  'pajak',
  'tax',
  'qty',
  'item',
  'poin',
  'point',
  'saldo',
  'debit',
  'kartu',
];

/// Baris yang angkanya bukan uang.
final _notMoney = RegExp(
  r'\b(?:telp|tel|tlp|phone|hp|wa|npwp|no|kasir|trx|id|member|call|sms|fax|'
  r'kode|ref|rrn|stan|mid|tid|approval|invoice|order|bon|struk|jl|jalan)\b',
);

int? _amountIn(String line) {
  int? best;
  for (final v in _amountsIn(line)) {
    if (v >= 100 && (best == null || v > best)) best = v;
  }
  return best;
}

Iterable<int> _amountsIn(String line) => [
  for (final m in _num.allMatches(line)) _int(m[1]!),
];

final _dates = [
  RegExp(r'(?<!\d|\d\.)(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?=\D|\d\d:|$)'),
  RegExp(
    r'(?<!\d|\d\.)(\d{1,2})\s?[/.-]\s?(\d{1,2})\s?[/.-]\s?(\d{4})(?=\D|\d\d:|$)',
  ),
  RegExp(
    r'(?<!\d|\d\.)(\d{1,2}) ?[/.-] ?(\d{1,2}) ?[/.-] ?(\d{2})(?=\D|\d\d:|$)',
  ),
  RegExp(
    r"(?<!\d)(\d{1,2})[\s/.'-]{0,2}([a-z]{3,9})\.?[\s/.,'-]{0,2}(\d{4}|\d{2})(?=\D|\d\d:|$)",
    caseSensitive: false,
  ),
  RegExp(
    r'\b([a-z]{3,9})\.?\s?(\d{1,2}),?\s?(\d{4})(?=\D|\d\d:|$)',
    caseSensitive: false,
  ),
];

DateTime? _real(int y, int m, int d) {
  if (y < 100) y += 2000;
  if (y <= 2000 || y >= 2100 || m < 1 || m > 12 || d < 1) return null;
  final x = DateTime(y, m, d);
  return x.month == m && x.day == d ? x : null;
}

int _month(String s) =>
    const {
      'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'mei': 5, 'may': 5, 'jun': 6, //
      'jul': 7, 'agu': 8, 'ags': 8, 'aug': 8, 'sep': 9, 'okt': 10, 'oct': 10,
      'nov': 11, 'nop': 11, 'des': 12, 'dec': 12,
    }[s.toLowerCase().substring(0, 3)] ??
    0;

/// Semua tanggal yang mungkin di [line].
Iterable<DateTime> _datesIn(String line) sync* {
  for (final (i, p) in _dates.indexed) {
    for (final m in p.allMatches(line)) {
      int at(int g) => int.parse(m[g]!);
      yield* switch (i) {
        0 => [_real(at(1), at(2), at(3))],
        // "12/25/2026" hanya masuk akal sebagai bulan/tanggal.
        1 => [_real(at(3), at(2), at(1)) ?? _real(at(3), at(1), at(2))],
        // Mesin kasir juga menulis 26/12/28 (tahun di depan).
        2 => [_real(at(3), at(2), at(1)), _real(at(1), at(2), at(3))],
        3 => [_real(at(3), _month(m[2]!), at(1))],
        _ => [_real(at(3), _month(m[1]!), at(2))],
      }.nonNulls;
    }
  }
}

final _otherDate = RegExp('berlaku|exp|sampai|s/d|promo|jatuh tempo');
final _dateWord = RegExp('tgl|tanggal|date|waktu');
final _hour = RegExp(r'\d:\d{2}');

/// Tanggal belanja: bukan di masa depan, lebih percaya baris yang menyebut
/// tanggal atau jam, lalu yang paling baru. Angka lain di struk (versi mesin,
/// masa berlaku) sering mirip tanggal.
DateTime? _findDate(List<String> lines, DateTime now) {
  DateTime? best;
  var bestRank = -2;
  final limit = DateTime(now.year, now.month, now.day + 1);
  for (final l in lines) {
    final low = l.toLowerCase();
    if (_otherDate.hasMatch(low)) continue;
    final rank =
        (_dateWord.hasMatch(low) ? 2 : 0) + (_hour.hasMatch(low) ? 1 : 0);
    for (final d in _datesIn(l)) {
      if (d.isAfter(limit)) continue;
      // Lebih dari dua tahun lalu hampir selalu salah baca.
      final r = now.difference(d).inDays > 730 ? -1 : rank;
      if (r > bestRank || r == bestRank && d.isAfter(best!)) {
        best = d;
        bestRank = r;
      }
    }
  }
  return best;
}

/// Toko yang logonya berupa gambar, jadi namanya hanya muncul di baris lain.
const _brands = {
  'indomaret': 'Indomaret',
  'indomarco': 'Indomaret',
  'alfamart': 'Alfamart',
  'sumber alfaria': 'Alfamart',
  'alfamidi': 'Alfamidi',
  'midi utama': 'Alfamidi',
  'lawson': 'Lawson',
  'familymart': 'FamilyMart',
  'circle k': 'Circle K',
  'super indo': 'Super Indo',
  'superindo': 'Super Indo',
  'lion super': 'Super Indo',
  'hypermart': 'Hypermart',
  'transmart': 'Transmart',
  'lotte mart': 'Lotte Mart',
  'pertamina': 'Pertamina',
  'pertamax': 'Pertamina',
  'pertalite': 'Pertamina',
  'guardian': 'Guardian',
  'watsons': 'Watsons',
  'kimia farma': 'Kimia Farma',
  'mcdonald': "McDonald's",
  'rekso nasional': "McDonald's",
  'fastfood indonesia': 'KFC',
  'fast food indonesia': 'KFC',
  'starbucks': 'Starbucks',
  'mixue': 'Mixue',
  'hokben': 'HokBen',
  'eka bogainti': 'HokBen',
  'mr. diy': 'MR.DIY',
  'mr.diy': 'MR.DIY',
  'miniso': 'Miniso',
  'gramedia': 'Gramedia',
};

final _notShop = RegExp(
  r'^\W*(?:jl|jln|jalan|telp|tel|tlp|phone|npwp|no|www|http|selamat|welcome|'
  r'struk|nota|receipt|invoice|copy|kasir|cashier|tanggal|tgl|date|table|meja|'
  r'order|ruko|komplek|lantai|terima kasih|thank|cabang|alamat|waktu|jam|'
  r'transaksi|pembayaran|detail|bukti|rt|kec|kel|kab|kota|provinsi)\b|\.com|'
  r'\bnpwp\b|@',
  caseSensitive: false,
);
final _company = RegExp(r'\bpt\b|\btbk\b');

String _brandIn(String low) {
  for (final e in _brands.entries) {
    if (low.contains(e.key)) return e.value;
  }
  return '';
}

String _findShop(List<String> lines) {
  final low = [for (final l in lines) l.toLowerCase()];
  String tidy(String l) => l
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[^A-Za-z0-9]+|[\s\-_=*.,:;|]+$'), '');
  // Baris atas yang memuat nama merek, lengkap dengan cabangnya.
  for (var i = 0; i < lines.length && i < 6; i++) {
    if (_brandIn(low[i]).isEmpty ||
        _notShop.hasMatch(low[i]) ||
        _company.hasMatch(low[i]) ||
        _amountIn(lines[i]) != null) {
      continue;
    }
    return tidy(lines[i]);
  }
  for (final l in low) {
    // Merek di baris berharga adalah nama barang, bukan toko.
    if (_brandIn(l) case final b when b.isNotEmpty && _amountIn(l) == null) {
      return b;
    }
  }
  for (final l in lines.take(6)) {
    final letters = l.replaceAll(RegExp(r'[^A-Za-z]'), '').length;
    if (letters < 3) continue;
    if (_notShop.hasMatch(l) || _stop.hasMatch(l)) continue;
    if (_datesIn(l).isNotEmpty || _amountIn(l) != null) continue;
    return tidy(l);
  }
  return '';
}

/// Uang di baris ke-[i]: di baris itu, atau di baris berikutnya bila baris itu
/// hanya berisi kata kuncinya.
int? _amountAt(List<String> lines, int i) {
  final here = _amountIn(lines[i]);
  if (here != null || i + 1 == lines.length) return here;
  final next = lines[i + 1];
  return RegExp('[A-Za-z]{3}').hasMatch(next) ? null : _amountIn(next);
}

final _changeWord = RegExp(r'\bkembal ?i(?:an)?\b|\bchanged?\b');
final _cashWord = RegExp(r'\btunai\b|\bcash\b|^\W*(?:di)?bayar\b');

final _cashless = RegExp(
  r'\b(?:qris|debit|debet|kredit|credit|gopay|ovo|dana|shopeepay|linkaja|e-?money|flazz|brizzi|tapcash)\b',
);

/// [sub] di baris ke-[i] ditambah baris-baris sesudahnya sampai ketemu angka
/// yang sama dengan jumlahnya; itulah totalnya. Selain itu tetap [sub].
int _withTax(List<String> lines, List<String> low, int i, int sub) {
  var sum = sub;
  for (var j = i + 1; j < lines.length && j <= i + 5; j++) {
    final v = _amountIn(lines[j]);
    if (v == null) continue;
    if (sum > sub && (v - sum).abs() <= 1) return v;
    sum += _neverTotal.any(low[j].contains) ? -v : v;
  }
  // Atau yang ditambah kembaliannya sama dengan uangnya: 8.999, 10.000, 1.001.
  final after = [for (final l in lines.skip(i + 1).take(8)) ?_amountIn(l)];
  for (var a = 0; a + 2 < after.length; a++) {
    if (after[a] >= sub && after[a] + after[a + 2] == after[a + 1]) {
      return after[a];
    }
  }
  return sub;
}

int? _findTotal(List<String> lines, List<String> low) {
  int? total;
  var sub = 0; // terisi bila totalnya cuma dikira-kira dari subtotal
  outer:
  for (final key in _totalKeys) {
    if (key == _beforeTax) {
      // Nominal di baris Total tidak terbaca; yang dibayar nontunai pasti pas,
      // sedangkan subtotal belum tentu.
      for (var i = 0; i < lines.length; i++) {
        if (!_cashless.hasMatch(low[i]) || _notTotal.any(low[i].contains)) {
          continue;
        }
        total = _amountAt(lines, i);
        if (total != null) break outer;
      }
    }
    for (var i = 0; i < lines.length; i++) {
      final l = low[i];
      final loose = key == _looseTotal;
      if (!l.contains(loose ? 'total' : key)) continue;
      if (_neverTotal.any(l.contains)) continue;
      if (_notTotal.any(l.contains) &&
          (key == 'total' || !l.contains('total'))) {
        continue;
      }
      if ((key == 'total' || loose) && l.contains('sub')) continue;
      final v = _amountAt(lines, i);
      if (v == null) continue;
      // "Total item 3" bukan uang, "TOTAL (2 item) 120.000" uang.
      if ((l.contains('item') || l.contains('qty')) &&
          !(loose && RegExp(r'\d[.,]\d{3}').hasMatch(lines[i]))) {
        continue;
      }
      // Hanya subtotal yang terbaca: tambah pajak dan layanan di bawahnya.
      if (key == _beforeTax || key.startsWith('sub')) {
        total = _withTax(lines, low, i, v);
        sub = v;
        break outer;
      }
      if (!loose) {
        total = v;
        break outer;
      }
      if (total == null || v > total) total = v;
    }
    if (total != null) break;
  }

  // Uang tunai dikurangi kembalian adalah yang benar-benar dibayar.
  int? cash, change;
  var exact = false; // uangnya pas, kembaliannya 0
  for (var i = 0; i < lines.length; i++) {
    if (_changeWord.hasMatch(low[i])) {
      change ??= _amountAt(lines, i);
      exact |= RegExp(r'\D[0o]$').hasMatch(low[i]);
    } else if (_cashWord.hasMatch(low[i]) && !low[i].contains('total')) {
      cash ??= _amountAt(lines, i);
    }
  }
  if (cash != null && (exact && change == null || (change ?? cash) < cash)) {
    final paid = cash - (change ?? 0);
    // Totalnya tidak terbaca, melebihi uangnya, atau terbaca lain padahal
    // selisih itu cocok dengan angka lain di struknya.
    if (total == null ||
        sub > 0 && paid >= sub && paid <= sub * 1.3 ||
        total > cash && _itemSum(lines.join('\n')) == paid ||
        total != paid && lines.any((l) => _amountsIn(l).contains(paid))) {
      return paid;
    }
  }
  if (total != null) return total;

  // Cadangan: angka terbesar yang masuk akal sebagai uang.
  for (var i = 0; i < lines.length; i++) {
    if (_notTotal.any(low[i].contains) || _notMoney.hasMatch(low[i])) continue;
    if (_datesIn(lines[i]).isNotEmpty) continue;
    final v = _amountIn(lines[i]);
    if (v == null || v >= 100000000) continue;
    // Tanpa titik ribuan, angka ganjil biasanya nomor atau kode pos.
    if (v % 100 != 0 && !RegExp(r'\d[.,]\d{3}').hasMatch(lines[i])) continue;
    if (total == null || v > total) total = v;
  }
  // Yang terakhir: hanya ada baris pembayarannya.
  return total ?? cash;
}

final _cheaper = RegExp('dis[ck]|hemat|poin|voucher|promo|potong|free|gratis');

int _itemSum(String text) =>
    parseReceiptItems(text).fold(0, (a, i) => a + i.price);

/// Total yang lebih kecil dari satu barangnya, padahal tidak ada potongan,
/// pasti kehilangan satu angka ("5 ,000" dari 54.000).
int? _sane(int? total, List<String> low, String text) {
  if (total == null || low.any(_cheaper.hasMatch)) return total;
  final items = parseReceiptItems(text);
  if (items.every((i) => i.price <= total)) return total;
  final sum = '${_itemSum(text)}';
  // Persis satu angka yang hilang; selain itu barangnyalah yang salah baca.
  for (var i = 0; i < sum.length; i++) {
    if (sum.replaceRange(i, i + 1, '') == '$total') return int.parse(sum);
  }
  return total;
}

/// [now] menentukan tanggal mana yang masih di masa depan.
ReceiptGuess parseReceipt(String text, {DateTime? now}) {
  final lines = [
    for (final l in cleanReceiptText(text).split('\n'))
      if (l.trim().isNotEmpty) l.trim(),
  ];
  final low = [for (final l in lines) _keyText(l)];
  final total = _sane(_findTotal(lines, low), low, text);
  int? under(int? v) => v == null || total == null || v < total ? v : null;
  return ReceiptGuess(
    total: total,
    date: _findDate(lines, now ?? DateTime.now()),
    merchant: clipText(_findShop(lines), 40),
    time: _findTime(lines),
    payment: _findPayment(low),
    tax: under(
      _sumOf(lines, low, RegExp(r'\b(ppn|pb\W?1|pajak|tax|service|svc)\b')),
    ),
    discount: under(
      _sumOf(
        lines,
        low,
        RegExp(r'\b(total )?(disc|diskon|discount|potongan|hemat)\b'),
      ),
    ),
  );
}

// ------------------------------------------------------------------- barang

const _price =
    r'(?:\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{2})?|\d{4,9}[.,]\d{2}|\d{4,7}|\d{3})';

/// Baris yang diakhiri harga, boleh dengan kode pajak satu huruf di belakang.
final _lineEnd = RegExp(
  '^(.*?)(?:^|\\s|=|rp\\.?)\\s*([-(]?)\\s*(?:rp\\.?\\s*)?($_price)(-?)\\)?'
  r'\s*[A-Z*]?$',
  caseSensitive: false,
);

/// "NAMA 5 3.100", "NAMA 2 x @3.500", atau "1 x 75.000" di depan harga baris.
final _qtyUnit = RegExp(
  '^(.*?)(?:^|\\s)(\\d{1,3}(?:[.,]\\d{1,3})?)\\s*'
  r'(?:(?:pcs|pc|bh|buah|bks|btl|kg|ktk|pack|porsi)?\s*[x*]?|[a-z]{1,8}\.?\s*[x*])'
  r'\s*@?\s*(?:rp\.?\s*)?'
  '($_price)\\s*=?\$',
  caseSensitive: false,
);
final _unitOnly = RegExp(
  '^(.*?)\\s+@?\\s*(?:rp\\.?\\s*)?($_price)\\s*=?\$',
  caseSensitive: false,
);

/// "2 x" tanpa harga satuan: harga di baris itu harga satu buah.
final _timesOnly = RegExp(r'^(.*?)(?:^|\s)(\d{1,3})\s*[xX*]\s*@?$');
final _qtyLast = RegExp(
  r'^(.*?\D)\s+(?:x\s*)?(\d{1,2})\s*(?:pcs|pc|bh|buah|porsi|x)?$',
  caseSensitive: false,
);
final _qtyFirst = RegExp(r'^(\d{1,2})\s*x?\s+(?=[A-Za-z])(.+)$');

final _stop = RegExp(
  r'^\W*(?:sub\W?total|subttl|grand|grandtotal|(?:[a-z]{1,3}\W)?total|jumlah|'
  r'tunai|cash|kembali|kembalian|change|bayar|harga jual|netto|ppn|dpp|pajak|'
  r'(?:\w+ )?tax|pb\W?1|service|serv\w* ch\w*|svc|debit|kredit|qris|kartu|'
  r'card|voucher|anda hemat|rounding|pembulatan|items?(?:\(s\))?\s?:?\s?\d.*)\b',
  caseSensitive: false,
);
final _cut = RegExp(
  r'\b(?:disc|diskon|discount|potongan|hemat|promo)\b',
  caseSensitive: false,
);
final _head = RegExp(
  r'\b(?:j[l1i]|jln|jalan|telp|tel|npwp|kasir|cashier|struk|nota|no|invoice|'
  r'tanggal|tgl|date|meja|table|member|pelanggan|kota|kec|kel|www|http|'
  r'order|trx|id|shift|pos|hp|wa|cs|layanan|qty|harga|item|volume|pompa|'
  r'operator|nopol|odometer)\b[\s.:#/]',
  caseSensitive: false,
);
final _clock = RegExp(
  r'\b\d{1,2}[:.]\d{2}(?:[:.]\d{2})\b|\b\d{1,2}:\d{2}\b|'
  r'\b\d{1,4}[/-]\d{1,2}[/-]\d{1,4}\b',
);

int _int(String raw) => raw.contains(RegExp(r'[.,]\d{2}$'))
    ? wholeRupiah(raw)!
    : int.parse(raw.replaceAll(RegExp('[.,]'), ''));

double _dbl(String raw) => double.parse(raw.replaceAll(',', '.'));

String _itemName(String s) => clipText(
  s
      .replaceFirst(RegExp(r'^\s*\d{5,}\s*'), '') // kode barang
      .replaceFirst(RegExp(r'^\s*\d{1,2}[.)]\s+'), '') // nomor urut
      .replaceAll(RegExp(r'[|_~*]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s\-.:]+|[\s\-.:@=]+$'), '')
      .trim(),
  60,
);

bool _named(String s) =>
    RegExp('[A-Za-z]')
        .allMatches(s.replaceAll(RegExp(r'\brp\b', caseSensitive: false), ''))
        .length >=
    2;

/// Nama yang menempel ke harganya ("CAKE230,000"), atau dua harga yang
/// menempel ("10,00070,000").
final _glued = RegExp(
  r'(?:[A-Za-z)](?<!\brp)|(?<=[.,]\d\d)\d)(?=\d{1,3}(?:[.,]\d{3})+(?:\s|$))',
  caseSensitive: false,
);

/// Harga ini sama dengan jumlah beberapa barang tepat di atasnya: mungkin
/// subtotal per bagian ("MAKANAN 214.000"), apa pun tulisannya.
bool _maybeSum(List<BoughtItem> items, int price) {
  var sum = 0;
  for (var i = items.length - 1; i >= 0 && sum < price; i--) {
    sum += items[i].price;
    if (sum == price && i < items.length - 1) return true;
  }
  return false;
}

/// Barang yang terbaca di struk, urut seperti di kertasnya. [total] membuang
/// angka yang jelas bukan harga barang. Potongan harga dikurangkan dari barang
/// di atasnya.
List<BoughtItem> parseReceiptItems(String text, {int? total}) {
  final out = <BoughtItem>[];
  final sums = <BoughtItem>[];
  var above = ''; // nama barang di baris sendiri, harganya di baris berikutnya
  for (final raw in cleanReceiptText(text).split('\n')) {
    final line = raw
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAllMapped(_glued, (m) => '${m[0]} ');
    if (line.isEmpty) continue;
    if (_stop.hasMatch(_keyText(line))) {
      if (out.isNotEmpty) break;
      continue;
    }
    if (_clock.hasMatch(line) || _head.hasMatch(line)) {
      above = '';
      continue;
    }
    final m = _lineEnd.firstMatch(line);
    final plain = m != null && RegExp(r'^\d+$').hasMatch(m[3]!);
    // Kode pos, ukuran, atau nomor: harga tanpa titik selalu kelipatan 50.
    if (m == null || plain && int.parse(m[3]!) % 50 != 0) {
      above = _named(line) ? line : '';
      continue;
    }
    var price = _int(m[3]!);
    final head = m[1]!.trim();
    // Garis di depan harga barang pertama atau yang lebih mahal cuma hiasan.
    final minus = m[2]!.isNotEmpty || m[4]!.isNotEmpty;
    final real = m[2] == '-' && (out.isEmpty || price > out.last.price);
    if (_cut.hasMatch(head) || minus && !(real && _named(head))) {
      if (out.isNotEmpty && price < out.last.price) {
        out.last.price -= price;
      } else if (out.isNotEmpty && price == out.last.price) {
        out.removeLast(); // digratiskan
      }
      above = '';
      continue;
    }
    if (plain && price < 500 && head.isEmpty) continue;
    var name = head;
    var qty = 1.0;
    if (_qtyUnit.firstMatch(head) case final q?) {
      name = q[1]!;
      qty = _dbl(q[2]!);
    } else if (_timesOnly.firstMatch(head) case final q?) {
      name = q[1]!;
      qty = _dbl(q[2]!);
      price = (price * qty).round();
    } else if (_unitOnly.firstMatch(head) case final q?
        // Harga satuan bertanda "@", "Rp" atau pemisah ribuan. Angka polos
        // seperti "AQUA 600" adalah ukuran, bukan harga satuan.
        when RegExp(
          r'@|rp|[.,]',
          caseSensitive: false,
        ).hasMatch(head.substring(q[1]!.length))) {
      final unit = _int(q[2]!);
      name = q[1]!;
      if (unit > 0 && price % unit == 0) qty = price / unit;
    } else if (_qtyLast.firstMatch(head) case final q?) {
      name = q[1]!;
      qty = _dbl(q[2]!);
    }
    if (_qtyFirst.firstMatch(name) case final q? when qty == 1) {
      qty = _dbl(q[1]!);
      name = q[2]!;
    }
    name = _itemName(name);
    if (!_named(name)) name = _itemName(above);
    above = '';
    if (!_named(name) || price < 100) continue;
    if (total != null && price > total) continue;
    final item = BoughtItem(name, price, qty: qty > 0 && qty <= 999 ? qty : 1);
    if (_maybeSum(out, price)) sums.add(item);
    out.add(item);
    if (out.length == 80) break;
  }
  // Benar jumlah, bukan barang, bila tanpa dibuang melebihi totalnya.
  if (total != null && out.fold(0, (a, i) => a + i.price) > total) {
    out.removeWhere(sums.contains);
  }
  return out;
}

String itemKey(String name) => name.trim().toLowerCase();

/// Mengisi kategori barang yang belum punya: dari aturan otomatis, pilihan
/// terakhir untuk barang yang sama, atau kata di namanya. Yang tidak dikenali
/// dibiarkan kosong.
void guessItems(Repository r, List<BoughtItem> items) {
  final past = <String, String>{};
  for (final t in r.allTxns) {
    for (final i in t.items) {
      if (r.liveCategory(i.categoryId) case final c?) {
        past.putIfAbsent(itemKey(i.name), () => c.id);
      }
    }
  }
  for (final i in items) {
    if (i.categoryId != null) continue;
    final p = parseQuick('${i.name} 1', r.categories);
    i.categoryId =
        ruleCategory(r, TxKind.expense, i.name) ??
        past[itemKey(i.name)] ??
        (p?.kind == TxKind.expense ? p?.categoryId : null);
  }
}

/// Membagi [total] per kategori menurut harga barangnya. Selisih dengan jumlah
/// barang (pajak, potongan akhir, baris yang tidak terbaca) dibagi rata menurut
/// besarnya. Kosong bila semuanya satu kategori.
List<TxSplit> splitItems(List<BoughtItem> items, int total, String fallback) {
  final sums = <String, int>{};
  for (final i in items) {
    if (i.price <= 0) continue;
    sums.update(
      i.categoryId ?? fallback,
      (v) => v + i.price,
      ifAbsent: () => i.price,
    );
  }
  final all = sums.values.fold(0, (a, b) => a + b);
  if (sums.length < 2 || all <= 0 || total <= 0) return [];
  final out = [
    for (final e
        in (sums.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
      TxSplit(e.key, (e.value * total / all).round()),
  ];
  // Pembulatannya masuk ke bagian terbesar supaya jumlahnya pas.
  out.first.amount += total - out.fold(0, (a, s) => a + s.amount);
  out.removeWhere((s) => s.amount <= 0);
  return out.length < 2 ? [] : out;
}

/// Harga satuan terakhir yang diingat di semua daftar belanja.
Map<String, int> knownPrices(Repository r) => {
  for (final l in r.shopLists.toList().reversed) ...l.prices,
};

/// Mengingat harga satuan [items] di daftar belanja yang paling cocok, atau
/// daftar baru bernama "Belanja". Belum disimpan.
ShopList? learnPrices(Repository r, List<BoughtItem> items) {
  final good = [
    for (final i in items)
      if (i.unit > 0 && i.name.trim().isNotEmpty) i,
  ];
  if (good.isEmpty) return null;
  int known(ShopList l) =>
      good.where((i) => l.prices.containsKey(itemKey(i.name))).length;
  final lists = r.shopLists.toList();
  var best = lists.firstOrNull ?? ShopList(id: newId(), name: 'Belanja');
  for (final l in lists) {
    if (known(l) > known(best)) best = l;
  }
  for (final i in good) {
    best.prices.remove(itemKey(i.name));
    best.prices[itemKey(i.name)] = i.unit;
  }
  while (best.prices.length > 300) {
    best.prices.remove(best.prices.keys.first);
  }
  return best;
}

/// Dompet yang cocok dengan cara bayar di struk: "GoPay" ke dompet bernama
/// GoPay, "Debit BCA" ke rekening BCA, "Tunai" ke satu-satunya dompet tunai.
/// Null bila tidak ada atau lebih dari satu yang cocok, supaya tidak menebak.
String? paymentAccount(Repository r, String? payment) {
  if (payment == null) return null;
  final p = payment.toLowerCase();
  final live = [
    for (final a in r.accounts)
      if (!a.deleted) a,
  ];
  String? only(Iterable<Account> xs) => xs.length == 1 ? xs.first.id : null;
  bool named(Account a, String w) =>
      RegExp('(?<![a-z])${RegExp.escape(w)}(?![a-z])')
          .hasMatch(a.name.toLowerCase().replaceAll('-', ''));
  if (p == 'tunai') return only(live.where((a) => a.kind == 'cash'));
  final parts = p.split(' ');
  if (parts.first == 'debit' || p.startsWith('kartu kredit')) {
    if (parts.length < 2 || parts.last == 'kredit') return null;
    final bank = parts.last;
    final kind = p.startsWith('debit') ? 'bank' : 'credit';
    return only(live.where((a) => a.kind == kind && named(a, bank))) ??
        only(live.where((a) => named(a, bank)));
  }
  if (p == 'qris') return null;
  return only(live.where((a) => named(a, p.replaceAll('-', ''))));
}

/// Tulisan dua foto struk panjang, disambung tanpa baris yang terfoto dua
/// kali: bagian bawah foto pertama sering ikut terfoto lagi di foto kedua.
String joinReceiptText(String top, String bottom) {
  String norm(String l) => l.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  final a = [
    for (final l in top.split('\n'))
      if (l.trim().isNotEmpty) l,
  ];
  final b = [
    for (final l in bottom.split('\n'))
      if (l.trim().isNotEmpty) l,
  ];
  var cut = 0;
  // Sampai 3 baris terpotong di atas foto kedua, lalu baris yang sama persis
  // dengan ujung foto pertama.
  for (var skip = 0; skip <= 3 && skip < b.length && cut == 0; skip++) {
    for (var k = min(12, min(a.length, b.length - skip)); k >= 1; k--) {
      var same = true;
      for (var i = 0; i < k && same; i++) {
        final x = norm(a[a.length - k + i]);
        same = x.isNotEmpty && x == norm(b[skip + i]);
      }
      // Satu baris saja bisa kebetulan sama (mis. dua barang sejenis).
      if (same && (k >= 2 || b.length - skip == 1)) {
        cut = skip + k;
        break;
      }
    }
  }
  return [...a, ...b.skip(cut)].join('\n');
}
