/// Membaca hasil OCR struk: total, tanggal, dan nama toko.
library;

import 'extras.dart';

class ReceiptGuess {
  ReceiptGuess({this.total, this.date, this.merchant = ''});
  final int? total;
  final DateTime? date;
  final String merchant;
}

final _num = RegExp(
  r'(?:rp\.?\s*)?(\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{2})?|\d{4,9}(?:[.,]\d{2})?)',
  caseSensitive: false,
);

/// Kata kunci total, dari yang paling meyakinkan.
const _totalKeys = [
  'grand total',
  'total bayar',
  'total belanja',
  'total pembayaran',
  'total harga',
  'jumlah bayar',
  'total tagihan',
  'harus dibayar',
  'amount due',
  'total',
  'jumlah',
  'tagihan',
  'netto',
  // "Total (termasuk PPN)", "Total debit": dipakai bila tidak ada yang lebih
  // jelas di atas.
  _looseTotal,
  'subtotal',
  'sub total',
];

const _looseTotal = 'total ';

/// Baris "total ..." yang jelas bukan jumlah belanja.
const _neverTotal = ['diskon', 'disc', 'hemat', 'poin', 'point', 'kembali'];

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

int? _amountIn(String line) {
  int? best;
  for (final m in _num.allMatches(line)) {
    var t = m.group(1)!;
    t = t.replaceFirst(RegExp(r'[.,]\d{2}$'), '');
    final v = int.tryParse(t.replaceAll(RegExp(r'[.,]'), ''));
    if (v == null || v < 100) continue;
    if (best == null || v > best) best = v;
  }
  return best;
}

DateTime? _dateIn(String line) {
  final pats = [
    RegExp(r'\d{4}-\d{1,2}-\d{1,2}'),
    RegExp(r'\d{1,2}[/.-]\d{1,2}[/.-]\d{2,4}'),
    RegExp(r'\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4}'),
  ];
  for (final p in pats) {
    final m = p.firstMatch(line);
    if (m == null) continue;
    final d = parseLooseDate(m.group(0)!);
    if (d != null &&
        d.month >= 1 &&
        d.month <= 12 &&
        d.day >= 1 &&
        d.day <= 31 &&
        d.year > 2000 &&
        d.year < 2100) {
      return d;
    }
  }
  return null;
}

ReceiptGuess parseReceipt(String text) {
  final lines = text
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
  final lower = lines.map((l) => l.toLowerCase()).toList();

  int? total;
  outer:
  for (final key in _totalKeys) {
    for (var i = 0; i < lines.length; i++) {
      final l = lower[i];
      final loose = key == _looseTotal;
      if (!l.contains(loose ? 'total' : key)) continue;
      if (_neverTotal.any(l.contains)) continue;
      if (_notTotal.any(l.contains) &&
          (key == 'total' || !l.contains('total'))) {
        continue;
      }
      if ((key == 'total' || loose) &&
          (l.contains('sub') || l.contains('item') || l.contains('qty'))) {
        continue;
      }
      final v =
          _amountIn(lines[i]) ??
          (i + 1 < lines.length ? _amountIn(lines[i + 1]) : null);
      if (v == null) continue;
      if (!loose) {
        total = v;
        break outer;
      }
      if (total == null || v > total) total = v;
    }
    if (total != null) break;
  }
  // Cadangan: angka terbesar, kecuali baris uang tunai/kembalian.
  if (total == null) {
    for (var i = 0; i < lines.length; i++) {
      if (_notTotal.any((n) => lower[i].contains(n))) continue;
      final v = _amountIn(lines[i]);
      if (v != null && v < 100000000 && (total == null || v > total)) total = v;
    }
  }

  DateTime? date;
  for (final l in lines) {
    date = _dateIn(l);
    if (date != null) break;
  }

  var merchant = '';
  for (final l in lines.take(4)) {
    final letters = l.replaceAll(RegExp(r'[^A-Za-z]'), '');
    final ll = l.toLowerCase();
    if (letters.length < 3) continue;
    if (RegExp(r'^(jl|jln|jalan|telp|tel|npwp|no\.|www|http)').hasMatch(ll)) {
      continue;
    }
    merchant = l.replaceAll(RegExp(r'\s+'), ' ');
    break;
  }
  if (merchant.length > 40) merchant = merchant.substring(0, 40);
  return ReceiptGuess(total: total, date: date, merchant: merchant);
}
