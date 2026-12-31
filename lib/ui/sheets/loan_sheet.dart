import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart' show newId;
import '../../domain/calc.dart' show addMonths;
import '../../domain/health.dart';
import '../../domain/loan.dart';
import '../widgets/common.dart';
import '../widgets/sum_row.dart';
import 'form_parts.dart' show panelBody, parseAmount;
import 'debt_sheets.dart' show DebtEditor;
import 'input_parts.dart' show moneyField;

/// Simulasi cicilan: hitung cicilan dari bunga, atau bunga asli dari cicilan.
Future<void> openLoan(BuildContext c) => showPanel(c, (_) => const LoanSheet());

class LoanSheet extends StatefulWidget {
  const LoanSheet({super.key});
  @override
  State<LoanSheet> createState() => _LoanSheetState();
}

class _LoanSheetState extends State<LoanSheet> {
  bool check = false;
  LoanMethod method = LoanMethod.annuity;
  final price = TextEditingController();
  final down = TextEditingController();
  final rate = TextEditingController();
  final tenor = TextEditingController(text: '12');
  final pay = TextEditingController();
  late final all = Listenable.merge([price, down, rate, tenor, pay]);

  @override
  void dispose() {
    for (final t in [price, down, rate, tenor, pay]) {
      t.dispose();
    }
    super.dispose();
  }

  LoanResult? get result {
    final p = parseAmount(price.text) - parseAmount(down.text);
    final n = parseAmount(tenor.text).clamp(0, 600);
    if (check) {
      final x = parseAmount(pay.text);
      return p <= 0 || n <= 0 || x <= 0 ? null : LoanResult(p, n, x);
    }
    return loan(p, parseRate(rate.text), n, method);
  }

  Future<void> save(LoanResult x) async {
    final d = Debt(id: newId(), person: 'Cicilan baru', amount: x.total)
      ..tenor = x.tenor
      ..installment = x.installment;
    await context.repo.upsert(d);
    if (!mounted) return;
    final nav = Navigator.of(context);
    final host = nav.context;
    nav.pop();
    // Langsung dibuka supaya namanya bisa diganti dan tanggalnya dicek.
    // ignore: use_build_context_synchronously
    showPanel(host, (_) => DebtEditor(existing: d)).ignore();
  }

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final c = context.c;
    Widget number(
      TextEditingController t,
      String label,
      String suffix, {
      bool whole = false,
    }) => TextField(
      controller: t,
      maxLength: 6,
      keyboardType: TextInputType.numberWithOptions(decimal: !whole),
      // Bulan dan tahun bulat: "1,5" jangan terbaca 15.
      inputFormatters: [
        if (whole) FilteringTextInputFormatter.allow(RegExp(r'^\d*')),
      ],
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        counterText: '',
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Simulasi cicilan',
          subtitle: 'KPR, motor, HP, paylater, atau pinjaman bank',
        ),
        panelBody([
          Segmented<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Hitung cicilan')),
              ButtonSegment(value: true, label: Text('Cek bunga asli')),
            ],
            selected: {check},
            onSelectionChanged: (v) => setState(() => check = v.first),
          ),
          const SizedBox(height: 12),
          moneyField(context, price, 'Harga atau pinjaman'),
          const SizedBox(height: 12),
          moneyField(context, down, 'Uang muka (opsional)'),
          const SizedBox(height: 12),
          if (check)
            moneyField(context, pay, 'Cicilan per bulan')
          else
            number(rate, 'Bunga per tahun', '%'),
          const SizedBox(height: 12),
          number(tenor, 'Lama cicilan', 'bulan', whole: true),
          if (!check) ...[
            const SizedBox(height: 12),
            Segmented<LoanMethod>(
              segments: const [
                ButtonSegment(
                  value: LoanMethod.annuity,
                  label: Text('Bunga efektif'),
                ),
                ButtonSegment(
                  value: LoanMethod.flat,
                  label: Text('Bunga flat'),
                ),
              ],
              selected: {method},
              onSelectionChanged: (v) => setState(() => method = v.first),
            ),
            const SizedBox(height: 4),
            Text(
              method == LoanMethod.annuity
                  ? 'Dipakai KPR: bunga dihitung dari sisa pinjaman'
                  : 'Dipakai leasing motor dan pinjaman tunai: bunga dihitung dari pinjaman awal',
              style: TextStyle(color: c.mute, fontSize: 13),
            ),
          ],
          const SizedBox(height: 16),
          ListenableBuilder(
            listenable: all,
            builder: (context, _) {
              final x = result;
              if (x == null) {
                return Text(
                  'Isi harga, ${check ? 'cicilan' : 'bunga'}, dan lama cicilan untuk melihat hasilnya.',
                  style: TextStyle(color: c.mute),
                );
              }
              final inc = monthlyAverage(context.repo, DateTime.now()).income;
              final eff =
                  '${x.effectiveRate.toStringAsFixed(1).replaceAll('.', ',')}% per tahun';
              final short = x.total < x.principal;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ResultBox(
                    label: check
                        ? 'Bunga yang sebenarnya'
                        : 'Cicilan per bulan',
                    value: check ? eff : m(x.installment),
                    rows: [
                      SumRow('Pinjaman', m(x.principal)),
                      SumRow('Total bunga', m(x.interest)),
                      SumRow('Total dibayar', m(x.total), bold: true),
                      if (!check && method == LoanMethod.flat)
                        SumRow('Setara bunga efektif', eff),
                      if (inc > 0)
                        SumRow(
                          'Dari pemasukanmu',
                          fmtPercent(x.installment / inc),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    short
                        ? 'Total cicilan lebih kecil dari pinjaman. Cek lagi angkanya.'
                        : inc > 0 && x.installment / inc > .3
                        ? 'Cicilan ini memakan lebih dari 30% pemasukanmu. Pertimbangkan uang muka lebih besar.'
                        : 'Belum termasuk biaya admin, provisi, dan asuransi.',
                    style: TextStyle(color: c.mute, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: short ? null : () => once(this, () => save(x)),
                    icon: const Icon(PhB.check, size: 18),
                    label: const Text('Catat sebagai cicilan'),
                  ),
                ],
              );
            },
          ),
        ]),
      ],
    );
  }
}

