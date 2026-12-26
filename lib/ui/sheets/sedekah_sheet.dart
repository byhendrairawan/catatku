import 'dart:math' show max;

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart' show fmtQty, parseQty;
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart' show newId;
import '../../domain/health.dart' show monthlyAverage;
import '../../domain/sedekah.dart';
import '../widgets/common.dart';
import '../widgets/sum_row.dart';
import 'extras.dart' show chooseAccount;
import 'managers.dart' show panelBody, parseAmount;
import 'plans.dart' show fmtInput, moneyField;

/// Hitung sedekah dari pemasukan, lalu catat yang diberikan.
Future<void> openSedekah(BuildContext c) =>
    showPanel(c, (_) => const SedekahSheet());

class SedekahSheet extends StatefulWidget {
  const SedekahSheet({super.key});
  @override
  State<SedekahSheet> createState() => _SedekahSheetState();
}

class _SedekahSheetState extends State<SedekahSheet> {
  static const _key = 'sedekah_rate';

  final income = TextEditingController();
  final custom = TextEditingController();
  final amount = TextEditingController();
  int rate = sedekahRates.first;
  bool other = false, ready = false;

  /// Dari mana isian pertama pemasukan berasal.
  String source = '';

  /// Isian otomatis terakhir. Selama belum diubah pengguna, nominalnya
  /// mengikuti sisa yang belum disedekahkan.
  String auto = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final r = context.repo;
    if (!ready) {
      ready = true;
      final saved = (r.settings.extra[_key] as num?)?.toInt() ?? 0;
      if (saved > 0 && saved <= 10000) rate = saved;
      other = !sedekahRates.contains(rate);
      if (other) custom.text = fmtQty(rate / 100);
      final now = DateTime.now();
      final month = sedekahMonth(r, now).income;
      final avg = month > 0 ? 0 : monthlyAverage(r, now).income;
      income.text = fmtInput(month > 0 ? month : avg);
      source = month > 0
          ? 'Dari pemasukan yang tercatat bulan ini. Bisa diganti.'
          : avg > 0
          ? 'Bulan ini belum ada pemasukan, jadi dipakai rata-rata bulan lalu.'
          : 'Belum ada pemasukan tercatat. Isi sendiri untuk mencoba.';
      income.addListener(_changed);
      custom.addListener(_changed);
      amount.addListener(_changed);
    }
    _fill();
  }

  @override
  void dispose() {
    for (final t in [income, custom, amount]) {
      t.dispose();
    }
    super.dispose();
  }

  int get _rate =>
      other ? (parseQty(custom.text) * 100).round().clamp(0, 10000) : rate;
  int get _goal => sedekahOf(parseAmount(income.text), _rate);

  void _fill() {
    final left = max(
      0,
      _goal - sedekahMonth(context.repo, DateTime.now()).given,
    );
    final next = fmtInput(left);
    if (next == auto) return;
    final follow = amount.text == auto;
    auto = next;
    if (follow) amount.text = next;
  }

  void _changed() {
    if (!mounted) return;
    setState(_fill);
  }

  void _pick(int? v) => setState(() {
    other = v == null;
    if (v != null) rate = v;
    _fill();
  });

  Future<void> give() async {
    final r = context.repo;
    final v = parseAmount(amount.text);
    final acc = await chooseAccount(
      context,
      'Ambil dari dompet',
      r.accounts.where((a) => a.type == AccountType.asset).toList(),
    );
    if (acc == null || !mounted) return;
    if (_rate > 0) {
      r.settings.extra[_key] = _rate;
      await r.saveSettings();
    }
    await r.upsert(
      Txn(
        id: newId(),
        bookId: r.defaultBookId,
        kind: TxKind.expense,
        amount: v,
        categoryId:
            (r.byPath(TxKind.expense, 'Zakat & sedekah/Infak & sedekah') ??
                    r.fallbackCategory(TxKind.expense))
                ?.id,
        accountId: acc.id,
        occurredAt: DateTime.now(),
        memo: 'Sedekah',
      ),
    );
    if (!mounted) return;
    toast(context, 'Sedekah dicatat');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final base = parseAmount(income.text);
    final given = sedekahMonth(context.repo, DateTime.now()).given;
    final goal = _goal, left = max(0, goal - given);
    final note = TextStyle(color: context.c.mute, fontSize: 13);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Hitung sedekah',
          subtitle: 'Sisihkan sebagian dari pemasukanmu',
        ),
        panelBody([
          moneyField(context, income, 'Pemasukan'),
          const SizedBox(height: 4),
          Text(source, style: note),
          const SizedBox(height: 16),
          Text(
            'Mau menyisihkan berapa persen?',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          for (final v in sedekahRates)
            _RateRow(
              label: '${fmtQty(v / 100)}%',
              value: m(sedekahOf(base, v)),
              selected: !other && rate == v,
              onTap: () => _pick(v),
            ),
          _RateRow(
            label: 'Persen lain',
            value: other && _rate > 0 ? m(goal) : '',
            selected: other,
            onTap: () => _pick(null),
          ),
          if (other) ...[
            const SizedBox(height: 4),
            TextField(
              controller: custom,
              maxLength: 5,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Persen dari pemasukan',
                suffixText: '%',
                counterText: '',
              ),
            ),
          ],
          const SizedBox(height: 12),
          ResultBox(
            label: goal > 0 && left == 0
                ? 'Niat bulan ini sudah tercapai'
                : 'Yang belum disedekahkan',
            value: m(left),
            rows: [
              SumRow('Niat sedekah (${fmtQty(_rate / 100)}%)', m(goal)),
              SumRow('Diberikan bulan ini', m(given)),
            ],
          ),
          const SizedBox(height: 16),
          moneyField(context, amount, 'Sedekah sekarang'),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: parseAmount(amount.text) <= 0
                ? null
                : () => once(this, give),
            child: const Text('Catat sedekah'),
          ),
          const SizedBox(height: 12),
          Text(
            'Sedekah itu sukarela, tidak ada persen yang wajib. Yang dihitung sudah diberikan adalah catatan infak, sedekah, dan wakaf. Zakat dihitung terpisah.',
            style: note,
          ),
        ]),
      ],
    );
  }
}

/// Satu pilihan persen beserta nominalnya.
class _RateRow extends StatelessWidget {
  const _RateRow({
    required this.label,
    required this.value,
    required this.selected,
    required this.onTap,
  });
  final String label, value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? c.brandSoft : c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: selected ? c.brand : c.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Text(
                      label,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          value,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontFeatures: moneyFeatures,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 18,
                      child: selected
                          ? Icon(PhB.check, size: 18, color: c.brand)
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
