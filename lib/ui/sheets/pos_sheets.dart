import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/business_ops.dart';
import '../../data/models.dart';
import '../../domain/loan.dart' show parseRate;
import '../../domain/pos.dart';
import '../../platform/invoice_pdf.dart';
import '../widgets/common.dart';
import 'business_sheets.dart';
import 'managers.dart';
import 'plans.dart';

Widget _amountRow(
  BuildContext context,
  String label,
  String value, {
  bool strong = false,
  Color? color,
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 4),
  child: Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Flexible(
        flex: 3,
        child: Text(
          label,
          style: TextStyle(
            color: strong ? context.c.ink : context.c.mute,
            fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
      const SizedBox(width: 12),
      Flexible(
        flex: 2,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              fontSize: strong ? 18 : 14,
              fontWeight: strong ? FontWeight.w700 : FontWeight.w600,
              fontFeatures: moneyFeatures,
              color: color,
            ),
          ),
        ),
      ),
    ],
  ),
);

// ================================================================ keranjang

/// Isi keranjang dengan tombol jumlah, diskon, tahan, dan bayar.
class CartView extends StatelessWidget {
  const CartView({
    super.key,
    required this.cart,
    required this.onChanged,
    required this.onPay,
    required this.onHold,
    this.shrink = false,
  });
  final Cart cart;
  final VoidCallback onChanged, onPay, onHold;

  /// Setinggi isinya (lembar bawah), bukan memenuhi ruang (panel samping).
  final bool shrink;

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final list = ListView.separated(
      shrinkWrap: shrink,
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
      itemCount: cart.lines.length,
      separatorBuilder: (_, _) => Divider(height: 1, color: context.c.line),
      itemBuilder: (_, i) => _line(context, cart.lines[i], m),
    );
    return Column(
      mainAxisSize: shrink ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        shrink ? Flexible(child: list) : Expanded(child: list),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: context.c.line)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (cart.discountAmount > 0)
                _amountRow(context, 'Subtotal', m.plain(cart.subtotal)),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () async {
                  await showPanel<void>(
                    context,
                    maxWidth: 420,
                    (_) => DiscountSheet(cart: cart),
                  );
                  onChanged();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: cart.discountAmount > 0
                      ? _amountRow(
                          context,
                          cart.percent
                              ? 'Diskon ${fmtQty(cart.discount.clamp(0, 100))}%'
                              : 'Diskon',
                          m.plain(-cart.discountAmount),
                        )
                      : Text(
                          'Beri diskon',
                          style: TextStyle(
                            color: context.c.brand,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
              _amountRow(context, 'Total', m.plain(cart.total), strong: true),
              const SizedBox(height: 12),
              Row(
                children: [
                  OutlinedButton(onPressed: onHold, child: const Text('Tahan')),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: onPay,
                      child: const Text('Bayar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _line(BuildContext context, InvoiceLine l, Money m) {
    final info = InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () async {
        await showPanel<void>(
          context,
          maxWidth: 420,
          (_) => CartLineSheet(cart: cart, line: l),
        );
        onChanged();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 2),
            Text(
              m.plain(l.total),
              style: TextStyle(
                color: context.c.mute,
                fontFeatures: moneyFeatures,
              ),
            ),
          ],
        ),
      ),
    );
    final stepper = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: l.qty <= 1 ? 'Hapus ${l.name}' : 'Kurangi ${l.name}',
          onPressed: () {
            haptic(context);
            cart.setQty(l, l.qty - 1);
            onChanged();
          },
          icon: Icon(l.qty <= 1 ? PhR.trash : PhB.minus, size: 18),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 28),
          child: Text(
            fmtQty(l.qty),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontFeatures: moneyFeatures,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Tambah ${l.name}',
          onPressed: () {
            haptic(context);
            cart.setQty(l, l.qty + 1);
            onChanged();
          },
          icon: const Icon(PhB.plus, size: 18),
        ),
      ],
    );
    if (isBigText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [info, stepper],
      );
    }
    return Row(
      children: [
        Expanded(child: info),
        const SizedBox(width: 8),
        stepper,
      ],
    );
  }
}

