/// Barang yang terbaca di struk: diperiksa, dibagi per kategori, dan harganya
/// diingat untuk daftar belanja.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/receipt.dart';
import '../widgets/common.dart';
import '../widgets/sum_row.dart';
import 'form_parts.dart' show panelBody, parseAmount;
import 'pickers.dart';
import 'input_parts.dart' show fmtInput, moneyField;

/// "Indomie 5×".
String itemLabel(BoughtItem i) => i.qty == 1
    ? i.name
    : '${i.name} ${i.qty.toStringAsFixed(i.qty % 1 == 0 ? 0 : 2).replaceAll('.', ',')}×';

typedef ItemsResult = ({
  List<BoughtItem> items,
  List<TxSplit> splits,
  int total,
});

/// Null bila ditutup tanpa dipakai. [category] untuk barang yang kategorinya
/// tidak dikenali.
Future<ItemsResult?> reviewItems(
  BuildContext context, {
  required List<BoughtItem> items,
  required int total,
  required String category,
}) => showPanel<ItemsResult>(
  context,
  (_) => ItemsSheet(items: items, total: total, category: category),
);

class ItemsSheet extends StatefulWidget {
  const ItemsSheet({
    super.key,
    required this.items,
    required this.total,
    required this.category,
  });
  final List<BoughtItem> items;
  final int total;
  final String category;
  @override
  State<ItemsSheet> createState() => _ItemsSheetState();
}

class _ItemsSheetState extends State<ItemsSheet> {
  /// Salinan: lembar yang ditutup tidak mengubah apa pun.
  late final items = [
    for (final i in widget.items) BoughtItem.fromJson(i.toJson()),
  ];
  late final _known = knownPrices(context.repo);
  late bool _learn = context.repo.shopLists.isNotEmpty;

  int get _sum => items.fold(0, (a, i) => a + i.price);

  /// Total di struk yang dipakai; tanpa itu jumlah barangnya.
  int get _total => widget.total > 0 ? widget.total : _sum;

  Future<void> _edit(BoughtItem i) async {
    final keep = await showPanel<bool>(
      context,
      (_) => _ItemEditor(item: i, fallback: widget.category),
    );
    if (keep == null || !mounted) return;
    setState(() {
      if (!keep) items.remove(i);
    });
  }

  Future<void> _use({required bool split}) => once(this, () async {
    final r = context.repo;
    final nav = Navigator.of(context);
    if (_learn) {
      if (learnPrices(r, items) case final list?) await r.upsert(list);
    }
    nav.pop((
      items: items,
      splits: split
          ? splitItems(items, _total, widget.category)
          : const <TxSplit>[],
      total: _total,
    ));
  });

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final parts = splitItems(items, _total, widget.category);
    final gap = _total - _sum;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          '${items.length} barang di struk',
          subtitle: 'Ketuk barang untuk membetulkan',
        ),
        panelBody([
          for (final i in items) _row(i, m),
          if (items.isEmpty)
            const EmptyLine(icon: 'receipt', text: 'Semua barang dihapus.'),
          const SizedBox(height: 8),
          SumRow('Jumlah barang', m(_sum)),
          if (gap != 0)
            SumRow(
              gap > 0 ? 'Pajak atau yang tidak terbaca' : 'Potongan',
              m(gap.abs(), sign: gap > 0 ? '+' : '-'),
            ),
          SumRow('Total', m(_total), bold: true),
          if (parts.isNotEmpty) ...[
            const SizedBox(height: 14),
            const SectionTitle('Per kategori'),
            for (final s in parts)
              SumRow(r.category(s.categoryId)?.name ?? '—', m(s.amount)),
          ],
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _learn,
            onChanged: (v) => setState(() => _learn = v ?? false),
            title: const Text('Ingat harganya untuk Daftar belanja'),
          ),
          const SizedBox(height: 8),
          if (parts.isNotEmpty) ...[
            FilledButton.icon(
              onPressed: () => _use(split: true),
              icon: const Icon(PhR.arrowsSplit, size: 18),
              label: Text('Bagi ke ${parts.length} kategori'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => _use(split: false),
              child: Text(
                'Satu kategori saja: '
                '${r.category(widget.category)?.name ?? 'Lainnya'}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ] else
            FilledButton.icon(
              onPressed: () => _use(split: false),
              icon: const Icon(PhB.check, size: 18),
              label: const Text('Pakai'),
            ),
        ]),
      ],
    );
  }

  Widget _row(BoughtItem i, Money m) {
    final cat = context.repo.category(i.categoryId ?? widget.category);
    final before = _known[itemKey(i.name)];
    return ListTile(
      key: ObjectKey(i),
      contentPadding: EdgeInsets.zero,
      onTap: () => _edit(i),
      leading: IconTile(
        icon: cat?.icon ?? 'dots',
        color: cat?.color ?? 0xFF868E96,
        size: 36,
      ),
      title: Text(
        itemLabel(i),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        [
          cat?.name ?? 'Lainnya',
          if (before != null && before != i.unit)
            '${i.unit > before ? 'naik' : 'turun'} dari ${m.tight(before)}',
        ].join(' · '),
      ),
      trailing: Text(
        m(i.price),
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          fontFeatures: moneyFeatures,
        ),
      ),
    );
  }
}

/// Membetulkan satu barang. True disimpan, false dihapus.
class _ItemEditor extends StatefulWidget {
  const _ItemEditor({required this.item, required this.fallback});
  final BoughtItem item;
  final String fallback;
  @override
  State<_ItemEditor> createState() => _ItemEditorState();
}

class _ItemEditorState extends State<_ItemEditor> {
  late final name = TextEditingController(text: widget.item.name);
  late final price = TextEditingController(text: fmtInput(widget.item.price));
  late String? category = widget.item.categoryId;

  @override
  void dispose() {
    name.dispose();
    price.dispose();
    super.dispose();
  }

  void _save() {
    final n = name.text.trim(), v = parseAmount(price.text);
    if (n.isEmpty || v <= 0) {
      return toast(context, 'Isi nama dan harga barangnya');
    }
    widget.item
      ..name = n
      ..price = v
      ..categoryId = category;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final cat = context.repo.category(category ?? widget.fallback);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Betulkan barang'),
        panelBody([
          TextField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Nama barang'),
          ),
          const SizedBox(height: 10),
          moneyField(context, price, 'Harga semuanya'),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: ActionChip(
              avatar: const Icon(PhR.pencilSimple, size: 18),
              label: Text(
                'Kategori: ${cat?.name ?? 'Lainnya'}',
                overflow: TextOverflow.ellipsis,
              ),
              onPressed: () async {
                final p = await pickCategory(
                  context,
                  'Kategori barang',
                  kind: TxKind.expense,
                );
                if (p != null && mounted) setState(() => category = p.id);
              },
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(context, false),
                icon: Icon(PhR.trash, color: context.c.expense),
                label: const Text('Hapus'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: _save,
                  child: const Text('Simpan'),
                ),
              ),
            ],
          ),
        ]),
      ],
    );
  }
}
