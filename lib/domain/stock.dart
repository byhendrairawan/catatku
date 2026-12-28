/// Perkiraan kapan stok habis, dari penjualan yang sudah tercatat.
library;

import '../data/models.dart';
import 'subscriptions.dart' show daysBetween;

/// Laju jual satu barang dan sisa harinya.
class StockForecast {
  const StockForecast(this.product, this.perDay, this.days);
  final Product product;

  /// Rata-rata terjual per hari.
  final double perDay;

  /// Kira-kira berapa hari lagi habis (0 = hari ini).
  final int days;

  /// Jumlah beli supaya cukup untuk [cover] hari, dibulatkan ke atas.
  int toBuy({int cover = 14}) {
    final need = (perDay * cover - product.stock).ceil();
    return need < 1 ? 1 : need;
  }
}

/// Jangka penjualan yang dihitung. Lebih lama dari ini sudah tidak
/// menggambarkan ramainya warung sekarang.
const stockWindow = 30;

/// Barang yang stoknya dilacak dan kira-kira habis dalam [within] hari, yang
/// paling cepat habis di atas. Barang yang baru laku kurang dari seminggu,
/// atau kurang dari tiga hari yang berbeda, belum bisa diperkirakan.
List<StockForecast> stockForecasts(
  List<Product> products,
  List<Invoice> invoices,
  DateTime now, {
  int within = 7,
}) {
  final today = dayOf(now);
  final sold = <String, double>{};
  final days = <String, Set<DateTime>>{};
  for (final i in invoices) {
    if (i.deleted || i.kind != InvoiceKind.sale) continue;
    final ago = daysBetween(i.date, today);
    if (ago < 0 || ago >= stockWindow) continue;
    for (final l in i.lines) {
      final id = l.productId;
      if (id == null || l.qty <= 0) continue;
      sold[id] = (sold[id] ?? 0) + l.qty;
      (days[id] ??= {}).add(dayOf(i.date));
    }
  }
  final out = <StockForecast>[];
  for (final p in products) {
    final on = days[p.id];
    if (p.deleted || !p.trackStock || p.stock <= 0) continue;
    if (on == null || on.length < 3) continue;
    final first = on.reduce((a, b) => a.isBefore(b) ? a : b);
    final span = daysBetween(first, today) + 1;
    if (span < 7) continue;
    final perDay = sold[p.id]! / span;
    final left = (p.stock / perDay).floor();
    if (left <= within) out.add(StockForecast(p, perDay, left));
  }
  return out..sort((a, b) => a.days.compareTo(b.days));
}