/// Mengubah jumlah (boleh pecahan, mis. 0,5 kg) dan harga satu baris.
class CartLineSheet extends StatefulWidget {
  const CartLineSheet({super.key, required this.cart, required this.line});
  final Cart cart;
  final InvoiceLine line;
  @override
  State<CartLineSheet> createState() => _CartLineSheetState();
}

class _CartLineSheetState extends State<CartLineSheet> {
  late final qty = TextEditingController(text: fmtQty(widget.line.qty));
  late final price = TextEditingController(text: fmtInput(widget.line.price));
  @override
  void dispose() {
    qty.dispose();
    price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(widget.line.name),
      panelBody([
        TextField(
          controller: qty,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Jumlah',
            helperText: 'Boleh pecahan, misalnya 0,5',
          ),
        ),
        const SizedBox(height: 12),
        moneyField(context, price, 'Harga satuan'),
        saveRow(
          context,
          onSave: () {
            final q = parseQty(qty.text);
            if (q <= 0) return toast(context, 'Isi jumlah lebih dari 0');
            widget.line.price = parseAmount(price.text);
            widget.cart.setQty(widget.line, q);
            Navigator.pop(context);
          },
          onDelete: () {
            widget.cart.setQty(widget.line, 0);
            Navigator.pop(context);
          },
        ),
      ]),
    ],
  );
}

/// Barang tanpa data produk: nama (opsional) dan harga.
class FreeItemSheet extends StatefulWidget {
  const FreeItemSheet({super.key});
  @override
  State<FreeItemSheet> createState() => _FreeItemSheetState();
}

class _FreeItemSheetState extends State<FreeItemSheet> {
  final name = TextEditingController();
  final price = TextEditingController();
  @override
  void dispose() {
    name.dispose();
    price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader('Ketik nominal'),
      panelBody([
        moneyField(context, price, 'Harga', autofocus: true),
        const SizedBox(height: 12),
        TextField(
          controller: name,
          maxLength: 60,
          decoration: const InputDecoration(
            labelText: 'Nama barang (opsional)',
            counterText: '',
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () {
            final v = parseAmount(price.text);
            if (v <= 0) return toast(context, 'Isi harga');
            Navigator.pop(context, (name.text, v));
          },
          child: const Text('Masukkan keranjang'),
        ),
      ]),
    ],
  );
}

class DiscountSheet extends StatefulWidget {
  const DiscountSheet({super.key, required this.cart});
  final Cart cart;
  @override
  State<DiscountSheet> createState() => _DiscountSheetState();
}

class _DiscountSheetState extends State<DiscountSheet> {
  late bool percent = widget.cart.percent;
  late final value = TextEditingController(
    text: widget.cart.percent
        ? (widget.cart.discount == 0 ? '' : fmtQty(widget.cart.discount))
        : fmtInput(widget.cart.discount.round()),
  );
  @override
  void dispose() {
    value.dispose();
    super.dispose();
  }

  void save(num v) {
    widget.cart
      ..percent = percent
      ..discount = percent ? v.clamp(0, 100) : v;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader('Diskon'),
      panelBody([
        Segmented<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Rupiah')),
            ButtonSegment(value: true, label: Text('Persen')),
          ],
          selected: {percent},
          onSelectionChanged: (s) => setState(() {
            percent = s.first;
            value.clear();
          }),
        ),
        const SizedBox(height: 12),
        if (percent)
          TextField(
            controller: value,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Diskon',
              suffixText: '%',
            ),
          )
        else
          moneyField(context, value, 'Diskon', autofocus: true),
        const SizedBox(height: 16),
        Row(
          children: [
            if (widget.cart.discount > 0) ...[
              OutlinedButton(
                onPressed: () => save(0),
                child: const Text('Tanpa diskon'),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: FilledButton(
                onPressed: () => save(
                  percent ? parseRate(value.text) : parseAmount(value.text),
                ),
                child: const Text('Pakai'),
              ),
            ),
          ],
        ),
      ]),
    ],
  );
}

