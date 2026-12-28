/// Membaca hasil OCR struk: total, tanggal, nama toko, dan barangnya.
library;

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'auto_rule.dart';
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
  return ReceiptGuess(
    total: total,
    date: date,
    merchant: clipText(merchant, 40),
  );
}

// ------------------------------------------------------------------- barang

const _price = r'(?:\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{2})?|\d{4,7}|\d{3})';

/// Baris yang diakhiri harga, boleh dengan kode pajak satu huruf di belakang.
final _lineEnd = RegExp(
  '^(.*?)(?:^|\\s|=|rp\\.?)\\s*([-(]?)\\s*(?:rp\\.?\\s*)?($_price)(-?)\\)?'
  r'\s*[A-Z*]?$',
  caseSensitive: false,
);

/// "NAMA 5 3.100", "NAMA 2 x @3.500", atau "1 x 75.000" di depan harga baris.
final _qtyUnit = RegExp(
  '^(.*?)(?:^|\\s)(\\d{1,3}(?:[.,]\\d{1,3})?)\\s*'
  r'(?:pcs|pc|bh|buah|bks|btl|kg|ktk|pack|porsi)?\s*[x*]?\s*@?\s*(?:rp\.?\s*)?'
  '($_price)\\s*=?\$',
  caseSensitive: false,
);
final _unitOnly = RegExp(
  '^(.*?)\\s+@?\\s*(?:rp\\.?\\s*)?($_price)\\s*=?\$',
  caseSensitive: false,
);

/// "2 x" tanpa harga satuan: harga di baris itu harga satu buah.
final _timesOnly = RegExp(r'^(.*?)(?:^|\s)(\d{1,3})\s*[x*]\s*@?$');
final _qtyLast = RegExp(
  r'^(.*?\D)\s+(\d{1,2})\s*(?:pcs|pc|bh|buah|porsi|x)?$',
  caseSensitive: false,
);
final _qtyFirst = RegExp(r'^(\d{1,2})\s*x?\s+(?=[A-Za-z])(.+)$');

final _stop = RegExp(
  r'^\W*(?:sub\s?total|grand|total|jumlah|tunai|cash|kembali|kembalian|change|'
  r'bayar|harga jual|netto|ppn|dpp|pajak|tax|pb1|service|servis charge|'
  r'debit|kredit|qris|kartu|voucher|anda hemat)\b',
  caseSensitive: false,
);
final _cut = RegExp(
  r'\b(?:disc|diskon|discount|potongan|hemat|promo)\b',
  caseSensitive: false,
);
final _head = RegExp(
  r'\b(?:jl|jln|jalan|telp|tel|npwp|kasir|cashier|struk|nota|no|invoice|'
  r'tanggal|tgl|date|meja|table|member|pelanggan|kota|kec|kel|www|http|'
  r'order|trx|id|shift|pos|hp|wa|cs|layanan|qty|harga|item)\b[\s.:#]',
  caseSensitive: false,
);
final _clock = RegExp(
  r'\b\d{1,2}[:.]\d{2}(?:[:.]\d{2})\b|\b\d{1,2}:\d{2}\b|'
  r'\b\d{1,4}[/-]\d{1,2}[/-]\d{1,4}\b',
);

int _int(String raw) => int.parse(
  raw.replaceFirst(RegExp(r'[.,]\d{2}$'), '').replaceAll(RegExp('[.,]'), ''),
);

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

bool _named(String s) => RegExp('[A-Za-z]').allMatches(s).length >= 2;

/// Barang yang terbaca di struk, urut seperti di kertasnya. [total] membuang
/// angka yang jelas bukan harga barang. Potongan harga dikurangkan dari barang
/// di atasnya.
List<BoughtItem> parseReceiptItems(String text, {int? total}) {
  final out = <BoughtItem>[];
  var above = ''; // nama barang di baris sendiri, harganya di baris berikutnya
  for (final raw in text.split('\n')) {
    final line = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (line.isEmpty) continue;
    if (_stop.hasMatch(line)) {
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
    if (m[2]!.isNotEmpty || m[4]!.isNotEmpty || _cut.hasMatch(head)) {
      if (out.isNotEmpty && price < out.last.price) out.last.price -= price;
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
    } else if (_unitOnly.firstMatch(head) case final q?) {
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
    out.add(BoughtItem(name, price, qty: qty > 0 && qty <= 999 ? qty : 1));
    if (out.length == 80) break;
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
