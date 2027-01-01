import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/business_ops.dart';
import '../../data/models.dart';
import '../../data/repository.dart' show newId;
import '../../domain/business.dart';
import '../../platform/invoice_pdf.dart' deferred as pdf;
import '../../platform/share_files.dart';
import '../widgets/common.dart';
import 'contact_editor.dart';
import 'form_parts.dart';
import 'input_parts.dart';

class InvoiceList extends StatelessWidget {
  const InvoiceList({super.key, required this.list});
  final List<Invoice> list;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    if (list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text('Tidak ada.', style: TextStyle(color: context.c.mute)),
      );
    }
    final now = DateTime.now();
    return Column(
      children: [
        for (final i in list)
          InkWell(
            borderRadius: context.look.small,
            onTap: () => openInvoice(context, i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  IconTile(
                    icon: i.kind == InvoiceKind.sale ? 'store' : 'package',
                    color: i.kind == InvoiceKind.sale ? 0xFF0CA678 : 0xFF1C7ED6,
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.contact(i.contactId)?.name ??
                              (i.kind == InvoiceKind.sale
                                  ? 'Pelanggan umum'
                                  : 'Pemasok'),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '${i.number} · ${fshort(i.date)}',
                          style: TextStyle(color: context.c.mute, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  // Huruf besar: nominalnya mengecil, tidak meluap.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * .4,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            m(i.total),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontFeatures: moneyFeatures,
                            ),
                          ),
                          if (i.settled)
                            Pill('Lunas', color: context.c.income)
                          else
                            Pill(
                              i.due != null && i.due!.isBefore(dayOf(now))
                                  ? 'Lewat tempo · sisa ${m.short(i.remaining)}'
                                  : 'Sisa ${m.short(i.remaining)}',
                              color:
                                  i.due != null && i.due!.isBefore(dayOf(now))
                                  ? context.c.expense
                                  : context.c.gold,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

Future<void> openInvoice(BuildContext c, Invoice i) =>
    showPanel(c, (_) => InvoiceDetail(id: i.id));

class InvoiceDetail extends StatelessWidget {
  const InvoiceDetail({super.key, required this.id});
  final String id;

  Future<void> _share(BuildContext context, Invoice inv) async {
    final r = context.repo;
    await pdf.loadLibrary();
    final bytes = await pdf.buildInvoicePdf(r, inv);
    final ok = await shareInvoicePdf(
      bytes,
      '${inv.number}.pdf',
      invoiceText(r, inv),
    );
    if (!ok && context.mounted) {
      toast(context, 'Tidak bisa membagikan file di perangkat ini');
    }
  }

  Future<void> _receipt(BuildContext context, Invoice inv) async {
    final r = context.repo;
    await pdf.loadLibrary();
    final ok = await shareInvoicePdf(
      await pdf.buildReceiptPdf(r, inv),
      'struk-${inv.number}.pdf',
      invoiceText(r, inv),
    );
    if (!ok && context.mounted) toast(context, 'Struk belum tersimpan');
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final inv = r.invoice(id);
    if (inv == null || inv.deleted) return const SizedBox(height: 80);
    final m = moneyOf(context);
    final c = r.contact(inv.contactId);
    final sale = inv.kind == InvoiceKind.sale;
    final pays =
        r.allTxns.where((t) => t.invoiceId == inv.id && !t.deleted).toList()
          ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          inv.number,
          subtitle: [
            sale ? 'Penjualan' : 'Pembelian',
            fdate(inv.date),
            if (c != null) c.name,
          ].join(' · '),
          trailing: IconButton(
            tooltip: 'Ubah',
            icon: const Icon(PhR.pencilSimple),
            onPressed: () => showPanel(
              context,
              (_) => InvoiceEditor(
                book: r.book(inv.bookId)!,
                kind: inv.kind,
                existing: inv,
              ),
            ),
          ),
        ),
        panelBody([
          for (final l in inv.lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '${fmtQty(l.qty)} × ${m.tight(l.price)}',
                          style: TextStyle(color: context.c.mute, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    m(l.total),
                    style: const TextStyle(fontFeatures: moneyFeatures),
                  ),
                ],
              ),
            ),
          const Divider(),
          if (inv.discount > 0)
            _kv(context, 'Diskon', '-${m.tight(inv.discount)}'),
          if (inv.shipping > 0) _kv(context, 'Ongkir', m(inv.shipping)),
          _kv(context, 'Total', m(inv.total), strong: true),
          if (sale && inv.cogs > 0)
            _kv(
              context,
              'Laba kotor',
              '${m.tight(inv.total - inv.cogs)} (HPP ${m.tight(inv.cogs)})',
            ),
          _kv(context, 'Dibayar', m(inv.paid)),
          if (inv.overpaid > 0) ...[
            _kv(context, 'Lebih bayar', m(inv.overpaid), strong: true),
            Text(
              sale
                  ? 'Total nota lebih kecil dari uang yang diterima. Kembalikan selisihnya ke pembeli dan catat sebagai pengeluaran.'
                  : 'Total pembelian lebih kecil dari uang yang dibayar. Minta selisihnya ke pemasok dan catat sebagai pemasukan.',
              style: TextStyle(color: context.c.expense, fontSize: 13),
            ),
          ],
          if (inv.change > 0)
            _kv(
              context,
              'Kembalian',
              '${m.tight(inv.change)} dari ${m.tight(inv.cashGiven)}',
            ),
          if (!inv.settled)
            _kv(context, 'Sisa', m(inv.remaining), strong: true),
          if (!inv.settled && inv.due != null)
            _kv(context, 'Jatuh tempo', fdate(inv.due!)),
          if (pays.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Pembayaran',
              style: TextStyle(
                color: context.c.mute,
                fontWeight: FontWeight.w600,
              ),
            ),
            for (final t in pays)
              _kv(
                context,
                '${fshort(t.occurredAt)} · ${r.account(t.accountId)?.name ?? ''}',
                m(t.amount),
              ),
          ],
          const SizedBox(height: 14),
          if (!inv.settled)
            FilledButton.icon(
              onPressed: () => _askPay(context, inv),
              icon: const Icon(PhB.handCoins),
              label: Text(sale ? 'Terima pembayaran' : 'Bayar pemasok'),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _share(context, inv),
                  icon: const Icon(PhR.filePdf),
                  label: Text(canShareFiles ? 'Bagikan PDF' : 'Simpan PDF'),
                ),
              ),
              if (sale && (c?.phone ?? '').isNotEmpty) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        openWhatsApp(c!.phone, invoiceText(r, inv)),
                    icon: const Icon(PhR.chatCircleText),
                    label: const Text('Kirim WA'),
                  ),
                ),
              ],
            ],
          ),
          if (sale) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _receipt(context, inv),
              icon: const Icon(PhR.notebook),
              label: const Text('Struk kasir'),
            ),
          ],
          const SizedBox(height: 8),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: context.c.expense),
            onPressed: () async {
              final nav = Navigator.of(context);
              final yes = await showPop<bool>(
                context: context,
                builder: (d) => AlertDialog(
                  title: const Text('Hapus nota?'),
                  content: const Text(
                    'Stok dikembalikan dan pembayaran nota ini ikut dihapus.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(d, false),
                      child: const Text('Batal'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(d, true),
                      child: const Text('Hapus'),
                    ),
                  ],
                ),
              );
              if (yes != true) return;
              await deleteInvoice(r, inv);
              nav.pop();
            },
            icon: const Icon(PhR.trash),
            label: const Text('Hapus nota'),
          ),
        ]),
      ],
    );
  }

  Widget _kv(BuildContext context, String k, String v, {bool strong = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(
              child: Text(
                k,
                style: TextStyle(
                  color: strong ? context.c.ink : context.c.mute,
                  fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            Text(
              v,
              style: TextStyle(
                fontWeight: strong ? FontWeight.w700 : FontWeight.w600,
                fontFeatures: moneyFeatures,
              ),
            ),
          ],
        ),
      );

  Future<void> _askPay(BuildContext context, Invoice inv) async {
    final r = context.repo;
    final amount = TextEditingController(text: fmtInput(inv.remaining));
    String? acc = r.mainAccount?.id;
    await showPanel(
      context,
      maxWidth: 440,
      (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PanelHeader('Pembayaran'),
          panelBody([
            moneyField(ctx, amount, 'Jumlah', autofocus: true),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              isExpanded: true,
              icon: const Icon(PhB.caretDown, size: 16),
              initialValue: acc,
              decoration: const InputDecoration(labelText: 'Dompet'),
              items: [
                for (final a in r.accounts)
                  DropdownMenuItem(value: a.id, child: Text(a.name)),
              ],
              onChanged: (v) => acc = v,
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => once(ctx, () async {
                final v = parseAmount(amount.text);
                if (v <= 0) return toast(ctx, 'Isi jumlah');
                final nav = Navigator.of(ctx);
                await payInvoice(r, inv, v, acc);
                nav.pop();
              }),
              child: const Text('Simpan'),
            ),
          ]),
        ],
      ),
    );
  }
}

