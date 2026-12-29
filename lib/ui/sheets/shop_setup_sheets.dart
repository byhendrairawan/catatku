import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/business_ops.dart';
import '../../data/models.dart';
import '../widgets/common.dart';
import 'form_parts.dart';
import 'input_parts.dart';

class BusinessSetup extends StatefulWidget {
  const BusinessSetup({super.key});
  @override
  State<BusinessSetup> createState() => _BusinessSetupState();
}

class _BusinessSetupState extends State<BusinessSetup> {
  String? bookId; // null = buat buku "Usaha" baru
  final name = TextEditingController();
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Mode usaha',
          subtitle: 'Pisahkan keuangan usaha dari keuangan pribadi',
        ),
        panelBody([
          Text(
            'Dapatkan nota penjualan yang bisa dikirim lewat WA, stok dan harga modal, piutang pelanggan, laba rugi, arus kas, neraca sederhana, dan hitungan PPh UMKM 0,5%.',
            style: TextStyle(color: context.c.mute),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            icon: const Icon(PhB.caretDown, size: 16),
            initialValue: bookId,
            decoration: const InputDecoration(labelText: 'Buku usaha'),
            items: [
              const DropdownMenuItem(
                value: null,
                child: Text('Buat buku baru "Usaha"'),
              ),
              for (final b in r.activeBooks)
                DropdownMenuItem(
                  value: b.id,
                  child: Text('Pakai buku ${b.name}'),
                ),
            ],
            onChanged: (v) => setState(() => bookId = v),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: name,
            decoration: const InputDecoration(
              labelText: 'Nama usaha (untuk nota)',
              hintText: 'Contoh: Warung Bu Sri',
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => once(context, () async {
              final nav = Navigator.of(context);
              final b = await enableBusiness(r, book: r.book(bookId));
              b.setShop(shopName: name.text);
              await r.upsert(b);
              nav.pop(true);
            }),
            icon: const Icon(PhB.check),
            label: const Text('Aktifkan'),
          ),
        ]),
      ],
    );
  }
}

class ShopEditor extends StatefulWidget {
  const ShopEditor({super.key, required this.book});
  final Book book;
  @override
  State<ShopEditor> createState() => _ShopEditorState();
}

class _ShopEditorState extends State<ShopEditor> {
  late final name = TextEditingController(text: widget.book.shopName);
  late final phone = TextEditingController(text: widget.book.shopPhone);
  late final address = TextEditingController(text: widget.book.shopAddress);
  late final note = TextEditingController(text: widget.book.invoiceNote);
  late int paper = widget.book.receiptWidth;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader('Profil usaha', subtitle: 'Tampil di nota'),
      panelBody([
        TextField(
          controller: name,
          decoration: const InputDecoration(labelText: 'Nama usaha'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'No. telepon / WA'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: address,
          decoration: const InputDecoration(labelText: 'Alamat'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: note,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Catatan kaki nota',
            hintText: 'Contoh: Transfer ke BCA 1234567890 a.n. Sri',
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Lebar kertas struk kasir',
          style: Theme.of(context).textTheme.labelMedium,
        ),
        const SizedBox(height: 8),
        Segmented<int>(
          segments: const [
            ButtonSegment(value: 58, label: Text('58 mm')),
            ButtonSegment(value: 80, label: Text('80 mm')),
          ],
          selected: {paper},
          onSelectionChanged: (s) => setState(() => paper = s.first),
        ),
        saveRow(
          context,
          onSave: () async {
            final r = context.repo;
            final nav = Navigator.of(context);
            final book = r.live(widget.book);
            book.setShop(
              shopName: name.text,
              phone: phone.text,
              address: address.text,
              note: note.text,
            );
            book.receiptWidth = paper;
            await r.upsert(book);
            nav.pop();
          },
          onDelete: () async {
            final r = context.repo;
            final nav = Navigator.of(context);
            await r.upsert(r.live<Book>(widget.book)..business = false);
            nav.pop();
            if (nav.canPop()) nav.pop();
          },
        ),
        Text(
          '"Hapus" di sini hanya mematikan mode usaha untuk buku ini; catatannya tetap ada.',
          style: TextStyle(color: context.c.mute, fontSize: 13),
        ),
      ]),
    ],
  );
}

Future<void> openEquity(
  BuildContext context,
  Book book, {
  required bool capital,
}) {
  final amount = TextEditingController();
  final memo = TextEditingController();
  String? acc = context.repo.mainAccount?.id;
  return showPanel(
    context,
    (ctx) => StatefulBuilder(
      builder: (ctx, set) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelHeader(
            capital ? 'Setor modal' : 'Ambil prive',
            subtitle: capital
                ? 'Uang pribadi yang dimasukkan ke usaha'
                : 'Uang usaha yang dipakai untuk keperluan pribadi',
          ),
          panelBody([
            moneyField(ctx, amount, 'Jumlah', autofocus: true),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              isExpanded: true,
              icon: const Icon(PhB.caretDown, size: 16),
              initialValue: acc,
              decoration: const InputDecoration(labelText: 'Dompet'),
              items: [
                for (final a in ctx.repo.accounts)
                  DropdownMenuItem(value: a.id, child: Text(a.name)),
              ],
              onChanged: (v) => acc = v,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: memo,
              decoration: const InputDecoration(labelText: 'Catatan'),
            ),
            const SizedBox(height: 6),
            Text(
              'Tidak dihitung sebagai pendapatan atau biaya di laba rugi.',
              style: TextStyle(color: ctx.c.mute, fontSize: 13),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => once(ctx, () async {
                final v = parseAmount(amount.text);
                if (v <= 0) return toast(ctx, 'Isi jumlah');
                final nav = Navigator.of(ctx);
                await recordEquity(
                  ctx.repo,
                  book,
                  capital: capital,
                  amount: v,
                  accountId: acc,
                  memo: memo.text.trim(),
                );
                nav.pop();
              }),
              child: const Text('Simpan'),
            ),
          ]),
        ],
      ),
    ),
  );
}
