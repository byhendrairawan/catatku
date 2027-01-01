/// Harga barang yang naik: dari barang yang terbaca di struk, harga satuan
/// belanja terbaru dibandingkan dengan harga biasanya beberapa bulan
/// sebelumnya. Hanya menandai, tidak mengubah catatan apa pun.
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'receipt.dart' show itemKey;

class PriceRise {
  const PriceRise(this.name, this.before, this.now, this.at, this.times);

  /// Nama barang seperti tertulis di struk terbaru.
  final String name;

  /// Harga satuan biasanya (nilai tengah) dan yang terbaru.
  final int before, now;

  /// Tanggal belanja terbaru.
  final DateTime at;

  /// Berapa kali barang ini dibeli sebelumnya.
  final int times;

  /// Kenaikan dalam persen, dibulatkan.
  int get percent => ((now - before) * 100 / before).round();
}

/// Kenaikan yang dianggap berarti. Di bawah ini bisa saja beda merek atau
/// promo kecil.
const priceRiseMin = 10;

/// Barang yang harganya naik, terbesar dulu. Pembelian terbaru harus dalam
/// [recent] hari terakhir, dan harga biasanya diambil dari sedikitnya dua
/// pembelian yang lebih dari 30 hari sebelumnya, dalam setahun terakhir.
List<PriceRise> priceRises(
  Repository r,
  DateTime now, {
  int recent = 45,
  int limit = 10,
}) {
  final since = now.subtract(const Duration(days: 365));
  final buys = <String, List<(DateTime, int, String)>>{};
  for (final t in r.allTxns) {
    if (t.kind != TxKind.expense || !t.personal) continue;
    if (t.occurredAt.isBefore(since) || t.occurredAt.isAfter(now)) continue;
    for (final i in t.items) {
      final unit = i.unit;
      final key = itemKey(i.name);
      if (unit <= 0 || key.length < 3) continue;
      (buys[key] ??= []).add((t.occurredAt, unit, i.name.trim()));
    }
  }
  final cut = now.subtract(Duration(days: recent));
  final out = <PriceRise>[];
  for (final l in buys.values) {
    l.sort((a, b) => a.$1.compareTo(b.$1));
    final last = l.last;
    if (last.$1.isBefore(cut)) continue;
    final older = [
      for (final x in l)
        if (x.$1.isBefore(last.$1.subtract(const Duration(days: 30)))) x.$2,
    ]..sort();
    if (older.length < 2) continue;
    final usual = older[older.length ~/ 2];
    // Lebih dari tiga kali lipat biasanya salah baca struk, bukan harga naik.
    if (usual <= 0 || last.$2 > usual * 3) continue;
    final p = PriceRise(last.$3, usual, last.$2, last.$1, older.length);
    if (p.percent >= priceRiseMin) out.add(p);
  }
  out.sort((a, b) => b.percent.compareTo(a.percent));
  return out.take(limit).toList();
}
