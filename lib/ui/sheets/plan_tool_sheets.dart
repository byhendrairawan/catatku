import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../domain/health.dart';
import '../../domain/invest.dart';
import '../../domain/loan.dart';
import '../../domain/net_worth.dart';
import '../../domain/plan_tools.dart';
import '../widgets/common.dart';
import '../widgets/fx.dart';
import '../widgets/sum_row.dart';
import 'form_parts.dart' show panelBody, parseAmount;
import 'input_parts.dart' show fmtInput, moneyField;
import 'money_plan_sheets.dart' show numberField, sheetGap, sheetNote, spanText;
import 'txn_detail.dart' show openTxnDetail;

Future<void> openRunway(BuildContext c) =>
    showPanel(c, (_) => const RunwaySheet());
Future<void> openAmortization(BuildContext c) =>
    showPanel(c, (_) => const AmortSheet());
Future<void> openYearlyBills(BuildContext c) =>
    showPanel(c, (_) => const YearlyBillSheet());
Future<void> openCardInstallments(BuildContext c) =>
    showPanel(c, (_) => const CardInstallSheet());
Future<void> openCheapest(BuildContext c) =>
    showPanel(c, (_) => const CheapestSheet());
Future<void> openMilestones(BuildContext c) =>
    showPanel(c, (_) => const MilestoneSheet());

Widget _muted(BuildContext context, String text) =>
    Text(text, style: TextStyle(color: context.c.mute));

// -------------------------------------------------------- bertahan tanpa gaji

class RunwaySheet extends StatefulWidget {
  const RunwaySheet({super.key});
  @override
  State<RunwaySheet> createState() => _RunwaySheetState();
}

class _RunwaySheetState extends State<RunwaySheet> {
  final savings = TextEditingController(),
      living = TextEditingController(),
      installments = TextEditingController(),
      other = TextEditingController(),
      change = TextEditingController(text: '0');
  bool invest = false;
  int _invest = 0;
  late final all = [savings, living, installments, other, change];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (living.text.isNotEmpty) return;
    final r = context.repo;
    final now = DateTime.now();
    final h = financeHealth(r, now);
    _invest = portfolio(r.investments, now).value;
    if (h.liquid > 0) savings.text = fmtInput(h.liquid);
    // Rata-rata belanja sudah termasuk cicilan yang dicatat; dipisah supaya
    // biaya hidupnya bisa diubah tanpa mengubah cicilan.
    final life = h.expense - h.installments;
    if (life > 0) living.text = fmtInput(life);
    if (h.installments > 0) installments.text = fmtInput(h.installments);
  }

  @override
  void dispose() {
    for (final t in all) {
      t.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader(
        'Bertahan tanpa gaji',
        subtitle: 'Kalau berhenti kerja atau pindah kota',
      ),
      panelBody([
        moneyField(context, savings, 'Uang siap pakai'),
        if (_invest > 0)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Hitung investasi juga'),
            value: invest,
            onChanged: (v) => setState(() => invest = v),
          ),
        sheetGap,
        moneyField(context, living, 'Biaya hidup per bulan'),
        sheetGap,
        numberField(change, 'Perubahan biaya hidup', '%'),
        const SizedBox(height: 4),
        Text(
          'Mis. -30 bila pindah ke kota yang lebih murah.',
          style: TextStyle(color: context.c.mute, fontSize: 13),
        ),
        sheetGap,
        moneyField(context, installments, 'Cicilan yang tetap dibayar'),
        sheetGap,
        moneyField(context, other, 'Pemasukan lain per bulan (usaha, sewa)'),
        const SizedBox(height: 16),
        ListenableBuilder(
          listenable: Listenable.merge(all),
          builder: (context, _) => _result(context),
        ),
      ]),
    ],
  );

  Widget _result(BuildContext context) {
    final m = moneyOf(context);
    final pct = double.tryParse(change.text.replaceAll(',', '.')) ?? 0;
    final need = needAfter(
      parseAmount(living.text),
      pct.clamp(-90, 300).toDouble(),
      parseAmount(installments.text),
    );
    final have = parseAmount(savings.text) + (invest ? _invest : 0);
    if (need <= 0) {
      return _muted(
        context,
        'Isi biaya hidup per bulan untuk melihat hasilnya.',
      );
    }
    final months = runwayMonths(have, need, other: parseAmount(other.text));
    final whole = months?.floor();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResultBox(
          label: months == null
              ? 'Pemasukan lain sudah cukup'
              : 'Bisa bertahan',
          value: months == null
              ? 'Tidak habis'
              : whole == 0
              ? 'Kurang dari sebulan'
              : spanText(whole!),
          rows: [
            SumRow('Kebutuhan per bulan', m(need)),
            SumRow('Uang yang dipakai', m(have)),
          ],
        ),
        sheetNote(
          context,
          'Patokan umum: siapkan 6 bulan kebutuhan sebelum berhenti kerja, '
          '12 bulan bila memulai usaha.',
        ),
      ],
    );
  }
}

