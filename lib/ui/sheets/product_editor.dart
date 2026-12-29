import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart' show newId;
import '../../domain/pos.dart';
import '../../platform/barcode.dart';
import '../screens/scan_screen.dart';
import '../widgets/common.dart';
import 'form_parts.dart';
import 'input_parts.dart';

class ProductEditor extends StatefulWidget {
  const ProductEditor({
    super.key,
    required this.book,
    this.existing,
    this.code = '',
  });
  final Book book;
  final Product? existing;

  /// Kode barang baru yang sudah dipindai.
  final String code;
  @override
  State<ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<ProductEditor> {
  late final Product p = widget.existing != null
      ? Product.fromJson(widget.existing!.toJson())
      : Product(
          id: newId(),
          bookId: widget.book.id,
          name: '',
          sku: widget.code,
        );
  late final name = TextEditingController(text: p.name);
  late final unit = TextEditingController(text: p.unit);
  late final sku = TextEditingController(text: p.sku);
  late final group = TextEditingController(text: p.group);
  late final price = TextEditingController(text: fmtInput(p.price));
  late final cost = TextEditingController(text: fmtInput(p.cost));
  late final stock = TextEditingController(text: fmtQty(p.stock));
  late final minStock = TextEditingController(text: fmtQty(p.minStock));

  @override
  void initState() {
    super.initState();
    // Untung per unit ikut berubah selagi harganya diketik.
    price.addListener(_typed);
    cost.addListener(_typed);
  }

  void _typed() => setState(() {});

  @override
  void dispose() {
    for (final t in [name, unit, sku, group, price, cost, stock, minStock]) {
      t.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final pr = parseAmount(price.text), co = parseAmount(cost.text);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(widget.existing == null ? 'Produk baru' : 'Ubah produk'),
        panelBody([
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: name,
                  decoration: const InputDecoration(
                    labelText: 'Nama produk / jasa',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: unit,
                  decoration: const InputDecoration(labelText: 'Satuan'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: moneyField(context, price, 'Harga jual')),
              const SizedBox(width: 10),
              Expanded(child: moneyField(context, cost, 'Harga modal (HPP)')),
            ],
          ),
          if (pr > 0 && co > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${pr < co ? 'Rugi' : 'Untung'} ${moneyOf(context)((pr - co).abs())} per ${unit.text.isEmpty ? 'unit' : unit.text} (${((pr - co).abs() / pr * 100).round()}%)',
                style: TextStyle(
                  color: pr < co ? context.c.expense : context.c.income,
                  fontSize: 13,
                ),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: sku,
                  decoration: InputDecoration(
                    labelText: 'Kode / barcode',
                    suffixIcon: !cameraScanSupported
                        ? null
                        : IconButton(
                            tooltip: 'Pindai dengan kamera',
                            icon: const Icon(PhR.scan, size: 20),
                            onPressed: () => once(this, () async {
                              final v = await scanOnce(context);
                              if (v != null && mounted) sku.text = v;
                            }),
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: group,
                  maxLength: 24,
                  decoration: const InputDecoration(
                    labelText: 'Kelompok',
                    hintText: 'Contoh: Minuman',
                    counterText: '',
                  ),
                ),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: p.trackStock,
            onChanged: (v) => setState(() => p.trackStock = v),
            title: const Text('Lacak stok'),
            subtitle: const Text('Matikan untuk jasa'),
          ),
          if (p.trackStock)
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: stock,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Stok saat ini',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: minStock,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Ingatkan bila sisa',
                    ),
                  ),
                ),
              ],
            ),
          saveRow(
            context,
            onSave: () async {
              p
                ..name = name.text.trim()
                ..unit = unit.text.trim().isEmpty ? 'pcs' : unit.text.trim()
                ..sku = sku.text.trim()
                ..group = group.text
                ..price = parseAmount(price.text)
                ..cost = parseAmount(cost.text)
                ..minStock = parseQty(minStock.text);
              // Tampilannya dibulatkan dua angka: stok 0,125 yang tidak
              // disentuh jangan berubah jadi 0,13.
              // Bila tidak disentuh, dipakai stok terbaru: bisa saja sudah
              // berubah oleh penjualan sejak lembar ini dibuka.
              p.stock = stock.text != fmtQty(p.stock)
                  ? parseQty(stock.text)
                  : r.live(p).stock;
              if (p.name.isEmpty) return toast(context, 'Isi nama produk');
              final same = productByCode(r.productsOf(widget.book.id), p.sku);
              if (same != null && same.id != p.id) {
                return toast(context, 'Kode ini sudah dipakai ${same.name}');
              }
              final nav = Navigator.of(context);
              await r.upsert(p);
              nav.pop();
            },
            onDelete: widget.existing == null
                ? null
                : () async {
                    final nav = Navigator.of(context);
                    await r.remove(widget.existing!);
                    nav.pop();
                  },
          ),
        ]),
      ],
    );
  }
}
