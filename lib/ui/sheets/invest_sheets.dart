import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/ph.dart';
import '../../core/presets.dart' show currencies;
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/invest_ops.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/txn_links.dart';
import '../../domain/invest.dart';
import '../../domain/invest_income.dart';
import '../../domain/invest_return.dart';
import '../../domain/rates.dart';
import '../../platform/rates.dart';
import '../widgets/common.dart';
import 'invest_plan_sheets.dart';
import 'managers.dart';
import 'plans.dart';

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

/// Persen sebagai isian kolom.
String _percentInput(double v, {bool zero = false}) =>
    v == 0 && !zero ? '' : fmtUnits(v, digits: 3);

/// Jenis yang punya kode di bursa.
const _coded = {'stock', 'foreign', 'crypto'};

/// Harga sebagai isian kolom.
String _priceInput(double p) =>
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

// ================================================================ aset

Future<void> openInvestmentEditor(
  BuildContext c, {
  Investment? existing,
  String? place,
}) => showPanel(c, (_) => InvestmentEditor(existing: existing, place: place));

/// Tambah atau ubah aset. Setelah aset baru disimpan, langsung lanjut ke
/// catatan pembelian pertamanya.
class InvestmentEditor extends StatefulWidget {
  const InvestmentEditor({super.key, this.existing, this.place});
  final Investment? existing;

  /// Dompet penyimpan awal untuk aset baru.
  final String? place;
  @override
  State<InvestmentEditor> createState() => _InvestmentEditorState();
}

class _InvestmentEditorState extends State<InvestmentEditor> {
  late String kind = widget.existing?.kind ?? 'gold';
  late DateTime? due = widget.existing?.due;
  late final name = TextEditingController(text: widget.existing?.name);
  late final note = TextEditingController(text: widget.existing?.note);
  late final code = TextEditingController(text: widget.existing?.code);
  late final rate = TextEditingController(
    text: _percentInput(widget.existing?.rate ?? 0),
  );
  late final tax = TextEditingController(
    text: _percentInput(
      widget.existing == null ? defaultTax(kind) : taxOf(widget.existing!),
      zero: true,
    ),
  );
  late String? place = widget.existing?.accountId ?? widget.place;
  late String? currency = widget.existing?.currency;
  late int every = widget.existing?.payEvery ?? 0;
  late int roll = widget.existing?.rollMonths ?? 0;

  void _setKind(String v) => setState(() {
    // Mengetuk jenis yang sudah dipilih tidak mengembalikan isian ke awal.
    if (v == kind) return;
    kind = v;
    tax.text = _percentInput(defaultTax(v), zero: true);
    // Kupon obligasi biasanya bulanan; bunga deposito di akhir.
    every = v == 'bond' || v == 'p2p' ? 1 : 0;
    if (widget.existing == null) currency = v == 'foreign' ? 'USD' : null;
  });

