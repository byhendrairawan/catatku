import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/invest_ops.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/errors.dart';
import '../../domain/invest.dart';
import '../../domain/invest_income.dart';
import '../../domain/invest_mix.dart';
import '../../domain/invest_return.dart';
import '../../platform/files.dart';
import '../../platform/invest_xlsx.dart';
import '../widgets/common.dart';
import '../widgets/guard.dart';
import '../widgets/sum_row.dart';
import 'invest_parts.dart';
import 'invest_editor.dart';
import 'invest_trade_sheet.dart';
import 'invest_detail.dart';
import 'form_parts.dart';
import 'account_editor.dart';
import 'input_parts.dart';
import 'txn_editor.dart';
import 'wallet_sheet.dart' show openWallet;

Widget _hint(BuildContext c, String text) =>
    Text(text, style: TextStyle(color: c.c.mute, fontSize: 13));

// ================================================================ bonus, pecah saham

Future<void> openAdjust(
  BuildContext c,
  Investment i, {
  InvestTrade? existing,
}) => showPanel(c, (_) => AdjustSheet(investment: i, existing: existing));

/// Unit bertambah tanpa membayar, atau jumlahnya berubah karena saham dipecah.
class AdjustSheet extends StatefulWidget {
  const AdjustSheet({super.key, required this.investment, this.existing});
  final Investment investment;
  final InvestTrade? existing;
  @override
  State<AdjustSheet> createState() => _AdjustSheetState();
}

class _AdjustSheetState extends State<AdjustSheet> {
  late final k = investKindOf(widget.investment.kind);
  late final shares = k.key == 'stock' || k.key == 'foreign';
  late TradeKind kind = widget.existing?.kind ?? TradeKind.bonus;
  late DateTime at = widget.existing?.at ?? dayOf(DateTime.now());
  late bool merge = (widget.existing?.ratio ?? 1) < 1;
  late final qty = TextEditingController(
    text: (widget.existing?.qty ?? 0) > 0 ? fmtUnits(widget.existing!.qty) : '',
  );
  late final ratio = TextEditingController(
    text: switch (widget.existing?.ratio ?? 1) {
      1 => '',
      final v => fmtUnits(v < 1 ? 1 / v : v, digits: 4),
    },
  );
  late final note = TextEditingController(text: widget.existing?.note);

  @override
  void dispose() {
    qty.dispose();
    ratio.dispose();
    note.dispose();
    super.dispose();
  }

  Investment get i => context.repo.live(widget.investment);

  Future<void> save() async {
    if (at.isAfter(DateTime.now())) {
      return toast(context, 'Tanggal belum terjadi');
    }
    final split = kind == TradeKind.split;
    final n = parseUnits(split ? ratio.text : qty.text) ?? 0;
    if (split ? n <= 1 : n <= 0) {
      return toast(
        context,
        split ? 'Isi angka lebih dari 1' : 'Isi jumlah ${k.unit}',
      );
    }
    final t = InvestTrade(
      id: widget.existing?.id ?? newId(),
      kind: kind,
      at: at,
      qty: split ? 0 : n,
      amount: 0,
      ratio: !split ? 1 : (merge ? 1 / n : n),
      note: note.text.trim(),
    );
    if (!tradesValid([
      for (final x in i.trades)
        if (x.id != t.id) x,
      t,
    ])) {
      return toast(
        context,
        'Jumlah ini kurang untuk penjualan yang sudah dicatat',
      );
    }
    final nav = Navigator.of(context);
    await saveTrade(context.repo, i, t);
    if (mounted) nav.pop();
  }

  Future<void> delete() async {
    final r = context.repo;
    final nav = Navigator.of(context);
    final ms = ScaffoldMessenger.of(context);
    final e = widget.existing!;
    if (!tradesValid(i.trades.where((x) => x.id != e.id))) {
      return toast(context, 'Hapus dulu penjualan yang memakai unit ini');
    }
    final snap = await deleteTrade(r, i, e);
    nav.pop();
    undoSnack(ms, r, snap, 'Catatan dihapus');
  }

