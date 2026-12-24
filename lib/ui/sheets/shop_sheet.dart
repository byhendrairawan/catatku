import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart' show newId, tShopLists;
import '../../domain/shopping.dart';
import '../widgets/common.dart';
import '../widgets/sum_row.dart';
import 'extras.dart' show chooseAccount;
import 'managers.dart' show panelBody, parseAmount, saveRow;
import 'pickers.dart';
import 'plans.dart' show fmtInput, moneyField;

/// Daftar belanja: tulis, centang di toko, lalu catat sekali jadi.
Future<void> openShopping(BuildContext c) =>
    showPanel(c, (_) => const ShopLists());

class ShopLists extends StatelessWidget {
  const ShopLists({super.key});

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Daftar belanja',
          subtitle: 'Centang di toko, lalu catat sekali jadi',
        ),
        panelBody([
          if (r.shopLists.isEmpty)
            const EmptyState(
              icon: 'cart',
              title: 'Belum ada daftar',
              subtitle: 'Harga yang kamu isi diingat untuk belanja berikutnya',
            ),
          for (final l in r.shopLists) ...[
            AppCard(
              padding: const EdgeInsets.all(16),
              onTap: () => showPanel(context, (_) => ShopDetail(l.id)),
              child: Row(
                children: [
                  const IconTile(icon: 'cart', color: 0xFFD6336C, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          l.items.isEmpty
                              ? 'Kosong'
                              : '${l.items.length} barang${l.total > 0 ? ', sekitar ${m(l.total)}' : ''}',
                          style: TextStyle(color: context.c.mute, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          FilledButton.icon(
            onPressed: () => showPanel(context, (_) => const ShopListEditor()),
            icon: const Icon(PhB.plus, size: 18),
            label: const Text('Daftar baru'),
          ),
        ]),
      ],
    );
  }
}

class ShopListEditor extends StatefulWidget {
  const ShopListEditor({super.key, this.existing});
  final ShopList? existing;
  @override
  State<ShopListEditor> createState() => _ShopListEditorState();
}

class _ShopListEditorState extends State<ShopListEditor> {
  late final name = TextEditingController(text: widget.existing?.name);

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final n = name.text.trim();
    if (n.isEmpty) return toast(context, 'Isi nama daftar');
    final old = widget.existing;
    final l = old == null
        ? ShopList(id: newId(), name: n)
        : context.repo.live(old);
    l.name = n;
    await context.repo.upsert(l);
    if (!mounted) return;
    final nav = Navigator.of(context)..pop();
    if (old == null) {
      showPanel<void>(nav.context, (_) => ShopDetail(l.id)).ignore();
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(widget.existing == null ? 'Daftar baru' : 'Ubah daftar'),
      panelBody([
        TextField(
          controller: name,
          autofocus: widget.existing == null,
          maxLength: 60,
          onSubmitted: (_) => once(context, save),
          decoration: const InputDecoration(
            labelText: 'Nama daftar',
            hintText: 'Contoh: Bulanan, pasar, warung',
            counterText: '',
          ),
        ),
        saveRow(
          context,
          onSave: save,
          onDelete: widget.existing == null
              ? null
              : () async {
                  await context.repo.remove(widget.existing!);
                  if (context.mounted) {
                    Navigator.of(context)
                      ..pop()
                      ..maybePop();
                  }
                },
        ),
      ]),
    ],
  );
}

class ShopDetail extends StatefulWidget {
  const ShopDetail(this.id, {super.key});
  final String id;
  @override
  State<ShopDetail> createState() => _ShopDetailState();
}

class _ShopDetailState extends State<ShopDetail> {
  final text = TextEditingController();
  final focus = FocusNode();

  @override
  void dispose() {
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  bool add(ShopList l, String s) {
    final items = parseShopping(s, l.prices);
    if (items.isEmpty) return true;
    if (l.items.length + items.length > 200) {
      toast(context, 'Satu daftar paling banyak 200 barang');
      return false;
    }
    l.items = [...l.items, ...items];
    context.repo.upsert(l);
    return true;
  }

  void submit(ShopList l) {
    // Yang ditolak karena daftar penuh tetap ada di kolomnya.
    if (add(l, text.text)) text.clear();
    focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final l = r.byId(tShopLists, widget.id) as ShopList?;
    if (l == null || l.deleted) return const SizedBox(height: 80);
    final m = moneyOf(context);
    final c = context.c;
    final taken = l.taken.length;
    final usual = usualItems(l);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          l.name,
          subtitle: l.items.isEmpty
              ? 'Belum ada barang'
              : '$taken dari ${l.items.length} sudah diambil',
          trailing: IconButton(
            tooltip: 'Ubah daftar',
            onPressed: () =>
                showPanel(context, (_) => ShopListEditor(existing: l)),
            icon: Icon(PhR.pencilSimple, color: c.mute),
          ),
        ),
        panelBody([
          TextField(
            controller: text,
            focusNode: focus,
            maxLength: 1000,
            onSubmitted: (_) => submit(l),
            decoration: InputDecoration(
              labelText: 'Tambah barang',
              hintText: 'beras 5 kg 75rb, telur 28rb, sabun',
              counterText: '',
              suffixIcon: IconButton(
                tooltip: 'Tambah',
                icon: const Icon(PhB.plus, size: 18),
                onPressed: () => submit(l),
              ),
            ),
          ),
          if (usual.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Biasa dibeli', style: TextStyle(color: c.mute, fontSize: 13)),
            Wrap(
              spacing: 8,
              children: [
                for (final n in usual)
                  ActionChip(
                    label: Text(n, overflow: TextOverflow.ellipsis),
                    onPressed: () => add(l, n),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          for (final (i, x) in l.items.indexed)
            _ItemRow(
              key: ValueKey('$i:${x.name}'),
              item: x,
              onToggle: () {
                haptic(context);
                x.done = !x.done;
                r.upsert(l);
              },
              onEdit: () => showPanel(context, (_) => ShopItemEditor(l.id, i)),
            ),
          if (l.items.isNotEmpty) ...[
            const SizedBox(height: 12),
            SumRow('Perkiraan semua', m(l.total)),
            SumRow('Sudah diambil', m(l.takenTotal), bold: true),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: taken == 0
                  ? null
                  : () => showPanel(context, (_) => CheckoutSheet(l.id)),
              icon: const Icon(PhB.check, size: 18),
              label: const Text('Selesai belanja'),
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: LinkButton(
                'Salin daftar',
                icon: PhR.copy,
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: shoppingText(l, m.plain)),
                  );
                  if (context.mounted) toast(context, 'Daftar disalin');
                },
              ),
            ),
          ],
        ]),
      ],
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    super.key,
    required this.item,
    required this.onToggle,
    required this.onEdit,
  });
  final ShopItem item;
  final VoidCallback onToggle, onEdit;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final price = item.price > 0 ? moneyOf(context)(item.price) : 'Isi harga';
    return Row(
      children: [
        Expanded(
          child: CheckboxListTile(
            value: item.done,
            onChanged: (_) => onToggle(),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(
              item.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: item.done ? c.mute : c.ink,
                decoration: item.done ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .36,
          ),
          child: TextButton(
            onPressed: onEdit,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                price,
                semanticsLabel: '$price, ubah ${item.name}',
                style: TextStyle(
                  color: item.price > 0 ? c.ink : c.brand,
                  fontWeight: FontWeight.w600,
                  fontFeatures: moneyFeatures,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class ShopItemEditor extends StatefulWidget {
  const ShopItemEditor(this.listId, this.index, {super.key});
  final String listId;
  final int index;
  @override
  State<ShopItemEditor> createState() => _ShopItemEditorState();
}

class _ShopItemEditorState extends State<ShopItemEditor> {
  final name = TextEditingController(), price = TextEditingController();
  ShopItem? item;

  /// Daftar terbaru dan barang ini di dalamnya. Posisinya bisa bergeser kalau
  /// daftar berubah dari perangkat lain selama lembar ini terbuka.
  (ShopList, ShopItem?) latest() {
    final l = context.repo.byId(tShopLists, widget.listId)! as ShopList;
    final at = widget.index < l.items.length ? l.items[widget.index] : null;
    if (identical(at, item) || at?.name == before) return (l, at);
    return (l, l.items.where((x) => x.name == before).firstOrNull);
  }

  String before = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (item != null) return;
    final l = context.repo.byId(tShopLists, widget.listId)! as ShopList;
    item = l.items[widget.index];
    before = item!.name;
    name.text = item!.name;
    price.text = fmtInput(item!.price);
  }

  @override
  void dispose() {
    name.dispose();
    price.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final n = name.text.trim();
    if (n.isEmpty) return toast(context, 'Isi nama barang');
    var (l, x) = latest();
    if (x == null) l.items = [...l.items, x = item!];
    x
      ..name = n
      ..price = parseAmount(price.text);
    await context.repo.upsert(l);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader('Ubah barang'),
      panelBody([
        TextField(
          controller: name,
          maxLength: 80,
          decoration: const InputDecoration(
            labelText: 'Nama dan jumlah',
            hintText: 'Contoh: Beras 5 kg',
            counterText: '',
          ),
        ),
        const SizedBox(height: 12),
        moneyField(
          context,
          price,
          'Harga seluruhnya',
          autofocus: item!.price == 0,
        ),
        saveRow(
          context,
          onSave: save,
          onDelete: () async {
            final (l, gone) = latest();
            l.items = [
              for (final x in l.items)
                if (!identical(x, gone)) x,
            ];
            await context.repo.upsert(l);
            if (context.mounted) Navigator.pop(context);
          },
        ),
      ]),
    ],
  );
}

/// Mencatat belanjaan: total bisa disamakan dengan struk.
class CheckoutSheet extends StatefulWidget {
  const CheckoutSheet(this.listId, {super.key});
  final String listId;
  @override
  State<CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<CheckoutSheet> {
  final total = TextEditingController();
  ShopList? l;
  Category? category;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (l != null) return;
    l = context.repo.byId(tShopLists, widget.listId)! as ShopList;
    category = shoppingCategory(context.repo);
    total.text = fmtInput(l!.takenTotal);
  }

  @override
  void dispose() {
    total.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final r = context.repo;
    final v = parseAmount(total.text);
    if (v <= 0) return toast(context, 'Isi total belanja');
    final acc = await chooseAccount(context, 'Dibayar dari', r.accounts);
    if (acc == null || !mounted) return;
    await checkout(
      r,
      r.live(l!),
      amount: v,
      accountId: acc.id,
      categoryId: category?.id,
    );
    if (!mounted) return;
    toast(context, 'Belanja ${moneyOf(context)(v)} dicatat');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final n = l!.taken.length;
    final blank = l!.taken.where((i) => i.price == 0).length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader('Selesai belanja', subtitle: '$n barang dari ${l!.name}'),
        panelBody([
          moneyField(context, total, 'Total di struk'),
          if (blank > 0) ...[
            const SizedBox(height: 4),
            Text(
              '$blank barang belum ada harganya, jadi samakan dengan struk.',
              style: TextStyle(color: context.c.mute, fontSize: 13),
            ),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: ActionChip(
              avatar: const Icon(PhR.pencilSimple, size: 18),
              label: Text(
                'Kategori: ${category?.name ?? 'Lainnya'}',
                overflow: TextOverflow.ellipsis,
              ),
              onPressed: () async {
                final p = await pickCategory(
                  context,
                  'Kategori belanja',
                  kind: TxKind.expense,
                );
                if (p != null && mounted) setState(() => category = p);
              },
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => once(this, save),
            icon: const Icon(PhB.check, size: 18),
            label: const Text('Catat belanja'),
          ),
        ]),
      ],
    );
  }
}
