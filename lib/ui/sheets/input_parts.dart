import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../widgets/common.dart';
import 'form_parts.dart';

/// Format angka ribuan saat mengetik: 1500000 → 1.500.000.
class ThousandsFormatter extends TextInputFormatter {
  static final _f = NumberFormat.decimalPattern('id_ID');
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return TextEditingValue.empty;
    // Paling banyak 15 digit (ratusan triliun): angka lebih panjang membuat
    // int.parse galat dan tidak masuk akal untuk nominal.
    if (digits.length > 15) digits = digits.substring(0, 15);
    final t = _f.format(int.parse(digits));
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

String fmtInput(int v) =>
    v == 0 ? '' : NumberFormat.decimalPattern('id_ID').format(v);

Widget moneyField(
  BuildContext context,
  TextEditingController c,
  String label, {
  bool autofocus = false,
  String? helper,
}) => TextField(
  controller: c,
  autofocus: autofocus,
  keyboardType: TextInputType.number,
  inputFormatters: [ThousandsFormatter()],
  style: const TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 18,
    fontFeatures: moneyFeatures,
  ),
  decoration: InputDecoration(
    labelText: label,
    helperText: helper,
    helperMaxLines: 3,
    prefixText: '${context.repo.settings.currencySymbol} ',
  ),
);

Widget dateChip(
  BuildContext context,
  String label,
  DateTime? d,
  ValueChanged<DateTime?> on, {
  bool clearable = true,
  String clear = 'Tanpa tenggat',
}) => Wrap(
  spacing: 8,
  children: [
    ActionChip(
      avatar: const Icon(PhR.calendarBlank, size: 18),
      label: Text(d == null ? label : '$label: ${fdate(d)}'),
      onPressed: () async {
        final p = await showDatePicker(
          context: context,
          initialDate: d ?? DateTime.now().add(const Duration(days: 30)),
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
        );
        if (p != null) on(p);
      },
    ),
    if (d != null && clearable)
      ActionChip(
        avatar: const Icon(PhR.x, size: 16),
        label: Text(clear),
        onPressed: () => on(null),
      ),
  ],
);

/// Dialog kecil untuk memasukkan nominal.
Future<int?> askAmount(BuildContext context, String title) {
  final c = TextEditingController();
  return showPanel<int>(
    context,
    maxWidth: 420,
    (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(title),
        panelBody([
          moneyField(ctx, c, 'Jumlah', autofocus: true),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, parseAmount(c.text)),
            child: const Text('Simpan'),
          ),
        ]),
      ],
    ),
  );
}