// ================================================================ tahan pesanan

class HoldSheet extends StatefulWidget {
  const HoldSheet({super.key, required this.initial, required this.fallback});
  final String initial, fallback;
  @override
  State<HoldSheet> createState() => _HoldSheetState();
}

class _HoldSheetState extends State<HoldSheet> {
  late final name = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void save() => Navigator.pop(
    context,
    name.text.trim().isEmpty ? widget.fallback : name.text.trim(),
  );

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader(
        'Tahan pesanan',
        subtitle: 'Layani pembeli lain dulu, lanjutkan lagi nanti',
      ),
      panelBody([
        TextField(
          controller: name,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(
            labelText: 'Nama atau nomor meja',
            counterText: '',
          ),
          onSubmitted: (_) => save(),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: save, child: const Text('Tahan')),
      ]),
    ],
  );
}

class HeldSheet extends StatelessWidget {
  const HeldSheet({super.key, required this.bookId});
  final String bookId;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final list = r.settings.heldOrders
        .where((h) => h.bookId == bookId)
        .toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Pesanan ditahan'),
        panelBody([
          if (list.isEmpty)
            const EmptyState(
              icon: 'clock',
              title: 'Tidak ada pesanan ditahan',
              subtitle: 'Pesanan yang ditahan dari keranjang tampil di sini.',
            ),
          for (final h in list)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(h.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                '${relDay(h.at)} ${ftime(h.at)}, ${h.cart.itemCount} barang, ${m.plain(h.cart.total)}',
              ),
              trailing: IconButton(
                tooltip: 'Batalkan pesanan ${h.name}',
                icon: const Icon(PhR.trash),
                onPressed: () async {
                  final yes = await showDialog<bool>(
                    context: context,
                    builder: (d) => AlertDialog(
                      title: const Text('Batalkan pesanan?'),
                      content: Text('Isi pesanan "${h.name}" akan dibuang.'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(d, false),
                          child: const Text('Kembali'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(d, true),
                          child: const Text('Batalkan pesanan'),
                        ),
                      ],
                    ),
                  );
                  if (yes != true) return;
                  r.settings.heldOrders = r.settings.heldOrders
                    ..removeWhere((x) => x.at == h.at && x.bookId == bookId);
                  await r.saveSettings();
                },
              ),
              onTap: () => Navigator.pop(context, h),
            ),
        ]),
      ],
    );
  }
}

// ================================================================ bayar

