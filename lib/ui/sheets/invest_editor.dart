import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/icons.dart';
import '../../core/ph.dart';
import '../../core/presets.dart' show currencies;
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/invest_ops.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/invest.dart';
import '../../domain/invest_income.dart';
import '../widgets/common.dart';
import 'form_parts.dart';
import 'input_parts.dart';
import 'invest_parts.dart';
import 'invest_trade_sheet.dart';

/// Persen sebagai isian kolom.
String _percentInput(double v, {bool zero = false}) =>
    v == 0 && !zero ? '' : fmtUnits(v, digits: 3);

/// Jenis yang punya kode di bursa.
const _coded = {'stock', 'foreign', 'crypto'};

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
