import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/pos.dart';
import '../../platform/barcode.dart';
import '../sheets/business_sheets.dart';
import '../sheets/pos_sheets.dart';
import '../widgets/common.dart';
import '../widgets/fx.dart';
import 'scan_screen.dart';

/// Membuka kasir untuk buku usaha [book].
Future<void> openPos(BuildContext context, Book book) =>
    pushScreen<void>(context, (_) => PosScreen(bookId: book.id));

/// Kasir: ketuk barang, bayar, cetak struk.
class PosScreen extends StatefulWidget {
  const PosScreen({super.key, required this.bookId});
  final String bookId;
  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  /// Keranjang yang belum dibayar tetap ada bila layar kasir ditutup sebentar.
  static final _open = <String, Cart>{};

  late Cart cart = _open[widget.bookId] ?? Cart();
  final query = TextEditingController();
  final focus = FocusNode();
  String? group;

  @override
  void initState() {
    super.initState();
    holdCelebrations++;
  }

  @override
  void dispose() {
    holdCelebrations--;
    cart.isEmpty ? _open.remove(widget.bookId) : _open[widget.bookId] = cart;
    query.dispose();
    focus.dispose();
    super.dispose();
  }

  void add(Product p) {
    haptic(context);
    setState(() => cart.add(p));
  }

  /// Enter di kolom cari, juga dikirim alat pindai barcode USB/Bluetooth.
  void submit(List<Product> products, List<Product> shown) {
    final text = query.text;
    if (text.trim().isEmpty) return;
    final hit =
        productByCode(products, text) ??
        (shown.length == 1 ? shown.first : null);
    if (hit != null) {
      add(hit);
    } else {
      toast(
        context,
        shown.isEmpty
            ? 'Tidak ada barang dengan kode "${text.trim()}"'
            : 'Ada ${shown.length} barang yang cocok, pilih salah satu',
      );
    }
    if (hit != null || shown.isEmpty) setState(query.clear);
    focus.requestFocus();
  }

  /// Barang dimasukkan terus selama kamera terbuka.
  Future<void> scan(Book book) async {
    final code = await scanMany(context, (code) {
      final p = productByCode(context.repo.productsOf(book.id), code);
      if (p == null) {
        return ScanReply(
          'Belum ada barang dengan kode $code',
          ok: false,
          actionLabel: 'Tambah',
        );
      }
      setState(() => cart.add(p));
      return ScanReply('${p.name}, ${fmtQty(cart.qtyOf(p.id))} di keranjang');
    });
    if (code == null || !mounted) return;
    await showPanel(context, (_) => ProductEditor(book: book, code: code));
  }

  Future<void> addFree() async {
    final v = await showPanel<(String, int)>(
      context,
      maxWidth: 420,
      (_) => const FreeItemSheet(),
    );
    if (v != null) setState(() => cart.addFree(v.$1, v.$2));
  }

  Future<void> pay(Book book) async {
    if (cart.isEmpty) return;
    final done = await showPanel<bool>(
      context,
      maxWidth: 480,
      (_) => PaySheet(book: book, cart: cart),
    );
    if (done == true && mounted) setState(() => cart = Cart());
  }

  Future<void> hold(Book book) async {
    final s = context.repo.settings;
    final r = context.repo;
    final name = await showPanel<String>(
      context,
      maxWidth: 420,
      (_) => HoldSheet(
        initial: r.contact(cart.contactId)?.name ?? '',
        fallback: 'Pesanan ${ftime(DateTime.now())}',
      ),
    );
    if (name == null) return;
    s.heldOrders = [
      ...s.heldOrders,
      HeldOrder(book.id, name, DateTime.now(), cart),
    ];
    if (mounted) setState(() => cart = Cart());
    await r.saveSettings();
  }