  @override
  Widget build(BuildContext context) {
    final split = kind == TradeKind.split;
    final now = investStat(i, at);
    final n = parseUnits(split ? ratio.text : qty.text) ?? 0;
    // Yang sudah tercatat tidak dihitung dua kali.
    final base = widget.existing == null ? now.qty : 0.0;
    final after = n <= 0 || base <= 0
        ? 0.0
        : split
        ? base * (merge ? 1 / n : n)
        : base + n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(i.name, subtitle: 'Jumlah berubah tanpa jual beli'),
        panelBody([
          if (shares) ...[
            Segmented<TradeKind>(
              segments: const [
                ButtonSegment(value: TradeKind.bonus, label: Text('Bonus')),
                ButtonSegment(
                  value: TradeKind.split,
                  label: Text('Pecah saham'),
                ),
              ],
              selected: {kind},
              onSelectionChanged: (s) => setState(() => kind = s.first),
            ),
            const SizedBox(height: 12),
          ],
          _hint(
            context,
            split
                ? 'Jumlah lembar berubah, harga per lembarnya menyesuaikan. Modalmu tetap.'
                : shares
                ? 'Saham bonus atau dividen berupa saham. Modal rata-rata jadi lebih rendah.'
                : 'Misalnya hadiah staking atau bonus unit. Modal rata-rata jadi lebih rendah.',
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: dateChip(
              context,
              'Tanggal',
              at,
              (d) => setState(() => at = d ?? at),
              clearable: false,
            ),
          ),
          const SizedBox(height: 12),
          if (split) ...[
            decimalField(
              ratio,
              merge ? 'Berapa lembar jadi 1' : '1 lembar jadi berapa',
              hint: 'Contoh: 5',
              onChanged: (_) => setState(() {}),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: merge,
              title: const Text('Sahamnya digabung'),
              subtitle: const Text('Reverse split: jumlah lembar berkurang'),
              onChanged: (v) => setState(() => merge = v),
            ),
          ] else
            decimalField(
              qty,
              'Jumlah tambahan',
              suffix: k.unit,
              onChanged: (_) => setState(() {}),
            ),
          if (after > 0) ...[
            const SizedBox(height: 8),
            _hint(
              context,
              'Dari ${fmtUnits(base, digits: 4)} menjadi ${fmtUnits(after, digits: 4)} ${k.unit}.',
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: note,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Catatan (opsional)',
              counterText: '',
            ),
          ),
          saveRow(
            context,
            onSave: save,
            onDelete: widget.existing == null ? null : delete,
          ),
        ]),
      ],
    );
  }
}

// ================================================================ nabung rutin, batas harga

Future<void> openAssetPlan(BuildContext c, Investment i) =>
    showPanel(c, (_) => AssetPlanSheet(investment: i));

class AssetPlanSheet extends StatefulWidget {
  const AssetPlanSheet({super.key, required this.investment});
  final Investment investment;
  @override
  State<AssetPlanSheet> createState() => _AssetPlanSheetState();
}

class _AssetPlanSheetState extends State<AssetPlanSheet> {
  late final Investment first = widget.investment;
  late final amount = TextEditingController(text: fmtInput(first.planAmount));
  late int day = first.planAmount > 0 ? first.planDay : DateTime.now().day;
  late final high = TextEditingController(text: _price(first.priceHigh));
  late final low = TextEditingController(text: _price(first.priceLow));

  String _price(double v) => v <= 0 ? '' : fmtUnits(v, digits: 4);

