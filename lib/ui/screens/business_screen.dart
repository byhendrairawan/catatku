import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/business.dart';
import '../../domain/calc.dart';
import '../../domain/stock.dart';
import '../../domain/tax_recap.dart' show umkmTurnover;
import '../sheets/shop_setup_sheets.dart';
import '../sheets/invoice_sheets.dart';
import '../sheets/product_editor.dart';
import '../sheets/contact_editor.dart';
import '../sheets/txn_editor.dart';
import '../widgets/common.dart';
import '../widgets/grid.dart';
import '../widgets/txn_list.dart';
import 'pos_screen.dart';

/// Membuka mode usaha. Bila belum ada buku usaha, tawarkan untuk membuatnya.
Future<void> openBusiness(BuildContext context) async {
  final r = context.repo;
  if (r.businessBooks.isEmpty) {
    final ok = await showPanel<bool>(context, (_) => const BusinessSetup());
    if (ok != true || !context.mounted) return;
  }
  if (!context.mounted) return;
  await pushScreen<void>(context, (_) => const BusinessScreen());
}

class BusinessScreen extends StatefulWidget {
  const BusinessScreen({super.key});
  @override
  State<BusinessScreen> createState() => _BusinessScreenState();
}

class _BusinessScreenState extends State<BusinessScreen> {
  String? bookId;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final books = r.businessBooks;
    if (books.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Usaha')),
        body: const Center(child: Text('Belum ada buku usaha.')),
      );
    }
    final book = books.firstWhere(
      (b) => b.id == bookId,
      orElse: () => books.first,
    );
    final roomy =
        context.twoCol && MediaQuery.sizeOf(context).width >= _max + 144;
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: PageBar(
          max: context.twoCol ? _max : 900,
          AppBar(
            surfaceTintColor: Colors.transparent,
            title: books.length == 1
                ? Text(book.shopName)
                : DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: book.id,
                      isExpanded: true,
                      icon: const Icon(PhB.caretDown, size: 16),
                      items: [
                        for (final b in books)
                          DropdownMenuItem(
                            value: b.id,
                            child: Text(
                              b.shopName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => bookId = v),
                    ),
                  ),
            actions: [
              IconButton(
                tooltip: 'Profil usaha',
                icon: const Icon(PhR.gear),
                onPressed: () =>
                    showPanel(context, (_) => ShopEditor(book: book)),
              ),
            ],
            bottom: TabBar(
              isScrollable: true,
              // Tab pertama sejajar dengan judul dan kartu di bawahnya.
              padding: EdgeInsets.only(left: roomy ? 56 : 0),
              dividerColor: roomy ? Colors.transparent : null,
              tabAlignment: TabAlignment.start,
              tabs: const [
                Tab(text: 'Ringkasan'),
                Tab(text: 'Nota'),
                Tab(text: 'Produk'),
                Tab(text: 'Kontak'),
                Tab(text: 'Laporan'),
              ],
            ),
          ),
        ),
        body: TabBarView(
          children: [
            _wrap(_Overview(book: book)),
            _wrap(InvoicesTab(book: book)),
            _wrap(ProductsTab(book: book)),
            _wrap(ContactsTab(book: book)),
            _wrap(ReportsTab(book: book)),
          ],
        ),
      ),
    );
  }

  static const _max = 1200.0;

  Widget _wrap(Widget child) => ListView(
    padding: EdgeInsets.fromLTRB(
      context.twoCol ? 28 : 16,
      16,
      context.twoCol ? 28 : 16,
      60,
    ),
    children: [PageBody(max: context.twoCol ? _max : 900, child: child)],
  );
}

