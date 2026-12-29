import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/invest_ops.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/invest.dart';
import '../../platform/rates.dart';
import '../widgets/common.dart';
import 'form_parts.dart';
import 'input_parts.dart';
import 'invest_parts.dart';
import 'invest_plan_sheets.dart';

Future<void> openTrade(
  BuildContext c,
  Investment i, {
  InvestTrade? existing,
  TradeKind kind = TradeKind.buy,
  int amount = 0,
  int fee = 0,
}) => existing != null && !existing.hasMoney
    ? openAdjust(c, i, existing: existing)
    : showPanel(
        c,
        (_) => TradeSheet(
          investment: i,
          existing: existing,
          kind: kind,
          amount: amount,
          fee: fee,
        ),
      );

class TradeSheet extends StatefulWidget {
  const TradeSheet({
    super.key,
    required this.investment,
    this.existing,
    this.kind = TradeKind.buy,
    this.amount = 0,
    this.fee = 0,
  });
  final Investment investment;
  final InvestTrade? existing;
  final TradeKind kind;

  /// Isian awal, mis. dari jadwal nabung rutin atau perkiraan bunga.
  final int amount, fee;
  @override
  State<TradeSheet> createState() => _TradeSheetState();
}

class _TradeSheetState extends State<TradeSheet> {
  Investment get i => context.repo.live(widget.investment);
  late final k = investKindOf(i.kind);
  late TradeKind kind = widget.existing?.kind ?? widget.kind;
  late DateTime at = widget.existing?.at ?? dayOf(DateTime.now());
  final qty = TextEditingController();
  final price = TextEditingController();
  final total = TextEditingController();
  final fee = TextEditingController();
  final note = TextEditingController();
  final fx = TextEditingController();
  String? account;
  bool ready = false;

  /// Biaya diisi sendiri; tidak lagi dihitung dari persen dompetnya.
  bool feeTyped = false;