  Future<void> openHeld(Book book) async {
    final r = context.repo;
    final h = await showPanel<HeldOrder>(
      context,
      maxWidth: 480,
      (_) => HeldSheet(bookId: book.id),
    );
    if (h == null || !mounted) return;
    final rest = r.settings.heldOrders
      ..removeWhere((x) => x.at == h.at && x.bookId == h.bookId);
    // Keranjang yang sedang diisi tidak dibuang, tetapi ikut ditahan.
    if (!cart.isEmpty) {
      final now = DateTime.now();
      rest.add(HeldOrder(book.id, 'Pesanan ${ftime(now)}', now, cart));
    }
    r.settings.heldOrders = rest;
    setState(() => cart = h.cart);
    await r.saveSettings();
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final book = r.book(widget.bookId);
    if (book == null || book.deleted) {
      return Scaffold(
        appBar: AppBar(title: const Text('Kasir')),
        body: const Center(child: Text('Buku usaha ini sudah dihapus.')),
      );
    }
    final m = moneyOf(context);
    final products = r.productsOf(book.id);
    final groups = productGroups(products);
    if (!groups.contains(group)) group = null;
    final shown = filterProducts(products, query: query.text, group: group);
    final held = r.settings.heldOrders.where((h) => h.bookId == book.id).length;
    final split = MediaQuery.sizeOf(context).width >= 860;

    CartView cartView({VoidCallback? onPay}) => CartView(
      cart: cart,
      onChanged: () => setState(() {}),
      onPay: onPay ?? () => pay(book),
      onHold: () => hold(book),
    );

    Future<void> openCart() async {
      final act = await showPanel<String>(
        context,
        (ctx) => StatefulBuilder(
          builder: (ctx, set) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const PanelHeader('Keranjang'),
              Flexible(
                child: CartView(
                  cart: cart,
                  shrink: true,
                  onChanged: () {
                    setState(() {});
                    if (cart.isEmpty) {
                      Navigator.of(ctx).pop();
                    } else {
                      set(() {});
                    }
                  },
                  onPay: () => Navigator.of(ctx).pop('pay'),
                  onHold: () => Navigator.of(ctx).pop('hold'),
                ),
              ),
            ],
          ),
        ),
      );
      if (act == 'pay') await pay(book);
      if (act == 'hold') await hold(book);
    }

    final catalog = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: query,
            focusNode: focus,
            // Di layar lebar biasanya ada keyboard atau alat pindai.
            autofocus: split,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              hintText: 'Cari atau pindai kode barang',
              prefixIcon: const Icon(PhR.magnifyingGlass, size: 20),
              suffixIcon: query.text.isEmpty
                  ? !cameraScanSupported
                        ? null
                        : IconButton(
                            tooltip: 'Pindai dengan kamera',
                            icon: const Icon(PhR.scan, size: 20),
                            onPressed: () => once(this, () => scan(book)),
                          )
                  : IconButton(
                      tooltip: 'Kosongkan pencarian',
                      icon: const Icon(PhB.x, size: 16),
                      onPressed: () => setState(query.clear),
                    ),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => submit(products, shown),
          ),
        ),
        if (groups.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
            child: Row(
              children: [
                for (final g in [null, ...groups])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(g ?? 'Semua'),
                      showCheckmark: false,
                      selected: group == g,
                      onSelected: (_) => setState(() => group = g),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: products.isEmpty
              ? ListView(
                  children: [
                    EmptyState(
                      icon: 'package',
                      title: 'Belum ada barang',
                      subtitle: 'Tambahkan barang yang dijual, atau langsung ketik nominalnya.',
                      action: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          FilledButton.icon(
                            onPressed: () => showPanel(
                              context,
                              (_) => ProductEditor(book: book),
                            ),
                            icon: const Icon(PhB.plus),
                            label: const Text('Tambah barang'),
                          ),
                          OutlinedButton(
                            onPressed: addFree,
                            child: const Text('Ketik nominal'),
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: isBigText(context) ? 260 : 190,
                    mainAxisExtent:
                        44 + MediaQuery.textScalerOf(context).scale(76),
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                  ),
                  itemCount: shown.length + 1,
                  itemBuilder: (_, i) => i == 0
                      ? _FreeTile(onTap: addFree)
                      : ProductTile(
                          key: ValueKey(shown[i - 1].id),
                          product: shown[i - 1],
                          price: m.plain(shown[i - 1].price),
                          inCart: cart.qtyOf(shown[i - 1].id),
                          onTap: () => add(shown[i - 1]),
                        ),
                ),
        ),
      ],
    );

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.f2): () => pay(book)},
      child: Scaffold(
        appBar: AppBar(
          surfaceTintColor: Colors.transparent,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Kasir'),
              Text(
                book.shopName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          actions: [
            if (held > 0)
              IconButton(
                tooltip: '$held pesanan ditahan',
                onPressed: () => openHeld(book),
                icon: Badge(
                  label: Text('$held'),
                  backgroundColor: context.c.brand,
                  textColor: context.c.onBrand,
                  child: const Icon(PhR.clock),
                ),
              ),
            IconButton(
              tooltip: 'Rekap hari ini',
              onPressed: () =>
                  showPanel(context, (_) => RecapSheet(book: book)),
              icon: const Icon(PhR.notebook),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(
          top: false,
          child: split
              ? Row(
                  children: [
                    Expanded(child: catalog),
                    Container(
                      width: 380,
                      margin: const EdgeInsets.fromLTRB(0, 8, 16, 16),
                      child: AppCard(
                        padding: EdgeInsets.zero,
                        child: cart.isEmpty
                            ? const Center(
                                child: EmptyState(
                                  icon: 'cart',
                                  title: 'Keranjang kosong',
                                  subtitle: 'Ketuk barang di kiri atau pindai kodenya.',
                                ),
                              )
                            : cartView(),
                      ),
                    ),
                  ],
                )
              : Column(
                  children: [
                    Expanded(child: catalog),
                    if (!cart.isEmpty)
                      _CartBar(
                        count: cart.itemCount,
                        total: m.plain(cart.total),
                        onOpen: openCart,
                        onPay: () => pay(book),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Satu barang di kasir: nama, harga, sisa stok, dan jumlah di keranjang.
class ProductTile extends StatelessWidget {
  const ProductTile({
    super.key,
    required this.product,
    required this.price,
    required this.inCart,
    required this.onTap,
  });
  final Product product;
  final String price;
  final num inCart;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final p = product;
    final left = p.stock - inCart;
    final on = inCart > 0;
    final stock = !p.trackStock
        ? ''
        : left <= 0
        ? 'Stok habis'
        : 'Sisa ${fmtQty(left)} ${p.unit}';
    return Semantics(
      button: true,
      label: '${p.name}, $price, $stock',
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: on ? c.brandSoft : c.surface,
            borderRadius: context.look.small,
            border: Border.all(color: on ? c.brand : c.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        p.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                    ),
                    if (on)
                      Container(
                        margin: const EdgeInsets.only(left: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: c.brand,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          fmtQty(inCart),
                          style: TextStyle(
                            color: c.onBrand,
                            fontWeight: FontWeight.w700,
                            fontFeatures: moneyFeatures,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  price,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    fontFeatures: moneyFeatures,
                  ),
                ),
              ),
              Text(
                stock,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: p.trackStock && left <= p.minStock
                      ? c.expense
                      : c.mute,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FreeTile extends StatelessWidget {
  const _FreeTile({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.c.soft,
          borderRadius: context.look.small,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(PhB.plus, size: 20, color: context.c.brand),
            const Flexible(
              child: Text(
                'Ketik nominal',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Bilah bawah di HP: isi keranjang di kiri, tombol bayar di kanan.
class _CartBar extends StatelessWidget {
  const _CartBar({
    required this.count,
    required this.total,
    required this.onOpen,
    required this.onPay,
  });
  final int count;
  final String total;
  final VoidCallback onOpen, onPay;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
    decoration: BoxDecoration(
      color: context.c.surface,
      border: Border(top: BorderSide(color: context.c.line)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Tooltip(
            message: 'Lihat keranjang',
            child: InkWell(
              borderRadius: context.look.small,
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            '$count barang',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: context.c.mute),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(PhB.caretUp, size: 14, color: context.c.mute),
                      ],
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        total,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          fontFeatures: moneyFeatures,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        FilledButton(onPressed: onPay, child: const Text('Bayar')),
      ],
    ),
  );
}