  @override
  void dispose() {
    amount.dispose();
    high.dispose();
    low.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final r = context.repo;
    final up = parseUnits(high.text) ?? 0, down = parseUnits(low.text) ?? 0;
    if (up > 0 && down >= up) {
      return toast(context, 'Batas rugi harus di bawah target harga');
    }
    final i = r.live(widget.investment);
    final v = parseAmount(amount.text);
    if (v > 0 && (i.planAmount == 0 || i.planDay != day)) {
      i.planSince = DateTime.now();
    }
    if (v == 0) i.planSince = null;
    i
      ..planAmount = v
      ..planDay = day
      ..priceHigh = up
      ..priceLow = down;
    final nav = Navigator.of(context);
    await r.upsert(i);
    if (mounted) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final k = investKindOf(first.kind);
    final p = priceAt(first, DateTime.now());
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          k.byValue ? 'Nabung rutin' : 'Nabung rutin dan batas harga',
          subtitle: first.name,
        ),
        panelBody([
          moneyField(context, amount, 'Nominal tiap bulan (opsional)'),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            isExpanded: true,
            icon: const Icon(PhB.caretDown, size: 16),
            initialValue: day,
            decoration: const InputDecoration(labelText: 'Setiap tanggal'),
            items: [
              for (var d = 1; d <= 31; d++)
                DropdownMenuItem(value: d, child: Text('$d')),
            ],
            onChanged: (v) => setState(() => day = v ?? day),
          ),
          const SizedBox(height: 8),
          _hint(
            context,
            'Kamu diingatkan pada tanggalnya. Pembeliannya tetap kamu catat sendiri, jadi angkanya selalu sesuai kenyataan.',
          ),
          if (!k.byValue) ...[
            const SizedBox(height: 20),
            const SectionTitle('Batas harga'),
            const SizedBox(height: 8),
            _hint(
              context,
              '${p == null ? '' : 'Harga terakhir ${priceText(m, p)}. '}Tandanya muncul di halaman Investasi setelah harganya diperbarui.',
            ),
            const SizedBox(height: 12),
            decimalField(
              high,
              'Target harga per ${k.unit} (opsional)',
              suffix: first.currency == null ? null : 'rupiah',
            ),
            const SizedBox(height: 12),
            decimalField(
              low,
              'Batas rugi per ${k.unit} (opsional)',
              suffix: first.currency == null ? null : 'rupiah',
            ),
          ],
          saveRow(context, onSave: save),
        ]),
      ],
    );
  }
}

// ================================================================ susunan target

Future<void> openMix(BuildContext c) => showPanel(c, (_) => const MixSheet());

/// Mengatur susunan yang diinginkan dan melihat cara menyeimbangkannya.
class MixSheet extends StatefulWidget {
  const MixSheet({super.key});
  @override
  State<MixSheet> createState() => _MixSheetState();
}