  /// Yang terakhir diketik antara jumlah dan harga; menentukan mana yang
  /// menyesuaikan saat total diketik langsung.
  bool priceLed = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ready) return;
    ready = true;
    final r = context.repo;
    final e = widget.existing;
    if (e != null) {
      if (e.qty > 0) qty.text = fmtUnits(e.qty / k.lot);
      if (e.fx != null) fx.text = priceInput(e.fx!);
      if (e.price > 0) price.text = priceInput(e.price / _fx);
      feeTyped = true;
      total.text = fmtInput(e.amount);
      fee.text = fmtInput(e.fee);
      note.text = e.note;
      account = tradeAccountId(r, e.id);
      priceLed = false;
      return;
    }
    final q = quoteAt(i, at);
    if (q?.fx != null && cur != null) fx.text = priceInput(q!.fx!);
    if (q != null && (cur == null || q.fx != null)) {
      price.text = priceInput(q.price / _fx);
    }
    // Dompet yang terakhir dipakai untuk aset ini, atau dompet utama.
    final last = sortedTrades(i).lastOrNull;
    account = last != null
        ? tradeAccountId(r, last.id)
        : liveAccount(r, i.accountId)?.id ??
              r.accounts
                  .where((a) => a.type == AccountType.asset)
                  .firstOrNull
                  ?.id;
    if (widget.amount <= 0) return;
    total.text = fmtInput(widget.amount);
    if (widget.fee > 0) {
      fee.text = fmtInput(widget.fee);
      feeTyped = true;
    }
    if (kind != TradeKind.income && !k.byValue && _price > 0) {
      if (k.lot == 1) {
        qty.text = fmtUnits(widget.amount / _price, digits: _digits);
      } else {
        // Saham dibeli per lot utuh: sebanyak yang cukup dengan uangnya.
        final lots = widget.amount ~/ (_price * k.lot);
        qty.text = lots == 0 ? '' : '$lots';
        total.text = fmtInput((lots * k.lot * _price).round());
      }
    }
    _autoFee();
  }

  int get _digits => k.key == 'crypto' ? 8 : 4;

  /// Biaya dari persen yang diatur di dompet penyimpan asetnya.
  void _autoFee() {
    if (feeTyped) return;
    final r = context.repo;
    final w = liveAccount(r, i.accountId) ?? liveAccount(r, account);
    final pct = switch (kind) {
      TradeKind.buy => w?.buyFee ?? 0,
      TradeKind.sell => w?.sellFee ?? 0,
      _ => 0.0,
    };
    fee.text = fmtInput((parseAmount(total.text) * pct / 100).round());
  }

  Future<void> _fetchFx() async {
    final q = await RateService.instance.quote(context.repo, cur!);
    if (!mounted) return;
    if (q == null) {
      return toast(context, 'Kurs belum bisa diambil. Isi sendiri dulu.');
    }
    fx.text = priceInput(q.neat);
    _fromParts(byPrice: true);
  }

  @override
  void dispose() {
    for (final c in [qty, price, total, fee, note, fx]) {
      c.dispose();
    }
    super.dispose();
  }

  double get _qty => (parseUnits(qty.text) ?? 0) * k.lot;

  /// Mata uang harganya; null = rupiah.
  String? get cur => i.currency;
  double get _fx => cur == null ? 1 : parseUnits(fx.text) ?? 0;

  /// Harga per unit dalam rupiah.
  double get _price => (parseUnits(price.text) ?? 0) * _fx;

  void _fromParts({required bool byPrice}) => setState(() {
    priceLed = byPrice;
    if (_qty > 0 && _price > 0) total.text = fmtInput((_qty * _price).round());
    _autoFee();
  });

  void _fromTotal() => setState(() {
    _autoFee();
    final t = parseAmount(total.text);
    if (t <= 0) return;
    // Saham dibeli per lot utuh, jadi yang menyesuaikan selalu harganya.
    if (priceLed && _price > 0 && k.lot == 1) {
      qty.text = fmtUnits(t / _price, digits: _digits);
    } else if (_qty > 0 && _fx > 0) {
      price.text = priceInput(t / _qty / _fx);
    }
  });

  /// Akibat dari isian sekarang: modal rata-rata yang baru, atau untung dari
  /// penjualan ini.
  (String, Color?)? _impact(Money m) {
    final amount = parseAmount(total.text);
    if (k.byValue || kind == TradeKind.income || amount <= 0 || _qty <= 0) {
      return null;
    }
    final e = widget.existing;
    final t = InvestTrade(
      id: e?.id ?? 'baru',
      kind: kind,
      at: at,
      qty: _qty,
      amount: amount,
      fee: parseAmount(fee.text),
    );
    final x = Investment.fromJson(i.toJson())
      ..trades.removeWhere((y) => y.id == t.id);
    final before = investStat(x, at);
    x.trades.add(t);
    if (!tradesValid(x.trades)) return null;
    if (kind == TradeKind.buy) {
      if (!before.held) return null;
      final s = investStat(x, at);
      return (
        'Modal rata-rata jadi ${priceText(m, s.cost / s.qty)}, sebelumnya ${priceText(m, before.cost / before.qty)}.'
            .replaceAll('Rp ', 'Rp\u00a0'),
        null,
      );
    }
    Realized? sold;
    investStat(x, at, onSell: (y) => y.trade.id == t.id ? sold = y : null);
    if (sold == null || sold!.cost <= 0) return null;
    final gain = sold!.gain.round();
    return (
      '${gain < 0 ? 'Rugi' : 'Untung'} dari penjualan ini ${gainText(m, gain, gain / sold!.cost)}.',
      gainColor(context, gain),
    );
  }

  Future<void> save() => once(this, _save);

  Future<void> _save() async {
    final r = context.repo;
    final amount = parseAmount(total.text);
    if (amount <= 0) {
      return toast(
        context,
        k.byValue || kind == TradeKind.income ? 'Isi nominal' : 'Isi total',
      );
    }
    if (at.isAfter(DateTime.now())) {
      return toast(context, 'Tanggal belum terjadi');
    }
    var q = 0.0;
    if (kind != TradeKind.income) {
      if (k.byValue) {
        // Tanpa jumlah: nominal dibagi harga saat itu supaya kenaikan nilai
        // yang sudah dicatat tidak ikut mengalikan uang baru.
        final e = widget.existing;
        final p = e != null && e.price > 0 && dayOf(e.at) == dayOf(at)
            ? e.price
            : priceAt(i, at) ?? 1;
        q = amount / p;
        final most = sellableAt(i, at, except: e?.id);
        // Selisih pembulatan rupiah saat mencairkan semuanya.
        if (kind == TradeKind.sell && (q - most).abs() * p < 1) q = most;
      } else {
        q = _qty;
        if (q <= 0) return toast(context, 'Isi jumlah ${k.inputUnit}');
      }
    }
    final t = InvestTrade(
      id: widget.existing?.id ?? newId(),
      kind: kind,
      at: at,
      qty: q,
      amount: amount,
      fee: parseAmount(fee.text),
      note: note.text.trim(),
      fx: cur != null && _fx > 0 && kind != TradeKind.income ? _fx : null,
    );
    if (t.cash <= 0) return toast(context, 'Biaya lebih besar dari nilainya');
    if (!tradesValid([
      for (final x in i.trades)
        if (x.id != t.id) x,
      t,
    ])) {
      final most = sellableAt(i, at, except: t.id);
      return toast(
        context,
        kind != TradeKind.sell
            ? 'Jumlah ini kurang untuk penjualan yang sudah dicatat'
            : k.byValue
            ? 'Paling banyak ${moneyOf(context)((most * (priceAt(i, at) ?? 1)).round())} yang bisa dicairkan'
            : 'Paling banyak ${qtyLabel(k, most)} yang bisa dijual',
      );
    }
    final nav = Navigator.of(context);
    haptic(context);
    await saveTrade(r, i, t, accountId: account);
    if (mounted) nav.pop();
  }

  Future<void> delete() async {
    final r = context.repo;
    final nav = Navigator.of(context);
    final ms = ScaffoldMessenger.of(context);
    final e = widget.existing!;
    if (!tradesValid(i.trades.where((x) => x.id != e.id))) {
      return toast(context, 'Hapus dulu penjualan yang memakai pembelian ini');
    }
    final snap = await deleteTrade(r, i, e);
    nav.pop();
    undoSnack(ms, r, snap, 'Catatan dihapus');
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final income = kind == TradeKind.income;
    final units = !income && !k.byValue;
    final cash = kind == TradeKind.buy
        ? parseAmount(total.text) + parseAmount(fee.text)
        : parseAmount(total.text) - parseAmount(fee.text);
    final most = kind == TradeKind.sell
        ? sellableAt(i, at, except: widget.existing?.id)
        : 0.0;
    final knows = r.accounts.any((a) => a.id == account);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(i.name, subtitle: k.label),
        panelBody([
          Segmented<TradeKind>(
            segments: [
              const ButtonSegment(value: TradeKind.buy, label: Text('Beli')),
              ButtonSegment(
                value: TradeKind.sell,
                label: Text(k.byValue ? 'Cairkan' : 'Jual'),
              ),
              const ButtonSegment(
                value: TradeKind.income,
                label: Text('Hasil'),
              ),
            ],
            selected: {kind},
            onSelectionChanged: (s) => setState(() {
              kind = s.first;
              _autoFee();
            }),
          ),
          if (income) ...[
            const SizedBox(height: 8),
            Text(
              'Dividen, bunga, atau kupon yang kamu terima.',
              style: TextStyle(color: context.c.mute, fontSize: 13),
            ),
          ],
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
          if (units) ...[
            decimalField(
              qty,
              'Jumlah',
              suffix: k.inputUnit,
              onChanged: (_) => _fromParts(byPrice: false),
            ),
            if (most > 0)
              LinkRow(
                child: LinkButton(
                  'Jual semua, ${qtyLabel(k, most)}',
                  onPressed: () {
                    qty.text = fmtUnits(most / k.lot);
                    _fromParts(byPrice: false);
                  },
                ),
              ),
            const SizedBox(height: 12),
            decimalField(
              price,
              'Harga per ${k.unit}',
              suffix: cur,
              onChanged: (_) => _fromParts(byPrice: true),
            ),
            if (cur != null) ...[
              const SizedBox(height: 12),
              decimalField(
                fx,
                'Kurs 1 $cur dalam rupiah',
                onChanged: (_) => _fromParts(byPrice: true),
              ),
              LinkRow(
                child: LinkButton(
                  'Ambil kurs hari ini',
                  icon: PhB.arrowsClockwise,
                  onPressed: () => once(this, _fetchFx),
                ),
              ),
            ],
            const SizedBox(height: 12),
          ],
          TextField(
            controller: total,
            keyboardType: TextInputType.number,
            inputFormatters: [ThousandsFormatter()],
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 18,
              fontFeatures: moneyFeatures,
            ),
            decoration: InputDecoration(
              labelText: units ? 'Total' : 'Nominal',
              prefixText: '${m.s.currencySymbol} ',
            ),
            onChanged: (_) => _fromTotal(),
          ),
          if (k.byValue && most > 0)
            LinkRow(
              child: LinkButton(
                'Cairkan semua, ${m.tight((most * (priceAt(i, at) ?? 1)).round())}',
                onPressed: () => setState(
                  () => total.text = fmtInput(
                    (most * (priceAt(i, at) ?? 1)).round(),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: fee,
            keyboardType: TextInputType.number,
            inputFormatters: [ThousandsFormatter()],
            decoration: InputDecoration(
              labelText: income
                  ? 'Pajak atau potongan (opsional)'
                  : 'Biaya dan pajak (opsional)',
              prefixText: '${m.s.currencySymbol} ',
            ),
            onChanged: (_) => setState(() => feeTyped = true),
          ),
          if (_impact(m) case final x?) ...[
            const SizedBox(height: 8),
            Text(
              x.$1,
              style: TextStyle(
                color: x.$2 ?? context.c.mute,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            key: ValueKey(kind),
            isExpanded: true,
            icon: const Icon(PhB.caretDown, size: 16),
            initialValue: knows ? account : null,
            decoration: InputDecoration(
              labelText: kind == TradeKind.buy ? 'Dibayar dari' : 'Masuk ke',
            ),
            items: [
              for (final a in r.accounts)
                DropdownMenuItem(
                  value: a.id,
                  child: Text(a.name, overflow: TextOverflow.ellipsis),
                ),
              const DropdownMenuItem(
                child: Text(
                  'Tanpa mengubah dompet',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            onChanged: (v) => setState(() {
              account = v;
              _autoFee();
            }),
          ),
          const SizedBox(height: 8),
          Text(
            !knows
                ? kind == TradeKind.buy
                      ? 'Cocok untuk aset yang sudah kamu punya. Saldo dompet tidak berubah.'
                      : 'Saldo dompet tidak berubah.'
                : kind == TradeKind.buy
                ? 'Saldo berkurang ${m.tight(cash)}. Tidak dihitung sebagai pengeluaran.'
                : income
                ? 'Saldo bertambah ${m.tight(cash)} dan dicatat sebagai pemasukan.'
                : 'Saldo bertambah ${m.tight(cash)}. Tidak dihitung sebagai pemasukan.',
            style: TextStyle(color: context.c.mute, fontSize: 13),
          ),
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