// ================================================================ ringkasan
class _Overview extends StatelessWidget {
  const _Overview({required this.book});
  final Book book;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final now = DateTime.now();
    final month = periodRange(PeriodType.month, 0, now);
    final inv = r.invoicesOf(book.id);
    // Disimpan sampai data berubah, bukan disaring ulang tiap gambar ulang.
    final txns = r.memo(
      'bizTxns:${book.id}',
      () => r.allTxns.where((t) => t.bookId == book.id).toList(),
    );
    final pl = profitLoss(inv, txns, month);
    final bs = balanceSheet(inv, r.productsOf(book.id), txns);
    final unpaidSales = inv
        .where((i) => i.kind == InvoiceKind.sale && !i.settled)
        .toList();
    final unpaidBuys = inv
        .where((i) => i.kind == InvoiceKind.purchase && !i.settled)
        .toList();
    final low = r.productsOf(book.id).where((p) => p.lowStock).toList();
    final soon = {
      for (final f in stockForecasts(r.productsOf(book.id), inv, now))
        f.product.id: f,
    };
    // Yang belum menyentuh batas, tetapi habis seminggu ini bila lakunya tetap.
    low.addAll([
      for (final f in soon.values)
        if (!f.product.lowStock) f.product,
    ]);
    final actions = [
      (
        'Jual',
        'store',
        0xFF0CA678,
        () => openInvoiceEditor(context, book, InvoiceKind.sale),
      ),
      (
        'Beli stok',
        'package',
        0xFF1C7ED6,
        () => openInvoiceEditor(context, book, InvoiceKind.purchase),
      ),
      (
        'Biaya',
        'receipt',
        0xFFE8590C,
        () => openTxnEditor(context, kind: TxKind.expense, bookId: book.id),
      ),
      (
        'Modal',
        'vault',
        0xFF7048E8,
        () => openEquity(context, book, capital: true),
      ),
      (
        'Prive',
        'user',
        0xFFD6336C,
        () => openEquity(context, book, capital: false),
      ),
    ];
    final hero = HeroCard(
      motif: Motif.parang,
      label: 'Laba bersih ${bulanPanjang[now.month - 1]}',
      amount: pl.netProfit,
      caption: Text(
        'Omzet ${m.tight(pl.revenue)} · laba kotor ${m.tight(pl.grossProfit)} (${(pl.grossMargin * 100).round()}%)',
      ),
      stats: [
        HeroStat(label: 'Kas usaha', value: m(bs.cash), icon: 'wallet'),
        HeroStat(label: 'Piutang', value: m(bs.receivables), icon: 'handcoins'),
      ],
    );
    final start = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: () => openPos(context, book),
          icon: const Icon(PhB.wallet),
          label: const Text('Buka kasir'),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            for (final a in actions)
              Expanded(
                child: InkWell(
                  borderRadius: context.look.small,
                  onTap: a.$4,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      children: [
                        IconTile(icon: a.$2, color: a.$3, size: 46),
                        const SizedBox(height: 6),
                        Text(
                          a.$1,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
    final cards = <Widget>[
      if (low.isNotEmpty)
        SectionCard(
          title: 'Stok menipis',
          child: Column(
            children: [
              for (final p in low)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Icon(PhF.warningCircle, color: context.c.gold),
                  title: Text(p.name),
                  subtitle: switch (soon[p.id]) {
                    final f? => Text(
                      '${f.days == 0 ? 'Habis hari ini' : 'Habis kira-kira ${f.days} hari lagi'}. '
                      'Beli ${f.toBuy()} ${p.unit} untuk dua minggu.',
                    ),
                    null => null,
                  },
                  trailing: Text(
                    'sisa ${fmtQty(p.stock)} ${p.unit}',
                    style: TextStyle(
                      color: p.lowStock ? context.c.expense : null,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () => showPanel(
                    context,
                    (_) => ProductEditor(book: book, existing: p),
                  ),
                ),
            ],
          ),
        ),
      SectionCard(
        title: 'Piutang pelanggan',
        subtitle: unpaidSales.isEmpty
            ? 'Semua nota sudah lunas'
            : '${unpaidSales.length} nota belum lunas',
        child: InvoiceList(list: unpaidSales.take(6).toList()),
      ),
      if (unpaidBuys.isNotEmpty)
        SectionCard(
          title: 'Utang ke pemasok',
          child: InvoiceList(list: unpaidBuys.take(6).toList()),
        ),
      SectionCard(
        title: 'Transaksi usaha terbaru',
        child: TxnList(
          (txns.where((t) => !t.deleted).toList()
            ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt))),
          limit: 8,
        ),
      ),
    ];
    if (context.twoCol) {
      return CardGrid(
        cols: 2,
        drop: coverRing,
        children: [
          hero,
          AppCard(padding: const EdgeInsets.all(20), child: start),
          ...cards,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        hero,
        const SizedBox(height: 16),
        start,
        for (final x in cards) ...[const SizedBox(height: 14), x],
      ],
    );
  }
}

// ================================================================ nota
class InvoicesTab extends StatefulWidget {
  const InvoicesTab({super.key, required this.book});
  final Book book;
  @override
  State<InvoicesTab> createState() => _InvoicesTabState();
}

class _InvoicesTabState extends State<InvoicesTab> {
  InvoiceKind kind = InvoiceKind.sale;
  bool unpaidOnly = false;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final list = r
        .invoicesOf(widget.book.id)
        .where((i) => i.kind == kind && (!unpaidOnly || !i.settled))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Segmented<InvoiceKind>(
              segments: const [
                ButtonSegment(
                  value: InvoiceKind.sale,
                  label: Text('Penjualan'),
                ),
                ButtonSegment(
                  value: InvoiceKind.purchase,
                  label: Text('Pembelian'),
                ),
              ],
              selected: {kind},
              onSelectionChanged: (s) => setState(() => kind = s.first),
            ),
            const Spacer(),
            FilterChip(
              label: const Text('Belum lunas'),
              selected: unpaidOnly,
              onSelected: (v) => setState(() => unpaidOnly = v),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => openInvoiceEditor(context, widget.book, kind),
          icon: const Icon(PhB.plus),
          label: Text(
            kind == InvoiceKind.sale ? 'Nota penjualan baru' : 'Pembelian baru',
          ),
        ),
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
          child: list.isEmpty
              ? const EmptyState(
                  icon: 'receipt',
                  title: 'Belum ada nota',
                  subtitle: 'Nota yang dibuat tampil di sini.',
                )
              : InvoiceList(list: list),
        ),
      ],
    );
  }
}