  @override
  void dispose() {
    for (final c in [name, note, code, rate, tax]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() => once(this, _save);

  Future<void> _save() async {
    final n = name.text.trim();
    if (n.isEmpty) return toast(context, 'Isi nama aset');
    final k = investKindOf(kind);
    final percent = parseUnits(rate.text) ?? 0;
    final cut = parseUnits(tax.text) ?? 0;
    if (k.hasDue && (percent > 100 || cut > 100)) {
      return toast(context, 'Persennya paling banyak 100');
    }
    if (k.hasDue && roll > 0 && due == null) {
      return toast(context, 'Isi tanggal jatuh tempo pertamanya');
    }
    final r = context.repo;
    final nav = Navigator.of(context);
    final i = widget.existing == null
        ? Investment(id: newId(), name: n)
        : r.live(widget.existing!);
    i
      ..name = n
      ..kind = kind
      ..note = note.text.trim()
      ..due = k.hasDue ? due : null
      ..code = _coded.contains(kind) ? code.text.trim() : ''
      ..accountId = place
      ..currency = kind == 'foreign' ? currency : null
      ..rate = k.hasDue ? percent : 0
      ..taxPct = k.hasDue && percent > 0 ? cut : null
      ..payEvery = k.hasDue ? every : 0
      ..rollMonths = k.hasDue ? roll : 0;
    if (kind != 'crypto') i.followCoin = false;
    if (kind != 'gold') i.followGold = false;
    await r.upsert(i);
    if (!mounted) return;
    nav.pop();
    if (widget.existing == null) {
      await showPanel<void>(nav.context, (_) => TradeSheet(investment: i));
    }
  }

  Future<void> delete() async {
    final r = context.repo;
    final i = r.live(widget.existing!);
    final nav = Navigator.of(context);
    final ms = ScaffoldMessenger.of(context);
    final n = i.trades.where((t) => tradeTxn(r, t.id) != null).length;
    final ok = await showPop<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus ${i.name}?'),
        content: Text(
          n == 0
              ? 'Semua catatan jual dan belinya ikut terhapus.'
              : 'Semua catatan jual dan belinya ikut terhapus, termasuk $n transaksi di dompet. Saldo dompet kembali seperti sebelum transaksi itu.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ctx.c.expense),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final snap = await deleteInvestment(r, i);
    nav.pop();
    undoSnack(ms, r, snap, '${i.name} dihapus');
  }

  Widget _months(
    String label,
    int value,
    Map<int, String> options,
    ValueChanged<int> on,
  ) => DropdownButtonFormField<int>(
    key: ValueKey('$label$kind'),
    isExpanded: true,
    icon: const Icon(PhB.caretDown, size: 16),
    initialValue: options.containsKey(value) ? value : 0,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final e in options.entries)
        DropdownMenuItem(value: e.key, child: Text(e.value)),
    ],
    onChanged: (v) => setState(() => on(v ?? 0)),
  );

  @override
  Widget build(BuildContext context) {
    final k = investKindOf(kind);
    // Jenis dengan nominal saja dan jenis dengan unit menyimpan jumlah secara
    // berbeda, jadi tidak bisa saling ditukar setelah ada catatan.
    final locked = widget.existing?.trades.isNotEmpty ?? false;
    final r = context.repo;
    // Akun investasi didahulukan.
    final places = [
      for (final a in r.accounts)
        if (a.kind == 'investment') a,
      for (final a in r.accounts)
        if (a.kind != 'investment' && a.type == AccountType.asset) a,
      for (final a in r.accounts)
        if (a.id == place && a.type != AccountType.asset) a,
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(widget.existing == null ? 'Tambah aset' : 'Ubah aset'),
        panelBody([
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final x in investKinds)
                if (!locked || (x.byValue == k.byValue && x.lot == k.lot))
                  ChoiceChip(
                    avatar: ArtIcon(
                      x.icon,
                      size: 16,
                      color: x == k ? context.c.brand : context.c.mute,
                    ),
                    label: Text(x.label),
                    selected: x == k,
                    showCheckmark: false,
                    onSelected: (_) => _setKind(x.key),
                  ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: name,
            maxLength: 40,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Nama aset',
              hintText: k.hint,
              counterText: '',
            ),
          ),
          if (_coded.contains(kind)) ...[
            const SizedBox(height: 12),
            TextField(
              controller: code,
              maxLength: 12,
              autocorrect: false,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9A-Za-z.]')),
              ],
              decoration: InputDecoration(
                labelText: kind == 'crypto'
                    ? 'Kode koin (opsional)'
                    : 'Kode saham (opsional)',
                hintText: switch (kind) {
                  'crypto' => 'Contoh: BTC',
                  'stock' => 'Contoh: BBCA',
                  _ => 'Contoh: VOO',
                },
                helperText: kind == 'crypto'
                    ? 'Diperlukan untuk mengambil harga pasar'
                    : null,
                counterText: '',
              ),
            ),
          ],
          if (kind == 'foreign') ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              icon: const Icon(PhB.caretDown, size: 16),
              initialValue: currencies.containsKey(currency) ? currency : null,
              decoration: const InputDecoration(
                labelText: 'Mata uang harganya',
              ),
              items: [
                const DropdownMenuItem(child: Text('Rupiah')),
                for (final e in currencies.entries)
                  DropdownMenuItem(
                    value: e.key,
                    child: Text('${e.key} (${e.value})'),
                  ),
              ],
              onChanged: (v) => setState(() => currency = v),
            ),
          ],
          if (k.hasDue) ...[
            const SizedBox(height: 12),
            dateChip(
              context,
              'Jatuh tempo',
              due,
              (d) => setState(() => due = d),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: decimalField(rate, 'Bunga per tahun', suffix: '%'),
                ),
                const SizedBox(width: 12),
                Expanded(child: decimalField(tax, 'Pajak bunga', suffix: '%')),
              ],
            ),
            const SizedBox(height: 4),
            Text(switch (kind) {
              'deposit' => 'Bunga deposito dipotong 20%. Isi 0 bila total simpananmu di bank itu tidak lebih dari Rp 7,5 juta.',
              'bond' => 'Kupon obligasi dan SBN dipotong 10%.',
              _ => 'Bunga P2P umumnya dipotong 15%.',
            }, style: TextStyle(color: context.c.mute, fontSize: 13)),
            const SizedBox(height: 12),
            _months('Bunga dibayar', every, const {
              0: 'Saat jatuh tempo',
              1: 'Tiap bulan',
              3: 'Tiap 3 bulan',
              6: 'Tiap 6 bulan',
              12: 'Tiap tahun',
            }, (v) => every = v),
            const SizedBox(height: 12),
            _months('Perpanjangan otomatis', roll, const {
              0: 'Tidak',
              1: 'Tiap bulan',
              3: 'Tiap 3 bulan',
              6: 'Tiap 6 bulan',
              12: 'Tiap tahun',
            }, (v) => roll = v),
          ],
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            icon: const Icon(PhB.caretDown, size: 16),
            initialValue: r.accounts.any((a) => a.id == place) ? place : null,
            decoration: const InputDecoration(labelText: 'Disimpan di'),
            items: [
              const DropdownMenuItem(child: Text('Belum dipilih')),
              for (final a in places)
                DropdownMenuItem(
                  value: a.id,
                  child: Text(a.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => setState(() => place = v),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: note,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: 'Keterangan (opsional)',
              hintText: 'Tempat simpan, nomor rekening, dan lainnya',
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

// ================================================================ jual, beli, hasil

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
      if (e.fx != null) fx.text = _priceInput(e.fx!);
      if (e.price > 0) price.text = _priceInput(e.price / _fx);
      feeTyped = true;
      total.text = fmtInput(e.amount);
      fee.text = fmtInput(e.fee);
      note.text = e.note;
      account = tradeAccountId(r, e.id);
      priceLed = false;
      return;
    }
    final q = quoteAt(i, at);
    if (q?.fx != null && cur != null) fx.text = _priceInput(q!.fx!);
    if (q != null && (cur == null || q.fx != null)) {
      price.text = _priceInput(q.price / _fx);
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
    fx.text = _priceInput(q.neat);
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
      price.text = _priceInput(t / _qty / _fx);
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

// ================================================================ harga

Future<void> openPrices(BuildContext c, {Investment? only}) =>
    showPanel(c, (_) => PricesSheet(only: only));

/// Mengisi harga hari ini untuk satu atau semua aset sekaligus.
class PricesSheet extends StatefulWidget {
  const PricesSheet({super.key, this.only});
  final Investment? only;
  @override
  State<PricesSheet> createState() => _PricesSheetState();
}

class _PricesSheetState extends State<PricesSheet> {
  final fields = <String, TextEditingController>{};

  /// Kurs per mata uang.
  final rates = <String, TextEditingController>{};
  DateTime at = dayOf(DateTime.now());
  bool busy = false;
  String note = '';

  /// Mengisi kolom emas dengan harga emas dunia; belum disimpan.
  Future<void> fetchGold(List<Investment> gold) async {
    setState(() {
      busy = true;
      note = '';
    });
    final q = await RateService.instance.quote(context.repo, goldCode);
    if (!mounted) return;
    setState(() {
      busy = false;
      if (q == null) {
        note = 'Harga emas belum bisa diambil. Periksa internet, atau isi sendiri.';
        return;
      }
      at = dayOf(DateTime.now());
      for (final i in gold) {
        fields[i.id]?.text = fmtInput(q.perGram.round());
      }
      note =
          'Harga emas dunia ${fdate(q.date)}. Harga jual dan harga beli kembali di toko bisa berbeda.';
    });
  }

  /// Mengisi kolom kripto dengan harga pasar; belum disimpan.
  Future<void> fetchCoins(List<Investment> coins) async {
    setState(() {
      busy = true;
      note = '';
    });
    final got = <String, double>{};
    for (final c in {for (final i in coins) i.code}) {
      if (await RateService.instance.coin(c) case final p?) got[c] = p;
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      if (got.isEmpty) {
        note = 'Harga kripto belum bisa diambil. Periksa internet dan kode koinnya, atau isi sendiri.';
        return;
      }
      at = dayOf(DateTime.now());
      for (final i in coins) {
        if (got[i.code] case final p?) fields[i.id]?.text = _priceInput(p);
      }
      final missing = [
        for (final i in coins)
          if (!got.containsKey(i.code)) i.code,
      ];
      note = missing.isEmpty
          ? 'Harga terakhir di Indodax. Harga di aplikasi lain bisa sedikit berbeda.'
          : 'Harga terakhir di Indodax. Tidak ditemukan: ${missing.toSet().join(', ')}.';
    });
  }

  /// Mengisi kurs semua mata uang; belum disimpan.
  Future<void> fetchRates() async {
    setState(() {
      busy = true;
      note = '';
    });
    final failed = <String>[];
    for (final e in rates.entries.toList()) {
      final q = await RateService.instance.quote(context.repo, e.key);
      if (!mounted) return;
      q == null ? failed.add(e.key) : e.value.text = _priceInput(q.neat);
    }
    setState(() {
      busy = false;
      if (failed.isNotEmpty) {
        note =
            'Kurs ${failed.join(', ')} belum bisa diambil. Isi sendiri dulu.';
      }
    });
  }

  Future<void> follow(Investment i, bool on) async {
    final r = context.repo;
    final x = Investment.fromJson(r.live(i).toJson());
    x.kind == 'crypto' ? x.followCoin = on : x.followGold = on;
    await r.upsert(x);
    if (on) await RateService.instance.updateFollowed(r);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in fields.values.followedBy(rates.values)) {
      c.dispose();
    }
    super.dispose();
  }

  double _rate(Investment i) => parseUnits(rates[i.currency]?.text ?? '') ?? 0;

  Future<void> save(List<Investment> list) => once(this, () => _save(list));

  Future<void> _save(List<Investment> list) async {
    if (at.isAfter(DateTime.now())) {
      return toast(context, 'Tanggal belum terjadi');
    }
    final r = context.repo;
    final nav = Navigator.of(context);
    final out = <Investment>[];
    // Diperiksa dulu semuanya: gagal di tengah tidak boleh mengubah sebagian.
    for (final i in list) {
      if (i.currency != null &&
          (parseUnits(fields[i.id]?.text ?? '') ?? 0) > 0 &&
          _rate(i) <= 0) {
        return toast(context, 'Isi kurs ${i.currency}');
      }
    }
    for (final i in list) {
      final v = parseUnits(fields[i.id]?.text ?? '') ?? 0;
      final fx = i.currency == null ? null : _rate(i);
      if (v <= 0) {
        // Harganya tetap, kursnya saja yang diperbarui.
        final q = quoteAt(i, at);
        if (fx == null || fx <= 0 || q?.fx == null || q!.fx == fx) continue;
        setPrice(i, at, q.price / q.fx! * fx, fx: fx);
        out.add(i);
        continue;
      }
      final held = investStat(i, at).qty;
      if (investKindOf(i.kind).byValue && held <= 0) continue;
      setPrice(
        i,
        at,
        investKindOf(i.kind).byValue ? v / held : v * (fx ?? 1),
        fx: fx,
      );
      out.add(i);
    }
    if (out.isEmpty) return toast(context, 'Isi paling sedikit satu harga');
    await r.upsertAll(out);
    if (!mounted) return;
    toast(context, '${out.length} harga diperbarui');
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final now = DateTime.now();
    final list = widget.only != null
        ? [context.repo.live(widget.only!)]
        : [
            for (final i in context.repo.investments)
              if (investStat(i, now).held) i,
          ];
    final gold = [
      for (final i in list)
        if (i.kind == 'gold') i,
    ];
    final coins = [
      for (final i in list)
        if (i.kind == 'crypto' && coinPair(i.code) != null) i,
    ];
    for (final i in list) {
      if (i.currency case final c?) {
        rates.putIfAbsent(c, () {
          final fx = quoteAt(i, now)?.fx;
          return TextEditingController(text: fx == null ? '' : _priceInput(fx));
        });
      }
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Perbarui harga',
          subtitle: 'Lihat harga terbaru di aplikasi investasimu',
        ),
        panelBody([
          Align(
            alignment: Alignment.centerLeft,
            child: dateChip(
              context,
              'Harga per tanggal',
              at,
              (d) => setState(() => at = d ?? at),
              clearable: false,
            ),
          ),
          for (final (show, label, run)
              in <(bool, String, Future<void> Function())>[
                (
                  gold.isNotEmpty,
                  'Ambil harga emas dunia',
                  () => fetchGold(gold),
                ),
                (
                  coins.isNotEmpty,
                  'Ambil harga kripto',
                  () => fetchCoins(coins),
                ),
                (rates.isNotEmpty, 'Ambil kurs hari ini', fetchRates),
              ])
            if (show)
              LinkRow(
                child: LinkButton(
                  busy ? 'Mengambil harga...' : label,
                  icon: PhB.arrowsClockwise,
                  onPressed: () => once(this, run),
                ),
              ),
          if (note.isNotEmpty)
            Text(note, style: TextStyle(color: context.c.mute, fontSize: 13)),
          for (final e in rates.entries) ...[
            const SizedBox(height: 12),
            decimalField(e.value, 'Kurs 1 ${e.key} dalam rupiah'),
          ],
          for (final i in list)
            Builder(
              builder: (context) {
                final k = investKindOf(i.kind);
                final q = quoteAt(i, at);
                final p = q?.price;
                final s = investStat(i, at);
                final own = q?.fx == null || i.currency == null
                    ? null
                    : q!.price / q.fx!;
                return Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (list.length > 1)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            i.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      decimalField(
                        fields.putIfAbsent(i.id, TextEditingController.new),
                        k.byValue
                            ? 'Nilai seluruhnya sekarang'
                            : 'Harga per ${k.unit}',
                        suffix: i.currency,
                        autofocus: list.length == 1,
                        hint: p == null
                            ? null
                            : k.byValue
                            ? fmtInput(s.value)
                            : i.currency != null
                            ? (own == null ? null : _priceInput(own))
                            : _priceInput(p),
                      ),
                      if (p != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'Terakhir ${k.byValue
                                ? m(s.value)
                                : own != null
                                ? foreignPrice(m, i.currency!, own)
                                : priceText(m, p)}, ${fdate(pricedOn(i) ?? now)}',
                            style: TextStyle(
                              color: context.c.mute,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      if (i.kind == 'gold')
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: i.followGold,
                          title: const Text('Ikuti harga emas dunia'),
                          subtitle: const Text(
                            'Diisi sendiri sekali sehari. Cocok untuk emas 24 karat.',
                          ),
                          onChanged: (v) => once(i.id, () => follow(i, v)),
                        ),
                      if (i.kind == 'crypto' && coinPair(i.code) != null)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: i.followCoin,
                          title: const Text('Ikuti harga pasar'),
                          subtitle: const Text(
                            'Diisi sendiri sekali sehari dari Indodax.',
                          ),
                          onChanged: (v) => once(i.id, () => follow(i, v)),
                        ),
                    ],
                  ),
                );
              },
            ),
          const SizedBox(height: 4),
          saveRow(context, onSave: () => save(list)),
        ]),
      ],
    );
  }
}