class _MixSheetState extends State<MixSheet> {
  Map<String, int> target = {};
  bool ready = false, edit = false;
  final add = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ready) return;
    ready = true;
    target = context.repo.settings.investMix;
    edit = target.isEmpty;
  }

  @override
  void dispose() {
    add.dispose();
    super.dispose();
  }

  int get sum => target.values.fold(0, (a, b) => a + b);

  Future<void> save() async {
    if (sum != 0 && sum != 100) {
      return toast(context, 'Jumlahnya harus 100%, sekarang $sum%');
    }
    final r = context.repo;
    r.settings.investMix = {
      for (final e in target.entries)
        if (e.value > 0) e.key: e.value,
    };
    await r.saveSettings();
    if (!mounted) return;
    if (sum == 0) return Navigator.pop(context);
    setState(() => edit = false);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader(
        'Susunan target',
        subtitle: 'Bagian tiap jenis aset yang kamu inginkan',
      ),
      panelBody(edit ? _editor(context) : _result(context)),
    ],
  );

  List<Widget> _editor(BuildContext context) => [
    _hint(context, 'Mulai dari contoh, lalu sesuaikan. Ini bukan saran beli.'),
    const SizedBox(height: 8),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (name, _, mix) in mixIdeas)
          ActionChip(
            label: Text(name),
            onPressed: () => setState(() => target = {...mix}),
          ),
      ],
    ),
    for (final (name, use, mix) in mixIdeas)
      if (target.length == mix.length &&
          mix.entries.every((e) => target[e.key] == e.value))
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: _hint(context, '$name: ${use.toLowerCase()}.'),
        ),
    const SizedBox(height: 12),
    for (final k in investKinds)
      Row(
        children: [
          Expanded(child: Text(k.label)),
          IconButton(
            tooltip: 'Kurangi ${k.label}',
            icon: const Icon(PhB.minus, size: 16),
            onPressed: (target[k.key] ?? 0) <= 0
                ? null
                : () => setState(
                    () => target[k.key] = (target[k.key]! - 5).clamp(0, 100),
                  ),
          ),
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(44),
            child: Text(
              '${target[k.key] ?? 0}%',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontFeatures: moneyFeatures,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Tambah ${k.label}',
            icon: const Icon(PhB.plus, size: 16),
            onPressed: sum >= 100
                ? null
                : () => setState(
                    () => target[k.key] = ((target[k.key] ?? 0) + 5).clamp(
                      0,
                      100,
                    ),
                  ),
          ),
        ],
      ),
    const Divider(height: 24),
    SumRow('Jumlah', '$sum%', bold: true),
    if (sum != 100)
      _hint(
        context,
        sum < 100 ? 'Masih kurang ${100 - sum}%.' : 'Lebih ${sum - 100}%.',
      ),
    saveRow(
      context,
      onSave: save,
      onDelete: context.repo.settings.investMix.isEmpty
          ? null
          : () {
              target = {};
              return save();
            },
    ),
  ];

  List<Widget> _result(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final now = DateTime.now();
    final fresh = parseAmount(add.text);
    final gaps = rebalance(r.investments, target, now, add: fresh);
    final total = gaps.fold(0, (a, g) => a + g.have);
    return [
      TextField(
        controller: add,
        keyboardType: TextInputType.number,
        inputFormatters: [ThousandsFormatter()],
        decoration: InputDecoration(
          labelText: 'Uang yang mau ditambahkan (opsional)',
          prefixText: '${m.s.currencySymbol} ',
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 8),
      _hint(
        context,
        fresh > 0
            ? 'Uang baru dibagi ke jenis yang masih kurang, tanpa menjual apa pun.'
            : 'Yang perlu dibeli dan dijual supaya susunannya tepat. Lebih hemat biaya bila cukup menambah yang kurang.',
      ),
      const SizedBox(height: 12),
      for (final g in gaps)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      g.kind.label,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          g.move == 0
                              ? total > 0 && g.have / total * 100 > g.target + 1
                                    ? 'Sudah lebih'
                                    : 'Pas'
                              : '${g.move > 0 ? 'Beli' : 'Jual'} ${m(g.move.abs())}',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: g.move == 0
                                ? context.c.mute
                                : g.move > 0
                                ? context.c.income
                                : context.c.expense,
                            fontFeatures: moneyFeatures,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ProgressBar(
                value: total <= 0 ? 0 : g.have / total,
                color: toneOf(g.kind.color, dark: context.c.dark),
              ),
              const SizedBox(height: 4),
              _hint(
                context,
                'Sekarang ${total <= 0 ? '0%' : fmtPercent(g.have / total)}, target ${g.target}%',
              ),
            ],
          ),
        ),
      const SizedBox(height: 8),
      LinkRow(
        child: LinkButton(
          'Ubah target',
          icon: PhR.pencilSimple,
          onPressed: () => setState(() => edit = true),
        ),
      ),
    ];
  }
}

// ================================================================ dompet investasi

Future<void> openPlace(BuildContext c, String accountId) =>
    showPanel(c, (_) => PlaceSheet(accountId));