/// Pembayaran: pilih akun, uang diterima dan kembalian, atau bayar nanti.
/// Hasilnya true bila nota sudah tersimpan.
class PaySheet extends StatefulWidget {
  const PaySheet({super.key, required this.book, required this.cart});
  final Book book;
  final Cart cart;
  @override
  State<PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<PaySheet> {
  final cash = TextEditingController();
  String? acc;
  bool later = false;
  bool busy = false;
  Invoice? done;

  @override
  void initState() {
    super.initState();
    final r = AppScope.read(context);
    final list = _accounts(r.accounts);
    acc =
        (list.where((a) => a.id == r.settings.posAccount).firstOrNull ??
                list.where((a) => a.kind == 'cash').firstOrNull ??
                list.firstOrNull)
            ?.id;
  }

  /// Uang penjualan masuk ke akun aset, bukan kartu kredit atau paylater.
  List<Account> _accounts(List<Account> all) => [
    for (final a in all)
      if (a.type == AccountType.asset) a,
  ];

  @override
  void dispose() {
    cash.dispose();
    super.dispose();
  }

  Future<void> pay() async {
    if (busy) return;
    final r = context.repo;
    final total = widget.cart.total;
    if (later && widget.cart.contactId == null) {
      return toast(context, 'Pilih pelanggan dulu supaya piutangnya jelas');
    }
    final isCash = !later && r.account(acc)?.kind == 'cash';
    final given = isCash ? parseAmount(cash.text) : 0;
    if (given > 0 && given < total) {
      return toast(
        context,
        'Uang diterima kurang ${moneyOf(context).plain(total - given)}',
      );
    }
    setState(() => busy = true);
    try {
      final inv = await checkoutCart(
        r,
        widget.book,
        widget.cart,
        accountId: acc,
        cash: given,
        payLater: later,
      );
      if (!later && r.settings.posAccount != acc) {
        r.settings.posAccount = acc;
        await r.saveSettings();
      }
      if (!mounted) return;
      sfx(context, Sfx.coin);
      setState(() => done = inv);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> receipt(Invoice inv) async {
    final r = context.repo;
    final ok = await shareInvoicePdf(
      await buildReceiptPdf(r, inv),
      'struk-${inv.number}.pdf',
      invoiceText(r, inv),
    );
    if (!ok && mounted) toast(context, 'Struk belum tersimpan');
  }

  @override
  Widget build(BuildContext context) {
    final inv = done;
    // Setelah nota tersimpan, menutup lembar dengan cara apa pun harus
    // mengosongkan keranjang.
    return PopScope<bool>(
      canPop: inv == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) Navigator.of(context).pop(true);
      },
      child: inv == null ? _form(context) : _done(context, inv),
    );
  }

  Widget _form(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final total = widget.cart.total;
    final accounts = _accounts(r.accounts);
    final contacts = r
        .contactsOf(widget.book.id)
        .where((c) => c.kind == ContactKind.customer)
        .toList();
    final isCash = !later && r.account(acc)?.kind == 'cash';
    final given = parseAmount(cash.text);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Pembayaran'),
        panelBody([
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              m.plain(total),
              style: Theme.of(context).textTheme.displaySmall
                  ?.copyWith(fontFeatures: moneyFeatures),
            ),
          ),
          const SizedBox(height: 16),
          Text('Dibayar ke', style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final a in accounts)
                ChoiceChip(
                  label: Text(a.name),
                  showCheckmark: false,
                  selected: !later && acc == a.id,
                  onSelected: (_) => setState(() {
                    acc = a.id;
                    later = false;
                  }),
                ),
              ChoiceChip(
                label: const Text('Bayar nanti'),
                showCheckmark: false,
                selected: later,
                onSelected: (_) => setState(() => later = true),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (isCash) ...[
            TextField(
              controller: cash,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsFormatter()],
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 18,
                fontFeatures: moneyFeatures,
              ),
              decoration: InputDecoration(
                labelText: 'Uang diterima',
                helperText: 'Kosongkan bila uangnya pas',
                prefixText: '${r.settings.currencySymbol} ',
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => pay(),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final v in cashSuggestions(total))
                  ActionChip(
                    label: Text(v == total ? 'Uang pas' : m.plain(v)),
                    onPressed: () => setState(() => cash.text = fmtInput(v)),
                  ),
              ],
            ),
            if (given > 0) ...[
              const SizedBox(height: 8),
              _amountRow(
                context,
                given < total ? 'Kurang' : 'Kembalian',
                m.plain((given - total).abs()),
                strong: true,
                color: given < total ? context.c.expense : context.c.income,
              ),
            ],
            const SizedBox(height: 16),
          ],
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String?>(
                  // Dibuat ulang saat pelanggan baru dipilih otomatis.
                  key: ValueKey(widget.cart.contactId),
                  isExpanded: true,
                  icon: const Icon(PhB.caretDown, size: 16),
                  initialValue:
                      contacts.any((c) => c.id == widget.cart.contactId)
                      ? widget.cart.contactId
                      : null,
                  decoration: InputDecoration(
                    labelText: later ? 'Pelanggan' : 'Pelanggan (opsional)',
                  ),
                  items: [
                    const DropdownMenuItem(child: Text('Pelanggan umum')),
                    for (final c in contacts)
                      DropdownMenuItem(
                        value: c.id,
                        child: Text(c.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => widget.cart.contactId = v),
                ),
              ),
              IconButton(
                tooltip: 'Pelanggan baru',
                icon: const Icon(PhB.userPlus),
                onPressed: () async {
                  final c = await showPanel<Contact>(
                    context,
                    (_) => ContactEditor(
                      book: widget.book,
                      kind: ContactKind.customer,
                    ),
                  );
                  if (c != null && mounted) {
                    setState(() => widget.cart.contactId = c.id);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : pay,
            child: Text(later ? 'Simpan sebagai piutang' : 'Selesaikan'),
          ),
        ]),
      ],
    );
  }

  Widget _done(BuildContext context, Invoice inv) {
    final m = moneyOf(context);
    final change = inv.change;
    final phone = context.repo.contact(inv.contactId)?.phone ?? '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          inv.settled ? 'Pembayaran diterima' : 'Tercatat sebagai piutang',
          subtitle: inv.number,
        ),
        panelBody([
          Text(
            change > 0 ? 'Kembalian' : 'Total',
            style: TextStyle(color: context.c.mute),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              m.plain(change > 0 ? change : inv.total),
              style: Theme.of(context).textTheme.displaySmall?.copyWith(
                fontFeatures: moneyFeatures,
                color: context.c.income,
              ),
            ),
          ),
          if (change > 0) ...[
            const SizedBox(height: 8),
            _amountRow(context, 'Total', m.plain(inv.total)),
            _amountRow(context, 'Uang diterima', m.plain(inv.cashGiven)),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => receipt(inv),
                  icon: const Icon(PhR.filePdf),
                  label: Text(canShareFiles ? 'Bagikan struk' : 'Simpan struk'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () =>
                      openWhatsApp(phone, invoiceText(context.repo, inv)),
                  icon: const Icon(PhR.chatCircleText),
                  label: const Text('Kirim WA'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Transaksi baru'),
          ),
        ]),
      ],
    );
  }
}

