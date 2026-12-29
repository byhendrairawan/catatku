import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/repository.dart';
import '../../data/txn_links.dart';
import '../../domain/invest.dart';
import 'input_parts.dart';

/// Angka berdesimal dengan pemisah ribuan saat diketik ("1.523,4571").
class DecimalFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var s = newValue.text;
    if (s.length - oldValue.text.length > 1) {
      // Ditempel: bisa memakai titik sebagai desimal.
      final v = parseUnits(s);
      s = v == null ? '' : fmtUnits(v);
    } else if (s.endsWith('.') && s.length > oldValue.text.length) {
      // Tombol titik di papan angka berarti koma desimal.
      s = '${s.substring(0, s.length - 1)},';
    }
    s = s.replaceAll(RegExp(r'[^\d,]'), '');
    if (s.isEmpty) return TextEditingValue.empty;
    final cut = s.indexOf(',');
    var whole = cut < 0 ? s : s.substring(0, cut);
    var frac = cut < 0 ? '' : s.substring(cut + 1).replaceAll(',', '');
    if (whole.length > 15) whole = whole.substring(0, 15);
    if (frac.length > 8) frac = frac.substring(0, 8);
    final head = fmtUnits((int.tryParse(whole) ?? 0).toDouble());
    final t = cut < 0 ? head : '$head,$frac';
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

Widget decimalField(
  TextEditingController c,
  String label, {
  String? hint,
  String? suffix,
  bool autofocus = false,
  ValueChanged<String>? onChanged,
}) => TextField(
  controller: c,
  autofocus: autofocus,
  keyboardType: const TextInputType.numberWithOptions(decimal: true),
  inputFormatters: [DecimalFormatter()],
  style: const TextStyle(
    fontWeight: FontWeight.w600,
    fontFeatures: moneyFeatures,
  ),
  decoration: InputDecoration(
    labelText: label,
    hintText: hint,
    suffixText: suffix,
  ),
  onChanged: onChanged,
);

/// Harga per unit: di bawah sepuluh ribu desimalnya berarti (NAB, kripto).
String priceText(Money m, double p) => p >= 10000 || p == p.roundToDouble()
    ? m(p.round())
    : m.s.hideAmounts
    ? '••••'
    : '${m.s.showSymbol ? '${m.s.currencySymbol} ' : ''}${fmtUnits(p, digits: p >= 100 ? 2 : (p >= 1 ? 4 : 8))}';

/// Harga dalam mata uang asalnya: "US\$ 512,30".
String foreignPrice(Money m, String currency, double v) => m.s.hideAmounts
    ? '••••'
    : '$currency ${fmtUnits(v, digits: v >= 1 ? 2 : 6)}';

/// Harga sebagai isian kolom.
String priceInput(double p) =>
    p >= 100000 ? fmtInput(p.round()) : fmtUnits(p, digits: p >= 1 ? 4 : 8);

/// "+Rp 120.000 (4,2%)" untuk untung, "−…" untuk rugi.
String gainText(Money m, int gain, double ratio) =>
    '${m.tight(gain, sign: gain > 0 ? '+' : '')} (${fmtPercent(ratio.abs())})';

Color gainColor(BuildContext c, int gain) =>
    gain == 0 ? c.c.mute : (gain > 0 ? c.c.income : c.c.expense);

/// Tombol "Batalkan" setelah menghapus.
void undoSnack(
  ScaffoldMessengerState ms,
  Repository r,
  TxnSnapshot s,
  String msg,
) {
  ms
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(msg),
        action: SnackBarAction(
          label: 'Batalkan',
          onPressed: () => restoreTxns(r, s),
        ),
      ),
    );
}