// ================================================================ rincian aset

Future<void> openInvestment(BuildContext c, Investment i) =>
    showPanel(c, (_) => InvestmentDetail(id: i.id));

class InvestmentDetail extends StatelessWidget {
  const InvestmentDetail({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final i = r.investment(id);
    if (i == null || i.deleted) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Aset ini sudah dihapus.'),
      );
    }
    final m = moneyOf(context);
    final now = DateTime.now();
    final k = investKindOf(i.kind);
    final s = investStat(i, now);
    final quote = quoteAt(i, now);
    final p = quote?.price;
    final yearly = yearlyReturn(investFlows([i], until: now), s.value, now);
    final place = liveAccount(r, i.accountId);
    final parts = splitGain(i, now);
    final due = dueOf(i, now);
    final next = s.held
        ? coupons(
            i,
            now,
            DateTime(now.year + 40),
          ).where((c) => !couponRecorded(i, c.on)).firstOrNull
        : null;
    final accrued = s.held ? accruedInterest(i, now) : 0;
    final sellFee = place?.sellFee ?? 0;
    final plan = nextPlan(i, now);
    final hist = portfolioHistory([i], now);
    // Grafik mulai dari bulan pertama punya aset ini.
    final from = hist.indexWhere((x) => x.$2 > 0);
    final shown = from < 0 ? <(DateTime, int)>[] : hist.sublist(from);
    final rows = <(String, String, Color?)>[
      if (s.held && !k.byValue) ('Dimiliki', qtyLabel(k, s.qty), null),
      if (p != null && !k.byValue && s.held)
        (
          'Harga per ${k.unit}',
          [
            if (quote?.fx != null && i.currency != null)
              foreignPrice(m, i.currency!, p / quote!.fx!),
            priceText(m, p),
            fdate(pricedOn(i)!),
          ].join('\n'),
          null,
        ),
      if (s.held && !k.byValue)
        ('Modal rata-rata', priceText(m, s.cost / s.qty), null),
      if (s.held) ('Modal', m(s.cost), null),
      if (s.held)
        (
          'Untung/rugi belum dijual',
          gainText(m, s.gain, s.gainRatio),
          gainColor(context, s.gain),
        ),
      if (parts != null && s.held) ...[
        (
          '  dari harganya',
          m(parts.price, sign: parts.price > 0 ? '+' : ''),
          gainColor(context, parts.price),
        ),
        (
          '  dari kurs ${i.currency}',
          m(parts.currency, sign: parts.currency > 0 ? '+' : ''),
          gainColor(context, parts.currency),
        ),
      ],
      if (s.held && sellFee > 0)
        (
          'Bersih bila dijual sekarang',
          m((s.value * (1 - sellFee / 100)).round()),
          null,
        ),
      if (s.realized != 0)
        (
          'Untung/rugi terjual',
          m(s.realized, sign: s.realized > 0 ? '+' : ''),
          gainColor(context, s.realized),
        ),
      if (s.income != 0)
        ('Hasil diterima', m(s.income, sign: '+'), context.c.income),
      if (yearly != null)
        (
          'Hasil per tahun',
          '${yearly > 0 ? '+' : ''}${fmtPercent(yearly)}',
          gainColor(context, yearly == 0 ? 0 : (yearly > 0 ? 1 : -1)),
        ),
      if (i.rate > 0)
        (
          'Bunga',
          '${fmtUnits(i.rate, digits: 3)}% setahun, pajak ${fmtUnits(taxOf(i), digits: 2)}%',
          null,
        ),
      if (accrued > 0) ('Bunga berjalan (perkiraan)', m(accrued), null),
      if (next != null)
        (
          'Bunga berikutnya (perkiraan)',
          '${m(next.net)}\n${fdate(next.on)}',
          null,
        ),
      if (due != null)
        (
          'Jatuh tempo',
          i.rollMonths > 0
              ? '${fdate(due)}\ndiperpanjang otomatis'
              : fdate(due),
          null,
        ),
      if (plan != null)
        ('Nabung rutin', '${m(i.planAmount)}\ntiap tanggal ${i.planDay}', null),
      if (i.priceHigh > 0) ('Target harga', priceText(m, i.priceHigh), null),
      if (i.priceLow > 0) ('Batas rugi', priceText(m, i.priceLow), null),
      if (place != null) ('Disimpan di', place.name, null),
      if (i.note.isNotEmpty) ('Keterangan', i.note, null),
    ];
    final trades = sortedTrades(i).reversed.toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          i.name,
          subtitle: i.code.isEmpty ? k.label : '${i.code}, ${k.label}',
          trailing: IconButton(
            tooltip: 'Ubah aset',
            icon: const Icon(PhR.pencilSimple),
            onPressed: () {
              final nav = Navigator.of(context)..pop();
              openInvestmentEditor(nav.context, existing: i);
            },
          ),
        ),
        panelBody([
          Text(
            s.held ? 'Nilai sekarang' : 'Tidak ada yang dimiliki',
            style: TextStyle(color: context.c.mute),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              m(s.value),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                fontFeatures: moneyFeatures,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => openTrade(context, i),
                  child: const _Fit('Beli'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: s.held
                      ? () => openTrade(context, i, kind: TradeKind.sell)
                      : null,
                  child: _Fit(k.byValue ? 'Cairkan' : 'Jual'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  // Bunga yang jadwalnya sudah dekat langsung terisi.
                  onPressed: () {
                    final c = couponToRecord(i, now);
                    openTrade(
                      context,
                      i,
                      kind: TradeKind.income,
                      amount: c?.gross ?? 0,
                      fee: c?.tax ?? 0,
                    );
                  },
                  child: const _Fit('Hasil'),
                ),
              ),
            ],
          ),
          if (s.held) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => openPrices(context, only: i),
              icon: const Icon(PhB.arrowsClockwise, size: 16),
              label: Text(k.byValue ? 'Perbarui nilai' : 'Perbarui harga'),
            ),
          ],
          const SizedBox(height: 4),
          LinkRow(
            child: LinkButton(
              k.byValue ? 'Nabung rutin' : 'Nabung rutin dan batas harga',
              icon: PhR.target,
              onPressed: () => openAssetPlan(context, i),
            ),
          ),
          if (s.held && !k.byValue && i.kind != 'gold')
            LinkRow(
              child: LinkButton(
                _shares.contains(i.kind)
                    ? 'Saham bonus atau pecah saham'
                    : 'Unit tambahan tanpa membeli',
                icon: PhR.arrowsSplit,
                onPressed: () => openAdjust(context, i),
              ),
            ),
          const SizedBox(height: 16),
          for (final (a, b, col) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(a, style: TextStyle(color: context.c.mute)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: Text(
                      b,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: col,
                        fontFeatures: moneyFeatures,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (shown.length > 1) ...[
            const SizedBox(height: 16),
            const SectionTitle('Nilai tiap bulan'),
            const SizedBox(height: 12),
            LineChart(
              values: [for (final x in shown) x.$2],
              labels: [for (final x in shown) bulan[x.$1.month - 1]],
              color: toneOf(k.color, dark: context.c.dark),
              height: 140,
              zeroBased: false,
              format: m.short,
            ),
          ],
          const SizedBox(height: 16),
          const SectionTitle('Riwayat'),
          const SizedBox(height: 4),
          if (trades.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Belum ada pembelian. Ketuk Beli untuk mulai.',
                style: TextStyle(color: context.c.mute),
              ),
            ),
          for (final t in trades) _TradeRow(i, k, t),
        ]),
      ],
    );
  }
}