Future<void> openInvoiceEditor(BuildContext c, Book book, InvoiceKind kind) =>
    showPanel(c, (_) => InvoiceEditor(book: book, kind: kind), maxWidth: 720);

class InvoiceEditor extends StatefulWidget {
  const InvoiceEditor({
    super.key,
    required this.book,
    required this.kind,
    this.existing,
  });
  final Book book;
  final InvoiceKind kind;
  final Invoice? existing;
  @override
  State<InvoiceEditor> createState() => _InvoiceEditorState();
}

class _Row {
  _Row(this.line)
    : qty = TextEditingController(text: fmtQty(line.qty)),
      price = TextEditingController(text: fmtInput(line.price)),
      name = TextEditingController(text: line.name);
  final InvoiceLine line;
  final TextEditingController qty, price, name;
}

class _InvoiceEditorState extends State<InvoiceEditor> {
  late final Invoice inv = widget.existing != null
      ? Invoice.fromJson(widget.existing!.toJson())
      : Invoice(
          id: newId(),
          bookId: widget.book.id,
          kind: widget.kind,
          number: nextInvoiceNumber(
            context.repo.invoicesEverOf(widget.book.id),
            widget.kind,
            DateTime.now(),
          ),
          date: DateTime.now(),
        );
  late final rows = [for (final l in inv.lines) _Row(l)];
  late final discount = TextEditingController(text: fmtInput(inv.discount));
  late final shipping = TextEditingController(text: fmtInput(inv.shipping));
  late final memo = TextEditingController(text: inv.memo);
  late final payNow = TextEditingController();
  late String? acc = context.repo.mainAccount?.id;
  bool payFull = true;
  bool get isNew => widget.existing == null;
  bool get sale => inv.kind == InvoiceKind.sale;

