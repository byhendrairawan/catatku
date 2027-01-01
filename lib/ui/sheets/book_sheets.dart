import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/icons.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/seed.dart';
import '../../data/txn_links.dart' show purgeForeign;
import '../widgets/guard.dart' show confirmIdentity;
import '../widgets/common.dart';
import '../widgets/money_card.dart' show moneyCardColors;
import 'form_parts.dart';
import 'shared_sheet.dart';

Future<void> openBooks(BuildContext c) =>
    showPanel(c, (_) => const BooksSheet());

class BooksSheet extends StatefulWidget {
  const BooksSheet({super.key});
  @override
  State<BooksSheet> createState() => _BooksSheetState();
}

class _BooksSheetState extends State<BooksSheet> {
  bool archived = false;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final list = r.books.where((b) => b.archived == archived).toList();
    final count = <String, int>{};
    for (final t in r.allTxns.followedBy(r.foreignTxns)) {
      count[t.bookId] = (count[t.bookId] ?? 0) + 1;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Buku'),
        panelBody([
          Align(
            alignment: Alignment.centerLeft,
            child: Segmented<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Aktif')),
                ButtonSegment(value: true, label: Text('Arsip')),
              ],
              selected: {archived},
              onSelectionChanged: (s) => setState(() => archived = s.first),
            ),
          ),
          const SizedBox(height: 12),
          if (list.isEmpty)
            Text('Kosong', style: TextStyle(color: context.c.mute)),
          LayoutBuilder(
            builder: (context, box) {
              final cols = isBigText(context) || box.maxWidth < 280
                  ? 1
                  : (box.maxWidth / 170).round().clamp(2, 4);
              final w = ((box.maxWidth - (cols - 1) * 16) / cols)
                  .floorToDouble();
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  for (final b in list)
                    SizedBox(
                      width: w,
                      child: _BookCover(b, count: count[b.id] ?? 0),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          SheetAction(
            label: 'Buku baru',
            onPressed: () => showPanel(context, (_) => const BookEditor()),
          ),
        ]),
      ],
    );
  }
}

/// Buku digambar sebagai buku sungguhan, dengan warna yang dipilih pemiliknya.
class _BookCover extends StatelessWidget {
  const _BookCover(this.b, {required this.count});
  final Book b;
  final int count;
  @override
  Widget build(BuildContext context) => Pressable(
    onTap: () => showPanel(context, (_) => BookEditor(existing: b)),
    child: Semantics(
      button: true,
      child: NotebookCover(
        colors: moneyCardColors(b.color, dark: context.c.dark),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Selebar rak, supaya sampulnya tidak menciut mengikuti judul.
            const SizedBox(width: double.infinity, height: 4),
            Glyph(b.icon, size: 32, color: Colors.white),
            const SizedBox(height: 24),
            Text(
              b.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
            Text(
              '$count catatan',
              style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 13),
            ),
          ],
        ),
      ),
    ),
  );
}

class BookEditor extends StatefulWidget {
  const BookEditor({super.key, this.existing});
  final Book? existing;
  @override
  State<BookEditor> createState() => _BookEditorState();
}

class _BookEditorState extends State<BookEditor> {
  late Book b = widget.existing == null
      ? Book(
          id: newId(),
          name: '',
          color: palette[context.repo.books.length % palette.length],
        )
      : Book.fromJson(widget.existing!.toJson());
  late final name = TextEditingController(text: b.name);
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(widget.existing == null ? 'Buku baru' : 'Ubah buku'),
        panelBody([
          TextField(
            controller: name,
            maxLength: 40,
            decoration: const InputDecoration(
              labelText: 'Nama buku',
              hintText: 'Contoh: Keluarga',
              counterText: '',
            ),
          ),
          if (widget.existing != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Arsipkan'),
              subtitle: const Text('Disembunyikan dari pilihan catat'),
              value: b.archived,
              onChanged: (v) => setState(() => b.archived = v),
            ),
          if (widget.existing != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Kunci buku ini'),
              subtitle: const Text(
                'Butuh PIN untuk dibuka; catatannya tidak tampil di Semua buku '
                'sebelum dibuka',
              ),
              value: b.locked,
              onChanged: (v) async {
                if (v && r.settings.pin.isEmpty) {
                  return toast(
                    context,
                    'Pasang PIN dulu di Pengaturan, lalu kunci bukunya.',
                  );
                }
                if (!v &&
                    !await confirmIdentity(
                      context,
                      'Buka kunci buku',
                      always: true,
                    )) {
                  return;
                }
                setState(() => b.locked = v);
              },
            ),
          if (widget.existing != null && !b.business)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Buku bersama'),
              subtitle: Text(
                r.live(widget.existing!).share == null
                    ? 'Dicatat berdua atau sekeluarga'
                    : 'Sedang dibagikan',
              ),
              trailing: Icon(PhB.caretRight, size: 16, color: context.c.mute),
              onTap: () => openSharedBook(context, widget.existing!),
            ),
          IconColorPicker(
            icons: bookIconKeys,
            icon: b.icon,
            color: b.color,
            onIcon: (v) => setState(() => b.icon = v),
            onColor: (v) => setState(() => b.color = v),
          ),
          saveRow(
            context,
            onSave: () async {
              if (name.text.trim().isEmpty) {
                return toast(context, 'Isi nama buku');
              }
              b.name = name.text.trim();
              if (b.archived && r.settings.selectedBookId == b.id) {
                r.settings.selectedBookId = null;
                await r.saveSettings();
              }
              // Status berbaginya bisa berubah selagi lembar ini terbuka.
              if (widget.existing case final e?) b.share = r.live(e).share;
              await r.upsert(b);
              if (context.mounted) Navigator.pop(context);
            },
            onDelete: widget.existing == null || r.books.length < 2
                ? null
                : () async {
                    if (r.live(widget.existing!).share != null) {
                      return toast(
                        context,
                        'Buku ini sedang dibagikan. Berhenti berbagi atau '
                        'keluar dulu.',
                      );
                    }
                    if (r.allTxns.any((t) => t.bookId == b.id)) {
                      return toast(
                        context,
                        'Buku masih berisi catatan. Arsipkan saja.',
                      );
                    }
                    if (r.recurring.any((x) => x.bookId == b.id)) {
                      return toast(
                        context,
                        'Buku dipakai tagihan berulang. Hapus tagihannya dulu.',
                      );
                    }
                    if (r.budgets.any((x) => x.bookId == b.id)) {
                      return toast(
                        context,
                        'Buku dipakai anggaran. Ubah atau hapus anggarannya dulu.',
                      );
                    }
                    if (r.invoicesOf(b.id).isNotEmpty ||
                        r.productsOf(b.id).isNotEmpty) {
                      return toast(
                        context,
                        'Buku masih berisi nota atau produk. Arsipkan saja.',
                      );
                    }
                    if (r.settings.selectedBookId == b.id) {
                      r.settings.selectedBookId = null;
                      await r.saveSettings();
                    }
                    // Catatan anggota lain dari buku yang pernah dibagikan
                    // hanya hidup di buku ini.
                    await purgeForeign(r, b.id);
                    await r.remove(widget.existing!);
                    if (context.mounted) Navigator.pop(context);
                  },
          ),
        ]),
      ],
    );
  }
}