/// Isi satu dompet investasi: uang yang belum dibelikan dan asetnya.
class PlaceSheet extends StatelessWidget {
  const PlaceSheet(this.accountId, {super.key});
  final String accountId;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final a = liveAccount(r, accountId);
    if (a == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Dompet ini sudah dihapus.'),
      );
    }
    final m = moneyOf(context);
    final now = DateTime.now();
    final cash = r.balanceOf(a);
    final p =
        investPlaces(
          r.investments,
          now,
          (id) => id == a.id,
        ).where((x) => x.accountId == a.id).firstOrNull ??
        InvestPlace(a.id);
    final own = a.kind == 'investment';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          a.name,
          subtitle: 'Isi dompet investasi',
          trailing: IconButton(
            tooltip: 'Ubah dompet',
            icon: const Icon(PhR.pencilSimple),
            onPressed: () {
              final nav = Navigator.of(context)..pop();
              showPanel(nav.context, (_) => AccountEditor(existing: a));
            },
          ),
        ),
        panelBody([
          ResultBox(
            label: own ? 'Kas dan aset' : 'Nilai aset',
            value: m(own ? cash + p.value : p.value),
            rows: [
              SumRow(own ? 'Kas belum dibelikan' : 'Saldo dompet', m(cash)),
              SumRow('Nilai aset', m(p.value)),
              if (p.assets.isNotEmpty)
                SumRow(
                  p.gain < 0 ? 'Rugi belum dijual' : 'Untung belum dijual',
                  gainText(m, p.gain, p.gainRatio),
                ),
              if (a.buyFee > 0 || a.sellFee > 0)
                SumRow(
                  'Biaya beli / jual',
                  '${fmtUnits(a.buyFee, digits: 3)}% / ${fmtUnits(a.sellFee, digits: 3)}%',
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => openTxnEditor(
                  context,
                  kind: TxKind.transfer,
                  toAccountId: a.id,
                ),
                child: const Text('Isi saldo'),
              ),
              OutlinedButton(
                onPressed: () => openInvestmentEditor(context, place: a.id),
                child: const Text('Tambah aset'),
              ),
              OutlinedButton(
                onPressed: () => openWallet(context, a),
                child: const Text('Riwayat saldo'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const SectionTitle('Aset di sini'),
          const SizedBox(height: 4),
          if (p.assets.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Belum ada. Pilih dompet ini di "Disimpan di" saat menambah atau mengubah aset.',
                style: TextStyle(color: context.c.mute),
              ),
            ),
          for (final (i, s) in p.assets) AssetRow(i, s),
        ]),
      ],
    );
  }
}

/// Satu aset di daftar: nama, jumlah, nilai, dan untung ruginya.
class AssetRow extends StatelessWidget {
  const AssetRow(this.i, this.s, {super.key});
  final Investment i;
  final InvestStat s;
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final k = investKindOf(i.kind);
    final big = isBigText(context);
    final q = s.held ? qtyLabel(k, s.qty) : '';
    final figures = Column(
      crossAxisAlignment: big
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            m(s.held ? s.value : s.realized + s.income),
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 15,
              fontFeatures: moneyFeatures,
            ),
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            s.held ? gainText(m, s.gain, s.gainRatio) : 'hasil akhir',
            style: TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 13,
              color: s.held ? gainColor(context, s.gain) : context.c.mute,
              fontFeatures: moneyFeatures,
            ),
          ),
        ),
      ],
    );
    return InkWell(
      borderRadius: context.look.small,
      onTap: () => openInvestment(context, i),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            IconTile(icon: k.icon, color: k.color, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    i.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    q.isEmpty ? k.label : q,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.c.mute, fontSize: 13),
                  ),
                  if (big) ...[const SizedBox(height: 4), figures],
                ],
              ),
            ),
            if (!big) ...[
              const SizedBox(width: 12),
              // Nama mendapat sisa ruang; angka panjang diperkecil.
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 168),
                child: figures,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ================================================================ rekap tahunan

Future<void> openInvestReport(BuildContext c) =>
    showPanel(c, (_) => const InvestReportSheet());

/// Hasil per tahun dan berkas Excel-nya.
class InvestReportSheet extends StatefulWidget {
  const InvestReportSheet({super.key});
  @override
  State<InvestReportSheet> createState() => _InvestReportSheetState();
}