// ------------------------------------------------------------- tabel cicilan

class AmortSheet extends StatefulWidget {
  const AmortSheet({super.key});
  @override
  State<AmortSheet> createState() => _AmortSheetState();
}

class _AmortSheetState extends State<AmortSheet> {
  final principal = TextEditingController(),
      rate = TextEditingController(text: '9'),
      tenor = TextEditingController(text: '120'),
      extra = TextEditingController();
  LoanMethod method = LoanMethod.annuity;
  bool all = false;
  late final fields = [principal, rate, tenor, extra];

  @override
  void dispose() {
    for (final t in fields) {
      t.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader(
        'Tabel cicilan',
        subtitle: 'Pokok dan bunga tiap bulan, dan kalau dilunasi lebih cepat',
      ),
      panelBody([
        moneyField(context, principal, 'Pokok pinjaman'),
        sheetGap,
        Segmented<LoanMethod>(
          segments: const [
            ButtonSegment(value: LoanMethod.annuity, label: Text('Anuitas')),
            ButtonSegment(value: LoanMethod.flat, label: Text('Flat')),
          ],
          selected: {method},
          onSelectionChanged: (v) => setState(() => method = v.first),
        ),
        sheetGap,
        numberField(rate, 'Bunga per tahun', '%'),
        sheetGap,
        numberField(tenor, 'Lama cicilan', 'bulan', whole: true),
        sheetGap,
        moneyField(context, extra, 'Bayar lebih tiap bulan (opsional)'),
        const SizedBox(height: 16),
        ListenableBuilder(
          listenable: Listenable.merge(fields),
          builder: (context, _) => _result(context),
        ),
      ]),
    ],
  );

  Widget _result(BuildContext context) {
    final m = moneyOf(context);
    final p = parseAmount(principal.text);
    final n = parseAmount(tenor.text).clamp(0, 600);
    final r = parseRate(rate.text).clamp(0, 100).toDouble();
    final base = amortize(p, r, n, method);
    if (base.rows.isEmpty) {
      return _muted(context, 'Isi pokok, bunga, dan lama cicilan.');
    }
    final add = parseAmount(extra.text);
    final fast = add > 0 ? amortize(p, r, n, method, extra: add) : null;
    final rows = all ? base.rows : base.rows.take(12).toList();
    final c = context.c;
    TextStyle cell([bool head = false]) => TextStyle(
      fontSize: 13,
      color: head ? c.mute : c.ink,
      fontWeight: head ? FontWeight.w600 : FontWeight.normal,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResultBox(
          label: 'Cicilan per bulan',
          value: m(base.rows.first.pay),
          rows: [
            SumRow('Total bunga', m(base.interest)),
            SumRow('Total dibayar', m(base.paid)),
            if (fast != null) ...[
              SumRow(
                'Lunas lebih cepat',
                spanText(base.months - fast.months),
                bold: true,
              ),
              SumRow(
                'Hemat bunga',
                m(base.interest - fast.interest),
                bold: true,
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        Table(
          columnWidths: const {0: IntrinsicColumnWidth()},
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(
              children: [
                for (final h in ['Bln', 'Bunga', 'Pokok', 'Sisa'])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      h,
                      style: cell(true),
                      textAlign: h == 'Bln' ? TextAlign.start : TextAlign.end,
                    ),
                  ),
              ],
            ),
            for (final x in rows)
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8, top: 4, bottom: 4),
                    child: Text('${x.month}', style: cell()),
                  ),
                  for (final v in [x.interest, x.principal, x.left])
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(m.tight(v), style: cell()),
                    ),
                ],
              ),
          ],
        ),
        if (base.rows.length > 12)
          TextButton(
            onPressed: () => setState(() => all = !all),
            child: Text(all ? 'Tampilkan 12 bulan' : 'Tampilkan semua bulan'),
          ),
      ],
    );
  }
}

