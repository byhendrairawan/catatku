import 'dart:math' show max;

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart' show fmtQty, parseQty;
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart' show newId;
import '../../domain/zakat.dart' show nisabPenghasilan2026;
import '../../domain/health.dart' show monthlyAverage;
import '../../domain/sedekah.dart';
import '../widgets/common.dart';
import '../widgets/sum_row.dart';
import 'txn_sheets.dart' show chooseAccount;
import 'form_parts.dart' show panelBody, parseAmount;
import 'input_parts.dart' show fmtInput, moneyField;

/// Yang wajib (zakat penghasilan) dan yang sukarela (sedekah) dari pemasukan,
/// lalu catat yang diberikan.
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
  bool other = false, ready = false, rules = false;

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
    if (_rate > 0) {
      r.settings.extra[_key] = _rate;
      await r.saveSettings();
    }
    if (!mounted) return;
    final ok = await _record(
      parseAmount(amount.text),
      'Zakat & sedekah/Infak & sedekah',
      'Sedekah',
    );
    if (!ok || !mounted) return;
    toast(context, 'Sedekah dicatat');
    Navigator.pop(context);
  }

  /// Lembarnya tetap terbuka, siapa tahu mau lanjut bersedekah.
  Future<void> payZakat(int v) async {
    final ok = await _record(v, 'Zakat & sedekah/Zakat', 'Zakat penghasilan');
    if (ok && mounted) toast(context, 'Pembayaran zakat dicatat');
  }

  Future<bool> _record(int v, String path, String memo) async {
    final r = context.repo;
    final acc = await chooseAccount(
      context,
      'Ambil dari dompet',
      r.accounts.where((a) => a.type == AccountType.asset).toList(),
    );
    if (acc == null) return false;
    await r.upsert(
      Txn(
        id: newId(),
        bookId: r.defaultBookId,
        kind: TxKind.expense,
        amount: v,
        categoryId:
            (r.byPath(TxKind.expense, path) ??
                    r.fallbackCategory(TxKind.expense))
                ?.id,
        accountId: acc.id,
        occurredAt: DateTime.now(),
        memo: memo,
      ),
    );
    return true;
  }

  /// Bagian yang wajib menurut aturan Islam, beserta dasarnya.
  List<Widget> _duty(int base, SedekahMonth month) {
    final m = moneyOf(context);
    final saved = context.repo.settings.extra['zakat_nisab'] as num?;
    final nisab = saved == null || saved <= 0
        ? nisabPenghasilan2026
        : saved.toInt();
    final d = incomeDuty(
      income: base,
      nisab: nisab,
      yearIncome: month.yearIncome,
      yearZakat: month.yearZakat,
    );
    final left = d.duty == Duty.due ? max(0, d.amount - month.zakat) : 0;
    final say = switch (d.duty) {
      Duty.due =>
        'Dari pemasukan ${m.tight(base)}, yang wajib dikeluarkan 2,5% karena sudah mencapai nisab.',
      Duty.yearly =>
        'Bulan ini di bawah nisab, tetapi pemasukan 12 bulan terakhir ${m.tight(month.yearIncome)} sudah mencapai nisab setahun ${m.tight(nisab * 12)} dan belum ada zakat yang tercatat. Zakatnya 2,5% dari penghasilan bersih setahun, jadi bisa lebih kecil dari perkiraan ini.',
      Duty.none =>
        base <= 0
            ? 'Isi pemasukan untuk melihat yang wajib.'
            : 'Pemasukan ${m.tight(base)} belum mencapai nisab, jadi tidak ada yang wajib bulan ini. Sedekah tetap boleh berapa pun.',
    };
    return [
      ResultBox(
        label: switch (d.duty) {
          Duty.due => left == 0 ? 'Sudah ditunaikan' : 'Wajib dikeluarkan',
          Duty.yearly => 'Perkiraan zakat setahun',
          Duty.none => 'Belum wajib',
        },
        value: m(left > 0 ? left : d.amount),
        rows: [
          SumRow('Nisab sebulan', m(nisab)),
          if (month.zakat > 0) ...[
            if (d.duty == Duty.due) SumRow('Zakat 2,5%', m(d.amount)),
            SumRow('Dibayar bulan ini', m(month.zakat)),
          ],
        ],
      ),
      const SizedBox(height: 8),
      Text(say, style: TextStyle(color: context.c.mute, fontSize: 13)),
      if (left > 0) ...[
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () => once(this, () => payZakat(left)),
          child: const Text('Catat zakat'),
        ),
      ],
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(() => rules = !rules),
          icon: FoldCaret(PhB.caretDown, open: rules),
          label: const Text('Dasar aturannya'),
        ),
      ),
      Reveal(
        open: rules,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 4),
            const _Rule(
              'Zakat penghasilan wajib',
              'Gaji, honor, upah, dan jasa yang halal wajib dizakati 2,5% bila mencapai nisab senilai 85 gram emas. Sumber: Fatwa MUI No. 3 Tahun 2003 dan PMA No. 31 Tahun 2019.',
            ),
            _Rule(
              'Nisab 2026',
              '${m.tight(nisabPenghasilan2026)} sebulan atau ${m.tight(nisabPenghasilan2026 * 12)} setahun, dihitung dari penghasilan kotor. Sumber: SK Ketua BAZNAS No. 15 Tahun 2026.${nisab == nisabPenghasilan2026 ? '' : ' Di sini dipakai angka yang kamu ubah di kalkulator zakat.'}',
            ),
            const _Rule(
              'Bila sebulan belum mencapai nisab',
              'Penghasilan dikumpulkan setahun, lalu dizakati bila penghasilan bersihnya mencapai nisab. Sumber: Fatwa MUI No. 3 Tahun 2003.',
            ),
            const _Rule(
              'Infak dan sedekah sunnah',
              'Tidak ada nisab dan tidak ada persen yang wajib. Zakat harta dan zakat fitrah dihitung terpisah.',
            ),
            Text(
              'Ini perkiraan dari catatanmu. Keluarkan dulu uang yang bukan penghasilan, misalnya dapat arisan atau pinjaman. Pendapat ulama bisa berbeda, jadi tanyakan ke amil zakat atau ustaz untuk kepastian.',
              style: TextStyle(
                color: context.c.mute,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final base = parseAmount(income.text);
    final month = sedekahMonth(context.repo, DateTime.now());
    final given = month.given;
    final goal = _goal, left = max(0, goal - given);
    final note = TextStyle(color: context.c.mute, fontSize: 13);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Hitung sedekah',
          subtitle: 'Yang wajib dan yang sukarela dari pemasukanmu',
        ),
        panelBody([
          moneyField(context, income, 'Pemasukan'),
          const SizedBox(height: 4),
          Text(source, style: note),
          const SizedBox(height: 20),
          Text(
            'Wajib: zakat penghasilan',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          ..._duty(base, month),
          const SizedBox(height: 20),
          Text(
            'Sukarela: sedekah',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Text(
            'Tidak ada persen yang wajib. Pilih sesuai kemampuanmu.',
            style: note,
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
        ]),
      ],
    );
  }
}

/// Satu butir aturan.
class _Rule extends StatelessWidget {
  const _Rule(this.title, this.body);
  final String title, body;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(
          body,
          style: TextStyle(color: context.c.mute, fontSize: 13, height: 1.45),
        ),
      ],
    ),
  );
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
            borderRadius: context.look.small,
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
