/// Isi "struk bulanan": belanja satu periode disusun seperti struk kasir.
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart';
import 'month.dart';

class ReceiptLine {
  const ReceiptLine(this.name, this.count, this.amount);
  final String name;

  /// Berapa kali dicatat.
  final int count;
  final int amount;
}

class MonthReceipt {
  const MonthReceipt({
    required this.range,
    required this.lines,
    required this.count,
    required this.spent,
    required this.income,
  });
  final DateRange range;
  final List<ReceiptLine> lines;
  final int count, spent, income;

  /// Kembalian (atau nombok bila minus).
  int get change => income - spent;
  bool get isEmpty => spent == 0 && income == 0;
}

/// Struk untuk [range] dari buku yang sedang dipilih. Kategori di luar
/// [max] terbesar digabung jadi "Lain-lain".
MonthReceipt monthReceipt(Repository r, DateRange range, {int max = 8}) {
  final list = shownBetween(r, range.start, range.end);
  final parents = r.parentMap;
  final sums = <String?, (int, int)>{};
  var count = 0;
  for (final t in list) {
    if (t.kind != TxKind.expense || !t.personal) continue;
    count++;
    // Satu catatan yang dipecah tetap dihitung sekali per kategori utama.
    final seen = <String?>{};
    for (final (id, amount) in t.parts) {
      final root = parents[id] ?? id;
      final (n, a) = sums[root] ?? (0, 0);
      sums[root] = (seen.add(root) ? n + 1 : n, a + amount);
    }
  }
  final all = [
    for (final e in sums.entries)
      ReceiptLine(
        r.category(e.key)?.name ?? 'Tanpa kategori',
        e.value.$1,
        e.value.$2,
      ),
  ]..sort((a, b) => b.amount.compareTo(a.amount));
  final rest = all.length > max ? all.sublist(max - 1) : const <ReceiptLine>[];
  return MonthReceipt(
    range: range,
    lines: [
      ...all.take(rest.isEmpty ? max : max - 1),
      if (rest.isNotEmpty)
        ReceiptLine(
          'Lain-lain',
          rest.fold(0, (a, l) => a + l.count),
          rest.fold(0, (a, l) => a + l.amount),
        ),
    ],
    count: count,
    spent: sumKind(list, TxKind.expense),
    income: sumKind(list, TxKind.income),
  );
}