// -------------------------------------------------------- dana tagihan tahunan

class YearlyBillSheet extends StatelessWidget {
  const YearlyBillSheet({super.key});
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final l = yearlyBills(context.repo, DateTime.now());
    final per = l.fold<int>(0, (a, b) => a + b.perMonth);
    final ready = l.fold<int>(0, (a, b) => a + b.ready);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Dana tagihan tahunan',
          subtitle: 'Tagihan besar yang jarang, dicicil sendiri tiap bulan',
        ),
        panelBody([
          if (l.isEmpty)
            const EmptyLine(
              icon: 'cal',
              text:
                  'Belum ada tagihan 3 bulanan atau tahunan. Tambahkan di '
                  'Tagihan, mis. pajak kendaraan atau asuransi, dengan '
                  'pengulangan tiap tahun.',
            )
          else ...[
            ResultBox(
              label: 'Sisihkan per bulan',
              value: m(per),
              rows: [SumRow('Semestinya sudah terkumpul', m(ready))],
            ),
            const SizedBox(height: 12),
            for (final b in l)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(b.name),
                subtitle: Text(
                  '${m(b.amount)} tiap ${b.cycle == 12 ? 'tahun' : '${b.cycle} bulan'} · '
                  'berikutnya ${fdate(b.next)}',
                ),
                trailing: Text(
                  '${m(b.perMonth)}/bln',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            sheetNote(
              context,
              'Simpan di kantong atau target tersendiri supaya saat jatuh tempo '
              'uangnya sudah ada.',
            ),
          ],
        ]),
      ],
    );
  }
}

// ------------------------------------------------------------- cicilan 0%

class CardInstallSheet extends StatefulWidget {
  const CardInstallSheet({super.key});
  @override
  State<CardInstallSheet> createState() => _CardInstallSheetState();
}

class _CardInstallSheetState extends State<CardInstallSheet> {
  Future<void> _mark() async {
    final r = context.repo;
    final m = moneyOf(context);
    final list = installable(r, DateTime.now());
    if (list.isEmpty) {
      return toast(
        context,
        'Belum ada belanja kartu kredit atau paylater di atas Rp300.000 '
        'dalam setahun terakhir.',
      );
    }
    final t = await showPanel<dynamic>(
      context,
      (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PanelHeader('Pilih belanja yang dicicil'),
          panelBody([
            for (final x in list.take(30))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(x.memo.isEmpty ? 'Belanja kartu' : x.memo),
                subtitle: Text(
                  '${fdate(x.occurredAt)} · ${r.account(x.accountId)?.name ?? ''}',
                ),
                trailing: Text(m(x.amount)),
                onTap: () => Navigator.pop(ctx, x),
              ),
          ]),
        ],
      ),
    );
    if (t == null || !mounted) return;
    final n = await showPanel<int>(
      context,
      (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PanelHeader('Dicicil berapa bulan?'),
          panelBody([
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final k in const [3, 6, 9, 12, 18, 24, 36])
                  ActionChip(
                    label: Text('$k bulan'),
                    onPressed: () => Navigator.pop(ctx, k),
                  ),
              ],
            ),
          ]),
        ],
      ),
    );
    if (n == null || !mounted) return;
    setTenor(t, n);
    await r.upsert(t);
    if (mounted) setState(() {});
  }

  Future<void> _unmark(CardInstallment c) async {
    final r = context.repo;
    setTenor(c.txn, 0);
    await r.upsert(c.txn);
    if (!mounted) return;
    setState(() {});
    toast(context, 'Tanda cicilan dilepas');
  }

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final l = cardInstallments(context.repo, DateTime.now());
    final open = l.where((c) => !c.done);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Cicilan kartu',
          subtitle: 'Belanja kartu kredit atau paylater yang dicicil 0%',
        ),
        panelBody([
          if (l.isEmpty)
            const EmptyLine(
              icon: 'credit',
              text:
                  'Belum ada belanja yang ditandai dicicil. Tandai belanja kartu '
                  'yang kamu ambil cicilan 0% supaya sisa dan tanggal lunasnya '
                  'terpantau.',
            )
          else ...[
            ResultBox(
              label: 'Ditagih bulan ini',
              value: m(installmentsThisMonth(l)),
              rows: [
                SumRow(
                  'Sisa semua cicilan',
                  m(open.fold<int>(0, (a, c) => a + c.left)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final c in l)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(c.txn.memo.isEmpty ? 'Belanja kartu' : c.txn.memo),
                subtitle: Text(
                  c.done
                      ? 'Lunas · ${c.account}'
                      : '${m(c.perMonth)}/bln · ${c.paid} dari ${c.tenor} bulan · '
                            'lunas ${bulanPanjang[c.lastMonth.month - 1]} ${c.lastMonth.year}',
                ),
                trailing: c.done ? null : Text(m(c.left)),
                onTap: () => openTxnDetail(context, c.txn),
                onLongPress: () => _unmark(c),
              ),
            sheetNote(
              context,
              'Tekan lama untuk melepas tanda cicilan. Catatan belanjanya tetap.',
            ),
          ],
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _mark,
            icon: const Icon(PhB.plus, size: 18),
            label: const Text('Tandai belanja yang dicicil'),
          ),
        ]),
      ],
    );
  }
}