// ================================================================ produk
class ProductsTab extends StatelessWidget {
  const ProductsTab({super.key, required this.book});
  final Book book;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final list = r.productsOf(book.id);
    final stockValue = list
        .where((p) => p.trackStock && p.stock > 0)
        .fold<int>(0, (a, p) => a + (p.stock * p.cost).round());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${list.length} produk · nilai stok ${m.tight(stockValue)}',
                style: TextStyle(color: context.c.mute),
              ),
            ),
            FilledButton.icon(
              onPressed: () =>
                  showPanel(context, (_) => ProductEditor(book: book)),
              icon: const Icon(PhB.plus),
              label: const Text('Produk'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
          child: list.isEmpty
              ? const EmptyState(
                  icon: 'package',
                  title: 'Belum ada produk',
                  subtitle: 'Tambahkan barang atau jasa yang kamu jual, lengkap dengan harga modal dan stok.',
                )
              : Column(
                  children: [
                    for (final p in list)
                      InkWell(
                        onTap: () => showPanel(
                          context,
                          (_) => ProductEditor(book: book, existing: p),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              IconTile(
                                icon: 'package',
                                color: p.lowStock ? 0xFFE8590C : 0xFF0CA678,
                                size: 40,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      [
                                        if (p.trackStock)
                                          'Stok ${fmtQty(p.stock)} ${p.unit}',
                                        'modal ${m.tight(p.cost)}',
                                        if (p.price > 0 && p.cost > 0)
                                          'margin ${((p.price - p.cost) / p.price * 100).round()}%',
                                      ].join(' · '),
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: p.lowStock
                                            ? context.c.expense
                                            : context.c.mute,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                m(p.price),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: moneyFeatures,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

// ================================================================ kontak
class ContactsTab extends StatefulWidget {
  const ContactsTab({super.key, required this.book});
  final Book book;
  @override
  State<ContactsTab> createState() => _ContactsTabState();
}

class _ContactsTabState extends State<ContactsTab> {
  ContactKind kind = ContactKind.customer;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final inv = r.invoicesOf(widget.book.id);
    final list = r
        .contactsOf(widget.book.id)
        .where((c) => c.kind == kind)
        .toList();
    int owed(Contact c) => inv
        .where((i) => i.contactId == c.id)
        .fold(0, (a, i) => a + i.remaining);
    int bought(Contact c) =>
        inv.where((i) => i.contactId == c.id).fold(0, (a, i) => a + i.total);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Segmented<ContactKind>(
              segments: const [
                ButtonSegment(
                  value: ContactKind.customer,
                  label: Text('Pelanggan'),
                ),
                ButtonSegment(
                  value: ContactKind.supplier,
                  label: Text('Pemasok'),
                ),
              ],
              selected: {kind},
              onSelectionChanged: (s) => setState(() => kind = s.first),
            ),
            const Spacer(),
            IconButton.filled(
              tooltip: 'Tambah',
              onPressed: () => showPanel(
                context,
                (_) => ContactEditor(book: widget.book, kind: kind),
              ),
              icon: const Icon(PhB.plus),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
          child: list.isEmpty
              ? EmptyState(
                  icon: 'user',
                  title: kind == ContactKind.customer
                      ? 'Belum ada pelanggan'
                      : 'Belum ada pemasok',
                  subtitle: 'Simpan nama dan nomor WA supaya nota bisa langsung dikirim.',
                )
              : Column(
                  children: [
                    for (final c in list)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: context.c.brandSoft,
                          child: Text(
                            c.name.isEmpty
                                ? '?'
                                : c.name.characters.first.toUpperCase(),
                            style: TextStyle(
                              color: context.c.brand,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        title: Text(
                          c.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          [
                            if (c.phone.isNotEmpty) c.phone,
                            'transaksi ${m.short(bought(c))}',
                          ].join(' · '),
                        ),
                        trailing: owed(c) > 0
                            ? Pill(
                                '${kind == ContactKind.customer ? 'Piutang' : 'Utang'} ${m.short(owed(c))}',
                                color: kind == ContactKind.customer
                                    ? context.c.gold
                                    : context.c.spend,
                              )
                            : null,
                        onTap: () => showPanel(
                          context,
                          (_) => ContactEditor(
                            book: widget.book,
                            kind: kind,
                            existing: c,
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

// ================================================================ laporan
class ReportsTab extends StatefulWidget {
  const ReportsTab({super.key, required this.book});
  final Book book;
  @override
  State<ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<ReportsTab> {
  int off = 0;
  bool individual = true;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final now = DateTime.now();
    final range = periodRange(PeriodType.month, off, now);
    final inv = r.invoicesOf(widget.book.id);
    // Disimpan sampai data berubah, bukan disaring ulang tiap gambar ulang.
    final txns = r.memo(
      'bizTxns:${widget.book.id}',
      () => r.allTxns.where((t) => t.bookId == widget.book.id).toList(),
    );
    final pl = profitLoss(inv, txns, range);
    final cf = cashFlow(txns, range);
    final bs = balanceSheet(inv, r.productsOf(widget.book.id), txns);
    final year = range.start.year;
    final own = monthlyOmzet(inv, txns, year);
    // Batas Rp500 juta berlaku per orang, jadi semua usahanya digabung.
    final all = individual ? umkmTurnover(r, year, now) : own;
    final merged = [for (final (i, v) in all.indexed) v != own[i]]
        .contains(true);
    final tax = umkmTax(all, individual: individual);
    final top = topProducts(inv, range).take(5).toList();
    Widget line(
      String l,
      int v, {
      bool strong = false,
      bool neg = false,
      int indent = 0,
    }) => Padding(
      padding: EdgeInsets.fromLTRB(indent * 16.0, 4, 0, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l,
              style: TextStyle(
                fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
                color: strong ? context.c.ink : context.c.mute,
              ),
            ),
          ),
          Text(
            neg && v != 0 ? '(${m.tight(v)})' : m(v),
            style: TextStyle(
              fontWeight: strong ? FontWeight.w700 : FontWeight.w600,
              fontFeatures: moneyFeatures,
              color: strong && v < 0 ? context.c.expense : null,
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Periode sebelumnya',
              onPressed: () => setState(() => off--),
              icon: const Icon(PhB.caretLeft),
            ),
            Expanded(
              child: Text(
                '${bulanPanjang[range.start.month - 1]} ${range.start.year}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Periode berikutnya',
              onPressed: off >= 0 ? null : () => setState(() => off++),
              icon: const Icon(PhB.caretRight),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SectionCard(
          title: 'Laba rugi',
          child: Column(
            children: [
              line('Penjualan', pl.sales),
              line('Harga pokok penjualan (HPP)', pl.cogs, neg: true),
              const Divider(),
              line('Laba kotor', pl.grossProfit, strong: true),
              if (pl.otherIncome > 0) line('Pendapatan lain', pl.otherIncome),
              line('Biaya operasional', pl.expenses, neg: true),
              for (final e
                  in (pl.expenseByCategory.entries.toList()
                    ..sort((a, b) => b.value.compareTo(a.value))))
                line(
                  r.category(e.key)?.name ?? 'Tanpa kategori',
                  e.value,
                  indent: 1,
                ),
              const Divider(),
              line('Laba bersih', pl.netProfit, strong: true),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SectionCard(
          title: 'Arus kas',
          child: Column(
            children: [
              line('Uang masuk dari penjualan', cf.salesIn),
              if (cf.otherIn > 0) line('Pemasukan lain', cf.otherIn),
              line('Bayar pembelian stok', cf.purchasesOut, neg: true),
              line('Bayar biaya', cf.expensesOut, neg: true),
              line('Arus kas operasional', cf.operating, strong: true),
              const Divider(),
              line('Setoran modal', cf.capitalIn),
              line('Prive (ambil pribadi)', cf.drawings, neg: true),
              if (cf.loansIn > 0) line('Uang pinjaman masuk', cf.loansIn),
              if (cf.loansOut > 0)
                line('Uang pinjaman keluar', cf.loansOut, neg: true),
              const Divider(),
              line('Kenaikan kas bersih', cf.net, strong: true),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SectionCard(
          title: 'Neraca sederhana',
          subtitle: 'Posisi saat ini',
          child: Column(
            children: [
              line('Kas usaha', bs.cash),
              line('Piutang', bs.receivables),
              line('Persediaan (stok × HPP)', bs.inventory),
              if (bs.lent > 0) line('Uang yang dipinjamkan', bs.lent),
              line('Total aset', bs.assets, strong: true),
              const Divider(),
              line('Utang ke pemasok', bs.payables),
              if (bs.loans > 0) line('Sisa pinjaman', bs.loans),
              line('Modal bersih (modal − prive)', bs.capital),
              line('Laba ditahan (termasuk stok awal)', bs.retained),
              line(
                'Total kewajiban + ekuitas',
                bs.debts + bs.equity,
                strong: true,
              ),
            ],
          ),
        ),
        if (top.isNotEmpty) ...[
          const SizedBox(height: 14),
          SectionCard(
            title: 'Produk terlaris',
            child: Column(
              children: [
                for (final t in top)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(child: Text(t.$1)),
                        Text(
                          '${fmtQty(t.$2)} terjual  ',
                          style: TextStyle(color: context.c.mute),
                        ),
                        Text(
                          m(t.$3),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        SectionCard(
          title: 'PPh final UMKM $year',
          subtitle: '0,5% dari omzet bruto per bulan',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: individual,
                onChanged: (v) => setState(() => individual = v),
                title: const Text('Wajib pajak orang pribadi'),
                subtitle: Text(
                  merged
                      ? 'Omzet sampai Rp500 juta setahun bebas pajak, dihitung gabungan dari semua usahamu'
                      : 'Omzet sampai Rp500 juta setahun bebas pajak',
                ),
              ),
              for (final t in tax.where((t) => t.omzet > 0))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      SizedBox(width: 44, child: Text(bulan[t.month - 1])),
                      Expanded(
                        child: Text(
                          'omzet ${m.tight(t.omzet)}',
                          style: TextStyle(color: context.c.mute, fontSize: 13),
                        ),
                      ),
                      Text(
                        m(t.tax),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontFeatures: moneyFeatures,
                        ),
                      ),
                    ],
                  ),
                ),
              const Divider(),
              line(
                'Total pajak $year',
                tax.fold(0, (a, t) => a + t.tax),
                strong: true,
              ),
              const SizedBox(height: 6),
              Text(
                'Hitungan perkiraan berdasarkan PP 55/2022 dan PP 20/2026. Beberapa jasa profesi tidak termasuk tarif ini. Setor paling lambat tanggal 15 bulan berikutnya; cek aturan terbaru di pajak.go.id.',
                style: TextStyle(color: context.c.mute, fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