/// Jenis yang bisa dipecah atau digabung sahamnya.
const _shares = {'stock', 'foreign'};

class _Fit extends StatelessWidget {
  const _Fit(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));
}

class _TradeRow extends StatelessWidget {
  const _TradeRow(this.i, this.k, this.t);
  final Investment i;
  final InvestKind k;
  final InvestTrade t;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final acc = r.account(tradeAccountId(r, t.id))?.name;
    final q = qtyLabel(k, t.qty);
    final title = switch (t.kind) {
      TradeKind.buy => 'Beli',
      TradeKind.sell => k.byValue ? 'Cairkan' : 'Jual',
      TradeKind.income => 'Hasil',
      TradeKind.bonus => 'Bonus',
      TradeKind.split =>
        t.ratio >= 1
            ? 'Pecah saham 1 jadi ${fmtUnits(t.ratio, digits: 4)}'
            : 'Gabung saham ${fmtUnits(1 / t.ratio, digits: 4)} jadi 1',
    };
    final sub = [
      fdate(t.at),
      if (t.hasMoney && t.kind != TradeKind.income && !k.byValue)
        '@ ${priceText(m, t.price)}',
      ?acc,
      if (t.note.isNotEmpty) t.note,
    ].join(' · ');
    final amount = Text(
      t.hasMoney ? m(t.cash, sign: t.kind == TradeKind.buy ? '-' : '+') : '',
      style: TextStyle(
        fontWeight: FontWeight.w600,
        color: t.kind == TradeKind.buy ? context.c.ink : context.c.income,
        fontFeatures: moneyFeatures,
      ),
    );
    final big = isBigText(context);
    return InkWell(
      borderRadius: context.look.small,
      onTap: () => openTrade(context, i, existing: t),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.kind == TradeKind.income ||
                            t.kind == TradeKind.split ||
                            q.isEmpty
                        ? title
                        : '$title $q',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub,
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
                child: FittedBox(fit: BoxFit.scaleDown, child: amount),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
