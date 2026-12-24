/// Pembagian tagihan bersama (patungan).
library;

/// Membagi [total] menurut [weights] dalam rupiah bulat. Sisa pembulatan
/// diberikan ke pecahan terbesar, jadi jumlahnya selalu tepat [total].
List<int> shareOut(int total, List<int> weights) {
  if (weights.isEmpty) return const [];
  final sum = BigInt.from(weights.fold<int>(0, (a, b) => a + b));
  final w = sum == BigInt.zero ? List.filled(weights.length, 1) : weights;
  final all = sum == BigInt.zero ? BigInt.from(weights.length) : sum;
  final out = <int>[], rest = <(int, BigInt)>[];
  var used = 0;
  for (final (i, x) in w.indexed) {
    // BigInt: nominal belasan digit dikali bobot melewati batas int di web.
    final p = BigInt.from(total) * BigInt.from(x);
    final v = (p ~/ all).toInt();
    out.add(v);
    rest.add((i, p.remainder(all)));
    used += v;
  }
  rest.sort((a, b) {
    final c = b.$2.compareTo(a.$2);
    return c != 0 ? c : a.$1.compareTo(b.$1);
  });
  for (var k = 0; k < total - used; k++) {
    out[rest[k % rest.length].$1]++;
  }
  return out;
}

class Patungan {
  const Patungan({
    required this.people,
    this.even = true,
    this.total = 0,
    this.orders = const [],
    this.extra = 0,
    this.discount = 0,
  });

  /// Nama peserta; yang pertama selalu diri sendiri.
  final List<String> people;

  /// Dibagi rata, atau menurut pesanan masing-masing.
  final bool even;

  /// Total tagihan (mode rata).
  final int total;

  /// Pesanan tiap orang (mode pesanan), sejajar dengan [people].
  final List<int> orders;

  /// Pajak, layanan, ongkir: dibagi sebanding pesanan (mode pesanan).
  final int extra;
  final int discount;

  int get bill {
    if (even) return total;
    final v = orders.fold<int>(0, (a, b) => a + b) + extra - discount;
    return v < 0 ? 0 : v;
  }

  List<int> get shares =>
      shareOut(bill, even ? List.filled(people.length, 1) : orders);

  bool get ready => people.length > 1 && bill > 0;
}

/// Teks untuk dikirim ke grup.
String patunganText(
  Patungan p,
  String title,
  String Function(int) money, {
  String payTo = '',
}) {
  final s = p.shares;
  return [
    'Patungan ${title.trim().isEmpty ? 'kita' : title.trim()}',
    'Total ${money(p.bill)} untuk ${p.people.length} orang',
    '',
    for (final (i, n) in p.people.indexed) '• $n: ${money(s[i])}',
    if (payTo.trim().isNotEmpty) ...['', 'Transfer ke ${payTo.trim()}'],
  ].join('\n');
}