  @override
  void initState() {
    super.initState();
    // Total ikut berubah selagi diskon dan ongkir diketik.
    discount.addListener(_typed);
    shipping.addListener(_typed);
  }

  void _typed() => setState(() {});

  void sync() {
    for (final r in rows) {
      r.line
        ..name = r.name.text.trim()
        ..qty = parseQty(r.qty.text)
        ..price = parseAmount(r.price.text);
    }
    inv
      ..lines = [
        for (final r in rows)
          if (r.line.name.isNotEmpty && r.line.qty > 0) r.line,
      ]
      ..discount = parseAmount(discount.text)
      ..shipping = parseAmount(shipping.text)
      ..memo = memo.text.trim();
  }

  void addProduct(Product p) => setState(() {
    final existing = rows.where((r) => r.line.productId == p.id).firstOrNull;
    if (existing != null) {
      final q = parseQty(existing.qty.text) + 1;
      existing.qty.text = fmtQty(q);
      return;
    }
    rows.add(
      _Row(
        InvoiceLine(
          productId: p.id,
          name: p.name,
          price: sale ? p.price : p.cost,
          cost: sale ? p.cost : 0,
        ),
      ),
    );
  });

  Future<void> save() => once(this, _save);

  Future<void> _save() async {
    sync();
    if (inv.lines.isEmpty) {
      return toast(context, 'Tambahkan minimal satu barang');
    }
    final r = context.repo;
    final nav = Navigator.of(context);
    final pay = isNew ? (payFull ? inv.total : parseAmount(payNow.text)) : 0;
    await saveInvoice(
      r,
      inv,
      previous: widget.existing,
      payNow: pay,
      accountId: acc,
      paidAt: inv.date,
    );
    if (inv.overpaid > 0 && mounted) {
      toast(
        context,
        'Sudah dibayar ${moneyOf(context)(inv.overpaid)} lebih dari total baru',
      );
    }
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    sync();
    final products = r.productsOf(widget.book.id);
    final contacts = r
        .contactsOf(widget.book.id)
        .where(
          (c) => c.kind == (sale ? ContactKind.customer : ContactKind.supplier),
        )
        .toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          isNew
              ? (sale ? 'Nota penjualan' : 'Pembelian stok')
              : 'Ubah ${inv.number}',
          subtitle: inv.number,
        ),
        panelBody([
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  icon: const Icon(PhB.caretDown, size: 16),
                  initialValue: contacts.any((c) => c.id == inv.contactId)
                      ? inv.contactId
                      : null,
                  decoration: InputDecoration(
                    labelText: sale ? 'Pelanggan' : 'Pemasok',
                  ),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Text(sale ? 'Pelanggan umum' : 'Tanpa nama'),
                    ),
                    for (final c in contacts)
                      DropdownMenuItem(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) => setState(() => inv.contactId = v),
                ),
              ),
              IconButton(
                tooltip: 'Kontak baru',
                icon: const Icon(PhB.userPlus),
                onPressed: () async {
                  final c = await showPanel<Contact>(
                    context,
                    (_) => ContactEditor(
                      book: widget.book,
                      kind: sale ? ContactKind.customer : ContactKind.supplier,
                    ),
                  );
                  if (c != null) setState(() => inv.contactId = c.id);
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              dateChip(
                context,
                'Tanggal',
                inv.date,
                (d) => setState(() => inv.date = d ?? inv.date),
                clearable: false,
              ),
              dateChip(
                context,
                'Jatuh tempo',
                inv.due,
                (d) => setState(() => inv.due = d),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Barang',
            style: TextStyle(fontWeight: FontWeight.w700, color: context.c.ink),
          ),
          const SizedBox(height: 6),
          if (products.isNotEmpty)
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final p in products)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        avatar: const Icon(PhB.plus, size: 14),
                        label: Text(
                          p.trackStock
                              ? '${p.name} (${fmtQty(p.stock)})'
                              : p.name,
                        ),
                        onPressed: () => addProduct(p),
                      ),
                    ),
                ],
              ),
            ),
          for (final (i, row) in rows.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: TextField(
                      controller: row.name,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Nama',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 56,
                    child: TextField(
                      controller: row.qty,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textAlign: TextAlign.center,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Qty',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 4,
                    child: TextField(
                      controller: row.price,
                      keyboardType: TextInputType.number,
                      inputFormatters: [ThousandsFormatter()],
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Harga',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Hapus baris',
                    icon: const Icon(PhR.x, size: 18),
                    onPressed: () => setState(() => rows.removeAt(i)),
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  setState(() => rows.add(_Row(InvoiceLine(name: '')))),
              icon: const Icon(PhB.plus, size: 16),
              label: const Text('Baris bebas'),
            ),
          ),
          Row(
            children: [
              Expanded(child: moneyField(context, discount, 'Diskon')),
              const SizedBox(width: 10),
              Expanded(child: moneyField(context, shipping, 'Ongkir')),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.c.soft,
              borderRadius: context.look.small,
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Total',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  m(inv.total),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                    fontFeatures: moneyFeatures,
                  ),
                ),
              ],
            ),
          ),
          for (final l in inv.lines)
            if (sale)
              if (r.product(l.productId) case final p?
                  when p.trackStock &&
                      l.qty >
                          p.stock +
                              (widget.existing?.lines
                                      .where((x) => x.productId == p.id)
                                      .fold<num>(0, (a, x) => a + x.qty) ??
                                  0))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Stok ${p.name} tidak cukup (sisa ${fmtQty(p.stock)} ${p.unit})',
                    style: TextStyle(color: context.c.expense, fontSize: 13),
                  ),
                ),
          if (sale && inv.cogs > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Perkiraan laba kotor ${m.tight(inv.total - inv.cogs)}',
                style: TextStyle(
                  color: context.c.income,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          if (isNew) ...[
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: payFull,
              onChanged: (v) => setState(() => payFull = v),
              title: const Text('Dibayar lunas sekarang'),
              subtitle: Text(
                payFull
                    ? 'Uang tercatat masuk ke dompet'
                    : 'Sisanya jadi ${sale ? 'piutang' : 'utang usaha'}',
              ),
            ),
            if (!payFull)
              moneyField(context, payNow, 'Uang muka / DP (boleh 0)'),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              icon: const Icon(PhB.caretDown, size: 16),
              initialValue: acc,
              decoration: InputDecoration(
                labelText: sale ? 'Masuk ke dompet' : 'Dibayar dari dompet',
              ),
              items: [
                for (final a in r.accounts)
                  DropdownMenuItem(value: a.id, child: Text(a.name)),
              ],
              onChanged: (v) => acc = v,
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: memo,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: 'Catatan',
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: save,
            icon: const Icon(PhB.check),
            label: const Text('Simpan nota'),
          ),
        ]),
      ],
    );
  }
}