// ------------------------------------------------------------- toko termurah

class CheapestSheet extends StatelessWidget {
  const CheapestSheet({super.key});
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final l = cheapestStores(context.repo, DateTime.now()).take(20).toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Toko termurah',
          subtitle: 'Dari struk yang pernah di-scan, 6 bulan terakhir',
        ),
        panelBody([
          if (l.isEmpty)
            const EmptyLine(
              icon: 'receipt',
              text:
                  'Belum ada barang yang dibeli di dua toko berbeda. Scan struk '
                  'belanja dan isi nama tokonya di catatan.',
            )
          else ...[
            for (final c in l)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  c.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${c.best.store} ${m(c.best.price)} · '
                  '${c.worst.store} ${m(c.worst.price)}',
                ),
                trailing: Text(
                  'hemat ${fmtPercent(c.savingPct)}',
                  style: TextStyle(
                    color: context.c.brand,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            sheetNote(
              context,
              'Harga satuan terakhir di tiap toko. Ukuran atau merek yang '
              'berbeda bisa membuat harganya tidak sebanding.',
            ),
          ],
        ]),
      ],
    );
  }
}

// ------------------------------------------------------------ tonggak kekayaan

class MilestoneSheet extends StatefulWidget {
  const MilestoneSheet({super.key});
  @override
  State<MilestoneSheet> createState() => _MilestoneSheetState();
}

class _MilestoneSheetState extends State<MilestoneSheet> {
  late final Milestones ms;
  bool _told = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_told) return;
    _told = true;
    final r = context.repo;
    ms = milestonesOf(
      netWorthHistory(
        r.accounts,
        r.allTxns,
        DateTime.now(),
        months: 24,
        investments: r.investments,
        debts: r.debts,
        assets: r.assets,
      ),
    );
    // Rayakan sekali untuk tonggak baru yang belum pernah dilihat.
    final top = ms.reached.isEmpty ? 0 : ms.reached.last.$1;
    final seen = (r.settings.extra['nw_milestone'] as num?)?.toInt() ?? 0;
    if (top > seen) {
      r.settings.extra['nw_milestone'] = top;
      r.saveSettings().ignore();
      if (seen > 0) {
        final m = moneyOf(context);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            showCelebration(
              context,
              'Tonggak ${m.tight(top)} tercapai',
              subtitle: 'Kekayaan bersihmu sekarang ${m(ms.now)}.',
            );
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final next = ms.next, months = ms.monthsToNext;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Tonggak kekayaan',
          subtitle: 'Kekayaan bersih yang naik setahap demi setahap',
        ),
        panelBody([
          ResultBox(
            label: 'Kekayaan bersih sekarang',
            value: m(ms.now),
            rows: [
              if (next != null) SumRow('Tonggak berikutnya', m(next)),
              if (next != null)
                SumRow(
                  'Perkiraan tercapai',
                  months == null ? 'belum naik' : spanText(months),
                  bold: true,
                ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: ms.progress, minHeight: 8),
          ),
          const SizedBox(height: 12),
          for (final (v, at) in ms.reached.reversed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(PhF.checkCircle, color: context.c.brand),
              title: Text(m.tight(v)),
              subtitle: Text(
                at == null
                    ? 'Sudah tercapai'
                    : 'Tercapai ${bulanPanjang[at.month - 1]} ${at.year}',
              ),
            ),
          sheetNote(
            context,
            'Kekayaan bersih = semua dompet, investasi, aset, dan piutang '
            'dikurangi utang. Perkiraan memakai kenaikan rata-rata per bulan.',
          ),
        ]),
      ],
    );
  }
}