/// Rencana lunas: utang terkecil dihabisi lebih dulu.
Future<void> openPayoff(BuildContext c) =>
    showPanel(c, (_) => const PayoffSheet());

class PayoffSheet extends StatefulWidget {
  const PayoffSheet({super.key});
  @override
  State<PayoffSheet> createState() => _PayoffSheetState();
}

class _PayoffSheetState extends State<PayoffSheet> {
  final extra = TextEditingController();

  @override
  void dispose() {
    extra.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final c = context.c;
    final now = DateTime.now();
    final debts = openDebtsOf(context.repo, now);
    final plain = plainMonths(debts);
    final left = debts.fold<int>(0, (a, d) => a + d.remaining);
    final must = debts.fold<int>(0, (a, d) => a + d.minimum);
    String when(int months) {
      final d = addMonths(DateTime(now.year, now.month), months);
      return '${bulan[d.month - 1]} ${d.year}';
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Rencana lunas utang',
          subtitle:
              'Yang terkecil dilunasi dulu, lalu dananya pindah ke berikutnya',
        ),
        panelBody([
          if (debts.isEmpty)
            const EmptyState(
              icon: 'handshake',
              mood: Mood.coin,
              title: 'Tidak ada utang',
              subtitle: 'Kalau nanti ada cicilan atau tagihan kartu, rencananya muncul di sini',
            )
          else ...[
            SumRow('Sisa utang', m(left)),
            SumRow('Cicilan wajib per bulan', m(must)),
            if (debts.any((d) => d.rate > 0))
              Text(
                'Tagihan kartu kredit yang belum lunas dihitung berbunga 1,75% per bulan.',
                style: TextStyle(color: c.mute, fontSize: 13),
              ),
            const SizedBox(height: 12),
            moneyField(context, extra, 'Tambahan per bulan'),
            const SizedBox(height: 16),
            ListenableBuilder(
              listenable: extra,
              builder: (context, _) {
                final p = snowball(debts, parseAmount(extra.text));
                final n = p.months;
                if (n == null) {
                  return Text(
                    'Isi tambahan per bulan supaya semua utang bisa lunas.',
                    style: TextStyle(color: c.mute),
                  );
                }
                final faster = plain == null ? 0 : plain - n;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ResultBox(
                      label: 'Bebas utang',
                      value: when(n),
                      rows: [
                        SumRow('Lama', '$n bulan lagi'),
                        if (faster > 0) SumRow('Lebih cepat', '$faster bulan'),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Urutan lunas',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    for (final (i, (d, k)) in p.finish.indexed)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 16,
                              backgroundColor: c.brandSoft,
                              child: Text(
                                '${i + 1}',
                                style: TextStyle(
                                  color: c.brand,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    d.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${m.tight(d.remaining)} · lunas ${when(k)}',
                                    style: TextStyle(
                                      color: c.mute,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Text(
              'Bunga kartu kredit dan paylater yang terus berjalan belum dihitung, jadi bayar lebih cepat bila bisa.',
              style: TextStyle(color: c.mute, fontSize: 13),
            ),
          ],
        ]),
      ],
    );
  }
}
