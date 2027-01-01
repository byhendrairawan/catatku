import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/theme.dart';
import '../../data/models/entity.dart' show two;
import '../../domain/receipt.dart';

/// Ringkasan yang terbaca dari struk: toko, waktu, pajak, potongan, dan cara
/// bayar, supaya mudah dicocokkan dengan kertasnya sebelum disimpan.
class ScanSummary extends StatelessWidget {
  const ScanSummary({
    super.key,
    required this.guess,
    required this.money,
    required this.onClose,
    this.onMore,
  });

  final ReceiptGuess guess;
  final Money money;
  final VoidCallback onClose;

  /// Foto bagian struk berikutnya, untuk struk yang terlalu panjang.
  final VoidCallback? onMore;

  /// Baris yang ditampilkan: (ikon, label, isi).
  static List<(IconData, String, String)> rows(ReceiptGuess g, Money money) {
    final t = g.time;
    final when = [
      if (g.date != null) fdate(g.date!),
      if (t != null) '${two(t.hour)}:${two(t.minute)}',
    ].join(' · ');
    return [
      if (g.merchant.isNotEmpty) (PhB.notebook, 'Toko', g.merchant),
      if (when.isNotEmpty) (PhB.calendarCheck, 'Waktu', when),
      if (g.total != null) (PhB.wallet, 'Total', money(g.total!)),
      if (g.tax != null) (PhB.scales, 'Pajak & layanan', money(g.tax!)),
      if (g.discount != null) (PhF.star, 'Hemat', money(g.discount!)),
      if (g.payment != null) (PhB.creditCard, 'Dibayar dengan', g.payment!),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final list = rows(guess, money);
    if (list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        decoration: BoxDecoration(
          color: c.brandSoft,
          borderRadius: BorderRadius.circular(14),
        ),
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(PhF.checkCircle, size: 16, color: c.brand),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Terbaca dari struk',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup ringkasan',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(PhB.x, size: 16, color: c.mute),
                  onPressed: onClose,
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (icon, label, value) in list)
                  Semantics(
                    label: '$label: $value',
                    excludeSemantics: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 14, color: c.mute),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              value,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: c.ink),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            if (onMore != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: onMore,
                  icon: const Icon(PhB.camera, size: 16),
                  label: const Text('Struk panjang? Foto bagian berikutnya'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