class _InvestReportSheetState extends State<InvestReportSheet> {
  Future<void> _export() async {
    if (!await confirmIdentity(context, 'Simpan laporan investasi') ||
        !mounted) {
      return;
    }
    final r = context.repo;
    final now = DateTime.now();
    try {
      final ok = await saveFile(
        'investasi-${ymd(now)}.xlsx',
        buildInvestXlsx(r, now),
        mime:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (ok && mounted) toast(context, 'Laporan investasi disimpan');
    } catch (e) {
      if (mounted) {
        toast(context, 'Laporan belum tersimpan. ${friendlyError(e)}');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final years = investYears(context.repo.investments, DateTime.now());
    String signed(int v) => m(v, sign: v > 0 ? '+' : '');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Rekap investasi',
          subtitle: 'Hasil yang sudah jadi uang, per tahun',
        ),
        panelBody([
          if (years.isEmpty)
            const EmptyLine(
              icon: 'invest',
              text: 'Rekapnya muncul setelah ada pembelian pertama',
            ),
          for (final (n, y) in years.indexed) ...[
            if (n > 0) const Divider(height: 24),
            SectionTitle('${y.year}'),
            const SizedBox(height: 4),
            SumRow('Dibelikan', m(y.bought)),
            if (y.sold > 0) SumRow('Diterima dari penjualan', m(y.sold)),
            if (y.sold > 0) SumRow('Untung/rugi terjual', signed(y.realized)),
            if (y.income != 0)
              SumRow('Dividen, bunga, kupon', signed(y.income)),
            if (y.fees > 0) SumRow('Biaya jual beli', m(y.fees)),
            if (y.withheld > 0) SumRow('Potongan dari hasil', m(y.withheld)),
            SumRow('Hasil bersih', signed(y.realized + y.income), bold: true),
          ],
          if (years.isNotEmpty) ...[
            const SizedBox(height: 12),
            _hint(
              context,
              'Biaya jual beli sudah masuk ke untung ruginya. Nilai aset per 31 Desember untuk SPT ada di Rekap SPT.',
            ),
            const SizedBox(height: 16),
            SheetAction(
              label: 'Simpan sebagai Excel',
              icon: PhB.arrowDown,
              onPressed: () => once(this, _export),
            ),
          ],
        ]),
      ],
    );
  }
}

// ================================================================ jadwal

/// Yang akan datang: bunga, jatuh tempo, dan nabung rutin.
class EventRow extends StatelessWidget {
  const EventRow(this.e, {super.key});
  final InvestEvent e;
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final (icon, what, sign) = switch (e.kind) {
      InvestEventKind.coupon => ('percent', 'Bunga, perkiraan', '+'),
      InvestEventKind.due => ('clock', 'Jatuh tempo', ''),
      InvestEventKind.plan => ('repeat', 'Nabung rutin', ''),
    };
    final big = isBigText(context);
    final amount = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        m(e.amount, sign: sign),
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: sign == '+' ? context.c.income : null,
          fontFeatures: moneyFeatures,
        ),
      ),
    );
    return InkWell(
      borderRadius: context.look.small,
      onTap: () => e.kind == InvestEventKind.plan
          ? openTrade(context, e.asset, amount: e.amount)
          : openInvestment(context, e.asset),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            IconTile(
              icon: icon,
              color: investKindOf(e.asset.kind).color,
              size: 40,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.asset.name,
                    maxLines: big ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${fdate(e.on)}, ${what.toLowerCase()}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.c.mute, fontSize: 13),
                  ),
                  if (big) amount,
                ],
              ),
            ),
            if (!big) ...[
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: amount,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ================================================================ pembanding

Future<void> openBench(BuildContext c) =>
    showPanel(c, (_) => const BenchSheet());

/// Mengisi bunga pembanding.
class BenchSheet extends StatefulWidget {
  const BenchSheet({super.key});
  @override
  State<BenchSheet> createState() => _BenchSheetState();
}

class _BenchSheetState extends State<BenchSheet> {
  final rate = TextEditingController();
  bool ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ready) return;
    ready = true;
    final v = context.repo.settings.investBench;
    if (v > 0) rate.text = fmtUnits(v, digits: 3);
  }

  @override
  void dispose() {
    rate.dispose();
    super.dispose();
  }

  Future<void> _save(double v) async {
    if (v > 100) return toast(context, 'Persennya paling banyak 100');
    final r = context.repo;
    r.settings.investBench = v;
    await r.saveSettings();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader(
        'Pembanding',
        subtitle: 'Andai semua uangnya ditaruh di tempat berbunga tetap',
      ),
      panelBody([
        decimalField(
          rate,
          'Bunga setahun setelah pajak',
          suffix: '%',
          autofocus: true,
        ),
        const SizedBox(height: 8),
        _hint(
          context,
          'Misalnya bunga deposito di bankmu. Bunga 5% dengan pajak 20% berarti isi 4.',
        ),
        saveRow(
          context,
          onSave: () => _save(parseUnits(rate.text) ?? 0),
          onDelete: context.repo.settings.investBench > 0
              ? () => _save(0)
              : null,
        ),
      ]),
    ],
  );
}