// ================================================================ rekap & tutup kasir

class RecapSheet extends StatefulWidget {
  const RecapSheet({super.key, required this.book});
  final Book book;
  @override
  State<RecapSheet> createState() => _RecapSheetState();
}

class _RecapSheetState extends State<RecapSheet> {
  DateTime day = dayOf(DateTime.now());
  late final float = TextEditingController(
    text: fmtInput(AppScope.read(context).settings.posFloat(widget.book.id)),
  );
  final counted = TextEditingController();

  @override
  void dispose() {
    float.dispose();
    counted.dispose();
    super.dispose();
  }

  void move(int days) => setState(() {
    day = DateTime(day.year, day.month, day.day + days);
    counted.clear();
  });

  Future<void> saveFloat() async {
    final r = context.repo;
    final v = parseAmount(float.text);
    if (r.settings.posFloat(widget.book.id) == v) return;
    r.settings.setPosFloat(widget.book.id, v);
    await r.saveSettings();
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final id = widget.book.id;
    final x = posRecap(
      r.invoicesOf(id),
      r.allTxns.where((t) => t.bookId == id).toList(),
      day,
      isCash: (a) => r.account(a)?.kind == 'cash',
    );
    final today = !day.isBefore(dayOf(DateTime.now()));
    final expected = parseAmount(float.text) + x.cashFlow;
    final physical = parseAmount(counted.text);
    final diff = physical - expected;
    String accName(String? a) => r.account(a)?.name ?? 'Tanpa dompet';

    String text() => [
      '*Rekap ${widget.book.shopName}*',
      fday(day),
      '',
      'Penjualan: ${m.plain(x.sales)} (${x.count} nota)',
      'Laba kotor: ${m.plain(x.profit)}',
      if (x.unpaid > 0) 'Belum dibayar: ${m.plain(x.unpaid)}',
      '',
      'Uang diterima:',
      for (final (a, v) in x.received) '• ${accName(a)}: ${m.plain(v)}',
      if (counted.text.isNotEmpty) ...[
        '',
        'Uang di laci: ${m.plain(physical)}',
        'Seharusnya: ${m.plain(expected)}',
        'Selisih: ${m.plain(diff)}',
      ],
      if (x.items.isNotEmpty) ...[
        '',
        'Terlaris:',
        for (final i in x.items.take(5))
          '• ${i.$1}: ${fmtQty(i.$2)}, ${m.plain(i.$3)}',
      ],
    ].join('\n');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Rekap kasir'),
        panelBody([
          Row(
            children: [
              IconButton(
                tooltip: 'Hari sebelumnya',
                onPressed: () => move(-1),
                icon: const Icon(PhB.caretLeft),
              ),
              Expanded(
                child: Text(
                  relDay(day),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Hari berikutnya',
                onPressed: today ? null : () => move(1),
                icon: const Icon(PhB.caretRight),
              ),
            ],
          ),
          const SizedBox(height: 8),
          HeroCard(
            label: 'Penjualan',
            amount: x.sales,
            caption: Text(
              x.count == 0
                  ? 'Belum ada penjualan'
                  : '${x.count} nota, rata-rata ${m(x.average)}',
            ),
            stats: [
              HeroStat(
                label: 'Laba kotor',
                value: m(x.profit),
                icon: 'trend',
                color: 0xFF0CA678,
              ),
              HeroStat(
                label: 'Belum dibayar',
                value: m(x.unpaid),
                icon: 'handcoins',
                color: 0xFFF0693A,
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (x.received.isNotEmpty) ...[
            SectionCard(
              title: 'Uang diterima',
              child: Column(
                children: [
                  for (final (a, v) in x.received)
                    _amountRow(context, accName(a), m(v)),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          SectionCard(
            title: 'Cocokkan uang di laci',
            subtitle:
                'Modal awal ditambah uang tunai masuk, dikurangi yang keluar',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: float,
                  keyboardType: TextInputType.number,
                  inputFormatters: [ThousandsFormatter()],
                  decoration: InputDecoration(
                    labelText: 'Modal awal',
                    prefixText: '${r.settings.currencySymbol} ',
                  ),
                  onChanged: (_) {
                    setState(() {});
                    saveFloat();
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: counted,
                  keyboardType: TextInputType.number,
                  inputFormatters: [ThousandsFormatter()],
                  decoration: InputDecoration(
                    labelText: 'Uang yang dihitung',
                    prefixText: '${r.settings.currencySymbol} ',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                _amountRow(context, 'Uang tunai hari itu', m(x.cashFlow)),
                _amountRow(context, 'Seharusnya di laci', m(expected)),
                if (counted.text.isNotEmpty)
                  _amountRow(
                    context,
                    diff == 0
                        ? 'Cocok'
                        : diff > 0
                        ? 'Lebih'
                        : 'Kurang',
                    m(diff.abs()),
                    strong: true,
                    color: diff == 0
                        ? context.c.income
                        : diff > 0
                        ? context.c.gold
                        : context.c.expense,
                  ),
              ],
            ),
          ),
          if (x.items.isNotEmpty) ...[
            const SizedBox(height: 16),
            SectionCard(
              title: 'Barang terjual',
              child: Column(
                children: [
                  for (final i in x.items)
                    _amountRow(context, '${fmtQty(i.$2)} × ${i.$1}', m(i.$3)),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => openWhatsApp('', text()),
            icon: const Icon(PhR.chatCircleText),
            label: const Text('Kirim rekap lewat WA'),
          ),
        ]),
      ],
    );
  }
}
