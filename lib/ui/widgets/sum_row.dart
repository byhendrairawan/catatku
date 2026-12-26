import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/theme.dart';

/// Baris rincian: keterangan di kiri, nominal di kanan.
class SumRow extends StatelessWidget {
  const SumRow(this.label, this.value, {super.key, this.bold = false});
  final String label, value;
  final bool bold;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: bold ? context.c.ink : context.c.mute,
              fontWeight: bold ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                  fontFeatures: moneyFeatures,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Kotak hasil hitungan: angka utama besar dengan rincian di bawahnya.
class ResultBox extends StatelessWidget {
  const ResultBox({
    super.key,
    required this.label,
    required this.value,
    this.rows = const [],
  });
  final String label, value;
  final List<Widget> rows;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: context.c.brandSoft,
      borderRadius: context.look.small,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: context.c.mute, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              fontFeatures: moneyFeatures,
            ),
          ),
        ),
        if (rows.isNotEmpty) const SizedBox(height: 8),
        ...rows,
      ],
    ),
  );
}
