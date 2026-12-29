import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/presets.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/seed.dart';
import '../../data/txn_links.dart' show purgeForeign;
import '../../domain/calc.dart';
import '../../domain/category_search.dart';
import '../../domain/invest.dart' show fmtUnits, parseUnits;
import '../../domain/pocket.dart';
import '../../domain/reconcile.dart' show keepChecked;
import '../widgets/common.dart';
import '../widgets/money_card.dart' show moneyCardColors;
import '../widgets/txn_list.dart';
import 'pocket_sheet.dart' show openPockets;
import 'reimburse_sheet.dart';
import 'shared_sheet.dart';
import 'auto_budget_sheet.dart';
import 'invest_sheets.dart' show decimalField;
import 'plans.dart' show ThousandsFormatter, fmtInput, moneyField;

// ---------------------------------------------------------------- pemilih ikon & warna
class IconColorPicker extends StatefulWidget {
  const IconColorPicker({
    super.key,
    required this.icons,
    required this.icon,
    required this.color,
    required this.onIcon,
    required this.onColor,
    this.groups,
  });
  final List<String> icons;

  /// Bila diisi, ikon ditampilkan satu kelompok saja, dengan pilihan kelompok
  /// dan kotak pencarian di atasnya.
  final Map<String, List<String>>? groups;
  final String icon;
  final int color;
  final ValueChanged<String> onIcon;
  final ValueChanged<int> onColor;

  @override
  State<IconColorPicker> createState() => _IconColorPickerState();
}

class _IconColorPickerState extends State<IconColorPicker> {
  String get icon => widget.icon;
  int get color => widget.color;

  /// Kelompok yang terbuka: awalnya tempat ikon yang sedang dipakai.
  late String? group = widget.groups?.entries
      .where((g) => g.value.contains(icon))
      .firstOrNull
      ?.key;
  String query = '';

  Widget _iconWrap(BuildContext context, List<String> keys) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final k in keys)
        Semantics(
          label: iconLabels[k] ?? k,
          selected: k == icon,
          button: true,
          child: InkWell(
            borderRadius: context.look.small,
            onTap: () => widget.onIcon(k),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: context.look.small,
                border: Border.all(
                  color: k == icon
                      ? toneOf(color, dark: context.c.dark)
                      : Colors.transparent,
                  width: 2,
                ),
              ),
              child: IconTile(
                icon: k,
                color: color,
                size: 40,
                filled: k == icon,
              ),
            ),
          ),
        ),
    ],
  );

  List<Widget> _grouped(
    BuildContext context,
    Map<String, List<String>> groups,
  ) {
    final searching = query.trim().isNotEmpty;
    final open = groups.containsKey(group) ? group! : groups.keys.first;
    final keys = searching
        ? searchIcons(query, context.repo.categories)
        : groups[open]!;
    return [
      TextField(
        decoration: const InputDecoration(
          prefixIcon: Icon(PhR.magnifyingGlass),
          hintText: 'Cari ikon… (mis. sate, burung, natal)',
        ),
        onChanged: (v) => setState(() => query = v),
      ),
      const SizedBox(height: 10),
      if (!searching) ...[
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final g in groups.keys)
              ChoiceChip(
                label: Text(g),
                selected: g == open,
                showCheckmark: false,
                onSelected: (_) => setState(() => group = g),
              ),
          ],
        ),
        const SizedBox(height: 10),
      ],
      if (keys.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
            'Tidak ada ikon yang cocok dengan "${query.trim()}"',
            style: TextStyle(color: context.c.mute),
          ),
        )
      else
        _iconWrap(context, keys),
    ];
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 12),
      Text('Ikon', style: Theme.of(context).textTheme.labelMedium),
      const SizedBox(height: 6),
      if (widget.groups case final groups?)
        ..._grouped(context, groups)
      else
        _iconWrap(context, widget.icons),
      const SizedBox(height: 12),
      Text('Warna', style: Theme.of(context).textTheme.labelMedium),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (i, c) in palette.indexed)
            Semantics(
              label: paletteNames[i],
              selected: c == color,
              button: true,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => widget.onColor(c),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: toneOf(c, dark: context.c.dark),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: c == color ? context.c.ink : Colors.transparent,
                      width: 3,
                    ),
                  ),
                  child: c == color
                      ? const Icon(PhB.check, size: 18, color: Colors.white)
                      : null,
                ),
              ),
            ),
        ],
      ),
    ],
  );
}

Widget panelBody(List<Widget> children) => Flexible(
  child: SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  ),
);

Widget saveRow(
  BuildContext c, {
  required FutureOr<void> Function() onSave,
  FutureOr<void> Function()? onDelete,
}) => Padding(
  padding: const EdgeInsets.only(top: 16),
  child: Row(
    children: [
      if (onDelete != null) ...[
        OutlinedButton.icon(
          onPressed: () => once(c, onDelete),
          icon: Icon(PhR.trash, color: c.c.expense),
          label: const Text('Hapus'),
        ),
        const SizedBox(width: 8),
      ],
      Expanded(
        child: FilledButton.icon(
          onPressed: () => once(c, onSave),
          icon: const Icon(PhB.check),
          label: const Text('Simpan'),
        ),
      ),
    ],
  ),
);

int parseAmount(String s) => int.tryParse(s.replaceAll(RegExp(r'\D'), '')) ?? 0;

// ---------------------------------------------------------------- buku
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

// ---------------------------------------------------------------- kategori
Future<void> openCategories(BuildContext c) =>
    showPanel(c, (_) => const CategoriesSheet());

class CategoriesSheet extends StatefulWidget {
  const CategoriesSheet({super.key});
  @override
  State<CategoriesSheet> createState() => _CategoriesSheetState();
}

class _CategoriesSheetState extends State<CategoriesSheet> {
  TxKind kind = TxKind.expense;
  final search = TextEditingController();
  String query = '';

  /// Kategori utama yang subkategorinya sedang dibuka.
  final open = <String>{};

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Widget _results(Repository r) {
    final hits = searchCategories(
      r.categoriesOf(kind),
      query,
      parentOf: (c) {
        final p = r.category(c.parentId);
        return p == null || p.deleted ? null : p;
      },
    );
    if (hits.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          'Tidak ada kategori yang cocok dengan "${query.trim()}"',
          textAlign: TextAlign.center,
          style: TextStyle(color: context.c.mute),
        ),
      );
    }
    return Column(
      children: [
        for (final c in hits)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: IconTile(icon: c.icon, color: c.color, size: 36),
            title: Text(
              c.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(r.category(c.parentId)?.name ?? 'Kategori utama'),
            onTap: () => showPanel(
              context,
              (_) => CategoryEditor(existing: c, kind: kind),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final cats = r.rootsOf(kind);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Kategori'),
        panelBody([
          Align(
            alignment: Alignment.centerLeft,
            child: Segmented<TxKind>(
              segments: const [
                ButtonSegment(
                  value: TxKind.expense,
                  label: Text('Pengeluaran'),
                ),
                ButtonSegment(value: TxKind.income, label: Text('Pemasukan')),
              ],
              selected: {kind},
              onSelectionChanged: (s) => setState(() => kind = s.first),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: search,
            onChanged: (v) => setState(() => query = v),
            decoration: InputDecoration(
              hintText: 'Cari kategori atau subkategori…',
              isDense: true,
              prefixIcon: const Icon(PhR.magnifyingGlass, size: 18),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Bersihkan',
                      icon: const Icon(PhB.x, size: 16),
                      onPressed: () => setState(() {
                        query = '';
                        search.clear();
                      }),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          if (query.trim().isNotEmpty)
            _results(r)
          else
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: true,
              onReorderItem: (a, b) {
                final l = [...cats];
                l.insert(b, l.removeAt(a));
                for (var i = 0; i < l.length; i++) {
                  l[i].sort = i;
                }
                context.repo.upsertAll(l);
              },
              children: [
                for (final c in cats)
                  Column(
                    key: ValueKey(c.id),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: IconTile(icon: c.icon, color: c.color),
                        title: Text(
                          c.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: r.childrenOf(c.id).isEmpty
                            ? null
                            : Text('${r.childrenOf(c.id).length} subkategori'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Tambah subkategori',
                              icon: const Icon(PhB.plus, size: 18),
                              onPressed: () => showPanel(
                                context,
                                (_) =>
                                    CategoryEditor(kind: kind, parentId: c.id),
                              ),
                            ),
                            if (r.childrenOf(c.id).isNotEmpty)
                              IconButton(
                                tooltip: open.contains(c.id)
                                    ? 'Tutup subkategori'
                                    : 'Lihat subkategori',
                                icon: FoldCaret(
                                  PhB.caretDown,
                                  open: open.contains(c.id),
                                  size: 18,
                                ),
                                onPressed: () => setState(
                                  () => open.contains(c.id)
                                      ? open.remove(c.id)
                                      : open.add(c.id),
                                ),
                              ),
                            // Tempat pegangan geser yang hanya digambar di komputer.
                            if (switch (Theme.of(context).platform) {
                              TargetPlatform.linux ||
                              TargetPlatform.macOS ||
                              TargetPlatform.windows => true,
                              _ => false,
                            })
                              const SizedBox(width: 28),
                          ],
                        ),
                        onTap: () => showPanel(
                          context,
                          (_) => CategoryEditor(existing: c, kind: kind),
                        ),
                      ),
                      Reveal(
                        open: open.contains(c.id),
                        child: Column(
                          children: [
                            for (final sc in r.childrenOf(c.id))
                              ListTile(
                                dense: true,
                                contentPadding: const EdgeInsets.only(left: 36),
                                leading: IconTile(
                                  icon: sc.icon,
                                  color: sc.color,
                                  size: 30,
                                ),
                                title: Text(sc.name),
                                onTap: () => showPanel(
                                  context,
                                  (_) =>
                                      CategoryEditor(existing: sc, kind: kind),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          const SizedBox(height: 12),
          SheetAction(
            label: 'Kategori baru',
            onPressed: () =>
                showPanel(context, (_) => CategoryEditor(kind: kind)),
          ),
        ]),
      ],
    );
  }
}

class CategoryEditor extends StatefulWidget {
  const CategoryEditor({
    super.key,
    this.existing,
    required this.kind,
    this.parentId,
    this.initialName,
  });
  final Category? existing;
  final TxKind kind;
  final String? parentId;

  /// Nama awal untuk kategori baru (mis. dari kotak pencarian).
  final String? initialName;
  @override
  State<CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends State<CategoryEditor> {
  late Category c = widget.existing == null
      ? Category(
          id: newId(),
          name: widget.initialName ?? '',
          kind: widget.kind,
          color: context.repo.category(widget.parentId)?.color ?? palette[0],
          sort: context.repo.categories.length,
        )
      : Category.fromJson(widget.existing!.toJson());
  late String? parent = widget.existing?.parentId ?? widget.parentId;
  late final name = TextEditingController(text: c.name);
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          widget.existing == null ? 'Kategori baru' : 'Ubah kategori',
        ),
        panelBody([
          TextField(
            controller: name,
            maxLength: 30,
            decoration: const InputDecoration(
              labelText: 'Nama kategori',
              counterText: '',
            ),
          ),
          if (r.childrenOf(c.id).isEmpty) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              icon: const Icon(PhB.caretDown, size: 16),
              initialValue: r.rootsOf(c.kind).any((x) => x.id == parent)
                  ? parent
                  : null,
              decoration: const InputDecoration(
                labelText: 'Induk (opsional)',
                helperText: 'Pilih induk untuk menjadikannya subkategori',
              ),
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text('— Kategori utama —'),
                ),
                for (final p in r.rootsOf(c.kind).where((x) => x.id != c.id))
                  DropdownMenuItem(value: p.id, child: Text(p.name)),
              ],
              onChanged: (v) => setState(() => parent = v),
            ),
            const SizedBox(height: 6),
          ],
          IconColorPicker(
            icons: categoryIconKeys,
            groups: categoryIconGroups,
            icon: c.icon,
            color: c.color,
            onIcon: (v) => setState(() => c.icon = v),
            onColor: (v) => setState(() => c.color = v),
          ),
          saveRow(
            context,
            onSave: () async {
              if (name.text.trim().isEmpty) {
                return toast(context, 'Isi nama kategori');
              }
              c.name = name.text.trim();
              c.parentId = parent;
              await r.upsert(c);
              if (context.mounted) Navigator.pop(context, c);
            },
            onDelete: widget.existing == null
                ? null
                : () async {
                    final n = r.allTxns
                        .where(
                          (t) =>
                              t.categoryId == c.id ||
                              t.splits.any((s) => s.categoryId == c.id),
                        )
                        .length;
                    if (r.recurring.any((x) => x.categoryId == c.id)) {
                      return toast(
                        context,
                        'Dipakai tagihan berulang. Ubah atau hapus tagihannya dulu.',
                      );
                    }
                    final budget = r.budgets
                        .where((b) => b.items.any((i) => i.categoryId == c.id))
                        .firstOrNull;
                    if (budget != null) {
                      return toast(
                        context,
                        'Dipakai anggaran "${budget.name}". Ubah anggarannya dulu.',
                      );
                    }
                    if (r.childrenOf(c.id).isNotEmpty) {
                      return toast(
                        context,
                        'Hapus atau pindahkan subkategorinya dulu',
                      );
                    }
                    if (n > 0) {
                      return toast(
                        context,
                        'Dipakai $n catatan, tidak bisa dihapus',
                      );
                    }
                    await r.remove(widget.existing!);
                    if (context.mounted) Navigator.pop(context);
                  },
          ),
        ]),
      ],
    );
  }
}

// ---------------------------------------------------------------- akun
class AccountEditor extends StatefulWidget {
  const AccountEditor({super.key, this.existing, this.kind = 'bank'});
  final Account? existing;

  /// Jenis awal untuk dompet baru.
  final String kind;
  @override
  State<AccountEditor> createState() => _AccountEditorState();
}

class _AccountEditorState extends State<AccountEditor> {
  late Account a = widget.existing == null
      ? (Account(
          id: newId(),
          name: '',
          icon: kindOf(widget.kind).icon,
          color: palette[3],
          sort: context.repo.accounts.length,
        )..kind = widget.kind)
      : Account.fromJson(widget.existing!.toJson());
  late final name = TextEditingController(text: a.name);
  late final init = TextEditingController(
    text: a.initialBalance == 0 ? '' : fmtInput(a.initialBalance.abs()),
  );
  late final limit = TextEditingController(
    text: a.creditLimit == 0 ? '' : fmtInput(a.creditLimit),
  );

  late final number = TextEditingController(text: groupNumber(a.number));

  late final buyFee = TextEditingController(text: _percent(a.buyFee));
  late final sellFee = TextEditingController(text: _percent(a.sellFee));
  static String _percent(double v) => v <= 0 ? '' : fmtUnits(v, digits: 3);

  late bool main = a.main;

  @override
  void dispose() {
    for (final c in [name, init, limit, number, buyFee, sellFee]) {
      c.dispose();
    }
    super.dispose();
  }

  void _setKind(String k) {
    final kind = kindOf(k);
    setState(() {
      final iconWasKind = accountKinds.any((x) => x.icon == a.icon);
      a.kind = k;
      a.type = kind.liability ? AccountType.liability : AccountType.asset;
      // Pindah ke kartu kredit: nomor lengkap tidak ikut terbawa.
      final max = numberFieldOf(k)?.max;
      final typed = cleanNumber(number.text);
      if (max != null && typed.length > max) {
        number.text = typed.substring(typed.length - max);
      }
      if (iconWasKind || widget.existing == null) a.icon = kind.icon;
    });
  }

  Widget _dayField(String label, int value, ValueChanged<int> on) =>
      DropdownButtonFormField<int>(
        isExpanded: true,
        icon: const Icon(PhB.caretDown, size: 16),
        initialValue: value,
        decoration: InputDecoration(labelText: label),
        items: [
          const DropdownMenuItem(value: 0, child: Text('Tidak diatur')),
          for (var d = 1; d <= 31; d++)
            DropdownMenuItem(value: d, child: Text('Tanggal $d')),
        ],
        onChanged: (v) => setState(() => on(v ?? 0)),
      );

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final kind = kindOf(a.kind);
    final presets = accountPresets.where((p) => p.$2 == a.kind).toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(widget.existing == null ? 'Dompet baru' : 'Ubah dompet'),
        panelBody([
          Text(
            'Jenis',
            style: TextStyle(
              color: context.c.mute,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in accountKinds)
                ChoiceChip(
                  avatar: Glyph(
                    k.icon,
                    size: 16,
                    color: a.kind == k.key ? context.c.brand : context.c.mute,
                  ),
                  label: Text(k.label),
                  selected: a.kind == k.key,
                  showCheckmark: false,
                  onSelected: (_) => _setKind(k.key),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: name,
            maxLength: 30,
            decoration: InputDecoration(
              labelText: 'Nama dompet',
              hintText: presets.isEmpty
                  ? 'Contoh: Dompet harian'
                  : 'Contoh: ${presets.first.$1}',
              counterText: '',
            ),
          ),
          if (presets.isNotEmpty && widget.existing == null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in presets)
                  ActionChip(
                    avatar: AccountBadge(
                      Account(id: '', name: p.$1, color: p.$3, icon: kind.icon),
                      size: 22,
                    ),
                    label: Text(p.$1),
                    onPressed: () => setState(() {
                      name.text = p.$1;
                      a.color = p.$3;
                    }),
                  ),
              ],
            ),
          ],
          if (numberFieldOf(a.kind) case final f?) ...[
            const SizedBox(height: 12),
            TextField(
              controller: number,
              // Nomor akun investasi atau dompet lain bisa berhuruf.
              keyboardType: a.kind == 'investment' || a.kind == 'other'
                  ? TextInputType.text
                  : TextInputType.phone,
              autocorrect: false,
              enableSuggestions: false,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9A-Za-z+ .-]')),
                LengthLimitingTextInputFormatter(f.max),
              ],
              decoration: InputDecoration(
                labelText: '${f.label} (boleh kosong)',
                hintText: f.hint,
                suffixIcon: ListenableBuilder(
                  listenable: number,
                  builder: (context, _) => cleanNumber(number.text).length < 5
                      ? const SizedBox.shrink()
                      : IconButton(
                          tooltip: 'Salin nomor',
                          icon: const Icon(PhR.copy, size: 20),
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: cleanNumber(number.text)),
                            );
                            if (context.mounted) {
                              toast(context, 'Nomor disalin');
                            }
                          },
                        ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          moneyField(
            context,
            init,
            kind.liability ? 'Tagihan/utang saat ini' : 'Saldo awal',
            helper: a.kind == 'investment'
                ? 'Isi uang yang belum dibelikan saja. Nilai asetnya dihitung di Investasi.'
                : null,
          ),
          if (a.kind == 'investment') ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: decimalField(buyFee, 'Biaya beli', suffix: '%'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: decimalField(sellFee, 'Biaya jual', suffix: '%'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Boleh kosong. Dipakai untuk mengisi biaya otomatis saat jual beli. Lihat angkanya di aplikasi investasimu.',
              style: TextStyle(color: context.c.mute, fontSize: 13),
            ),
          ],
          if (kind.liability) ...[
            const SizedBox(height: 10),
            moneyField(context, limit, 'Limit kredit'),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _dayField(
                    'Cetak tagihan',
                    a.statementDay,
                    (v) => a.statementDay = v,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _dayField(
                    'Jatuh tempo',
                    a.dueDay,
                    (v) => a.dueDay = v,
                  ),
                ),
              ],
            ),
          ],
          if (widget.existing != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Saldo sekarang: ${m.tight(r.balanceOf(widget.existing!))}',
                style: TextStyle(color: context.c.mute),
              ),
            ),
          if (widget.existing case final old? when canSplit(a))
            LinkRow(
              child: LinkButton(
                pocketsOf(r.live(old)).isEmpty
                    ? 'Bagi saldo ke kantong'
                    : '${pocketsOf(r.live(old)).length} kantong',
                icon: PhR.arrowsSplit,
                onPressed: () => openPockets(context, old),
              ),
            ),
          if (r.accounts.length > 1 || widget.existing == null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Dompet utama'),
              subtitle: const Text('Dipilih lebih dulu saat mencatat'),
              value: main,
              onChanged: (v) => setState(() => main = v),
            ),
          IconColorPicker(
            icons: accountIconKeys,
            icon: a.icon,
            color: a.color,
            onIcon: (v) => setState(() => a.icon = v),
            onColor: (v) => setState(() => a.color = v),
          ),
          saveRow(
            context,
            onSave: () async {
              if (name.text.trim().isEmpty) {
                return toast(context, 'Isi nama dompet');
              }
              final v = parseAmount(init.text);
              final old = widget.existing;
              // Kolomnya tanpa tanda. Bila angkanya tidak diubah, tandanya
              // tetap (dompet minus, kartu kredit lebih bayar).
              final bal =
                  old != null &&
                      old.type == a.type &&
                      old.initialBalance.abs() == v
                  ? old.initialBalance
                  : a.type == AccountType.liability
                  ? -v
                  : v;
              if (widget.existing == null ||
                  bal != widget.existing!.initialBalance) {
                // Saldo diisi sendiri: jangan ikut dinolkan saat hapus contoh.
                a.extra.remove('sample_balance');
                if (bal != 0) a.extra['own_balance'] = true;
              }
              a
                ..name = name.text.trim()
                ..number = numberFieldOf(a.kind) == null ? '' : number.text
                ..initialBalance = bal
                ..creditLimit = kind.liability ? parseAmount(limit.text) : 0;
              final invests = a.kind == 'investment';
              a
                ..buyFee = invests ? (parseUnits(buyFee.text) ?? 0) : 0
                ..sellFee = invests ? (parseUnits(sellFee.text) ?? 0) : 0;
              if (a.buyFee > 100 || a.sellFee > 100) {
                return toast(context, 'Biaya paling banyak 100%');
              }
              a.main = main;
              // Kantong diatur di lembarnya sendiri, yang bisa dibuka dari sini.
              if (old != null) {
                a.pockets = r.live(old).pockets;
                keepChecked(r.live(old), a);
              }
              await r.upsert(a);
              // Hanya satu dompet utama.
              if (main) await r.setMainAccount(a.id);
              if (context.mounted) Navigator.pop(context);
            },
            onDelete: widget.existing == null
                ? null
                : () async {
                    if (r.allTxns.any(
                          (t) => t.accountId == a.id || t.toAccountId == a.id,
                        ) ||
                        r.recurring.any(
                          (x) => x.accountId == a.id || x.toAccountId == a.id,
                        )) {
                      return toast(
                        context,
                        'Dompet dipakai catatan atau tagihan berulang, tidak bisa dihapus',
                      );
                    }
                    if (r.investments.any((i) => i.accountId == a.id)) {
                      return toast(
                        context,
                        'Masih ada aset investasi yang disimpan di dompet ini',
                      );
                    }
                    await r.remove(widget.existing!);
                    if (context.mounted) Navigator.pop(context);
                  },
          ),
        ]),
      ],
    );
  }
}

// ---------------------------------------------------------------- anggaran
const cycleLabel = {
  Cycle.day: 'Harian',
  Cycle.week: 'Mingguan',
  Cycle.month: 'Bulanan',
  Cycle.year: 'Tahunan',
  Cycle.custom: 'Kustom',
};

class BudgetList extends StatelessWidget {
  const BudgetList({super.key, this.compact = false, this.card = false});
  final bool compact;

  /// Di dalam kartu tab: keadaan kosongnya cukup satu baris.
  final bool card;

  /// Nama dan nominal bersebelahan; bertumpuk bila huruf besar.
  static Widget _pair(BuildContext context, Widget name, Widget amount) =>
      isBigText(context)
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [name, amount],
        )
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: name),
            const SizedBox(width: 12),
            amount,
          ],
        );

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    if (r.budgets.isEmpty) {
      if (card || compact) {
        const line = EmptyLine(
          icon: 'target',
          text: 'Tetapkan batas belanja supaya uang tidak habis di awal bulan',
        );
        return compact
            ? line
            : const Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [line, BudgetIdeasLink()],
              );
      }
      return const EmptyState(
        icon: 'target',
        title: 'Belum ada anggaran',
        subtitle: 'Tetapkan batas belanja harian, mingguan, atau bulanan',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, b) in r.budgets.indexed)
          Builder(
            builder: (context) {
              final u = r.usageOf(b, DateTime.now());
              final p = u.ratio(b.limit);
              final col = p >= 1
                  ? context.c.expense
                  // Hijau tetap, bukan warna tab: di Rencana warna tab merah
                  // dan terbaca seperti lewat batas.
                  : (p >= .8 ? context.c.gold : context.c.income);
              final left = u.cap(b.limit) - u.spent;
              return InkWell(
                borderRadius: context.look.small,
                onTap: () =>
                    showPanel(context, (_) => BudgetEditor(existing: b)),
                child: Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 10, bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _pair(
                        context,
                        Text(
                          b.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          left >= 0
                              ? '${m.tight(left)} tersisa'
                              : '${m.tight(-left)} lewat',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: left >= 0
                                ? context.c.ink
                                : context.c.expense,
                            fontFeatures: moneyFeatures,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        children: [
                          Text(
                            '${cycleLabel[b.cycle]} · ${fshort(u.range.start)} – ${fshort(u.range.end)}',
                            style: TextStyle(
                              fontSize: 13,
                              color: context.c.mute,
                            ),
                          ),
                          Text(
                            u.shift != 0
                                ? '${m.tight(u.spent)} dari ${m.tight(u.cap(b.limit))} (${m.short(u.shift.abs())} ${u.shift > 0 ? 'digeser ke sini' : 'digeser keluar'})'
                                : u.carry > 0
                                ? '${m.tight(u.spent)} dari ${m.tight(u.cap(b.limit))} (+${m.short(u.carry)} bergulir)'
                                : '${m.tight(u.spent)} dari ${m.tight(b.limit)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: context.c.mute,
                              fontFeatures: moneyFeatures,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ProgressBar(value: p, color: col),
                      if (!compact && b.items.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Wrap(
                            spacing: 14,
                            runSpacing: 8,
                            children: [
                              for (final it in b.items)
                                if (r.category(it.categoryId) case final c?)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconTile(
                                        icon: c.icon,
                                        color: c.color,
                                        size: 30,
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              c.name,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 13,
                                              ),
                                            ),
                                            Text(
                                              '${m.short(u.items[it.categoryId] ?? 0)} / ${m.short(b.items.length == 1 ? u.cap(b.limit) : it.limit)}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: context.c.mute,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        if (!compact) const ShiftHint(),
      ],
    );
  }
}

Future<void> openBudgets(BuildContext c) => showPanel(
  c,
  (ctx) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader('Anggaran'),
      panelBody([
        const BudgetList(),
        const SizedBox(height: 8),
        const BudgetIdeasLink(),
        const SizedBox(height: 8),
        SheetAction(
          label: 'Anggaran baru',
          onPressed: () => showPanel(ctx, (_) => const BudgetEditor()),
        ),
      ]),
    ],
  ),
);

class BudgetEditor extends StatefulWidget {
  const BudgetEditor({super.key, this.existing});
  final Budget? existing;
  @override
  State<BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<BudgetEditor> {
  late Budget b = widget.existing == null
      ? Budget(id: newId(), name: '', limit: 0)
      : Budget.fromJson(widget.existing!.toJson());
  late final name = TextEditingController(text: b.name);
  late final limit = TextEditingController(text: fmtInput(b.limit));
  late final Map<String, TextEditingController> itemLimits = {
    for (final it in b.items)
      it.categoryId: TextEditingController(text: fmtInput(it.limit)),
  };

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final now = DateTime.now();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          widget.existing == null ? 'Anggaran baru' : 'Ubah anggaran',
        ),
        panelBody([
          TextField(
            controller: name,
            maxLength: 40,
            decoration: const InputDecoration(
              labelText: 'Nama',
              hintText: 'Contoh: Makan bulanan',
              counterText: '',
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<Cycle>(
                  isExpanded: true,
                  icon: const Icon(PhB.caretDown, size: 16),
                  initialValue: b.cycle,
                  decoration: const InputDecoration(labelText: 'Siklus'),
                  items: [
                    for (final c in Cycle.values)
                      DropdownMenuItem(value: c, child: Text(cycleLabel[c]!)),
                  ],
                  onChanged: (v) => setState(() {
                    b.cycle = v!;
                    if (v == Cycle.custom) {
                      b.startDate ??= DateTime(now.year, now.month, now.day);
                      b.endDate ??= DateTime(now.year, now.month, now.day + 30);
                    }
                  }),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: limit,
                  keyboardType: TextInputType.number,
                  inputFormatters: [ThousandsFormatter()],
                  decoration: const InputDecoration(labelText: 'Batas total'),
                ),
              ),
            ],
          ),
          if (b.cycle == Cycle.custom)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                children: [
                  ActionChip(
                    label: Text('Mulai ${fdate(b.startDate!)}'),
                    onPressed: () async {
                      final p = await showDatePicker(
                        context: context,
                        initialDate: b.startDate!,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (p != null) setState(() => b.startDate = p);
                    },
                  ),
                  ActionChip(
                    label: Text('Selesai ${fdate(b.endDate!)}'),
                    onPressed: () async {
                      final p = await showDatePicker(
                        context: context,
                        initialDate: b.endDate!,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (p != null) setState(() => b.endDate = p);
                    },
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Text(
            'Kategori (kosong = semua pengeluaran) dan batas per kategori',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: context.c.mute,
              fontSize: 13,
            ),
          ),
          for (final c in r.treeOf(TxKind.expense))
            Padding(
              padding: EdgeInsets.only(
                top: 3,
                bottom: 3,
                left: c.parentId == null ? 0 : 28,
              ),
              child: Row(
                children: [
                  Checkbox(
                    value: itemLimits.containsKey(c.id),
                    onChanged: (v) => setState(
                      () => v!
                          ? itemLimits[c.id] = TextEditingController()
                          : itemLimits.remove(c.id),
                    ),
                  ),
                  IconTile(icon: c.icon, color: c.color, size: 34),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      c.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (itemLimits.containsKey(c.id))
                    SizedBox(
                      width: 120,
                      child: TextField(
                        controller: itemLimits[c.id],
                        keyboardType: TextInputType.number,
                        inputFormatters: [ThousandsFormatter()],
                        decoration: const InputDecoration(
                          hintText: 'Batas',
                          isDense: true,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (b.cycle != Cycle.custom)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Anggaran bergulir'),
              subtitle: const Text(
                'Sisa periode lalu ditambahkan ke periode ini',
              ),
              value: b.rollover,
              onChanged: (v) => setState(() => b.rollover = v),
            ),
          saveRow(
            context,
            onSave: () async {
              b
                ..name = name.text.trim()
                ..limit = parseAmount(limit.text)
                ..items = [
                  for (final e in itemLimits.entries)
                    BudgetItem(e.key, parseAmount(e.value.text)),
                ];
              if (b.name.isEmpty || b.limit <= 0) {
                return toast(context, 'Isi nama dan batas total');
              }
              if (b.cycle == Cycle.custom &&
                  b.endDate!.isBefore(b.startDate!)) {
                return toast(context, 'Tanggal selesai harus setelah mulai');
              }
              if (b.cycle != Cycle.custom) b.startDate = b.endDate = null;
              await r.upsert(b);
              if (context.mounted) Navigator.pop(context);
            },
            onDelete: widget.existing == null
                ? null
                : () async {
                    await r.remove(widget.existing!);
                    if (context.mounted) Navigator.pop(context);
                  },
          ),
        ]),
      ],
    );
  }
}

// ---------------------------------------------------------------- berulang
const freqLabel = {
  Frequency.day: 'Setiap hari',
  Frequency.week: 'Setiap minggu',
  Frequency.month: 'Setiap bulan',
  Frequency.year: 'Setiap tahun',
};
const _unit = {
  Frequency.day: 'hari',
  Frequency.week: 'minggu',
  Frequency.month: 'bulan',
  Frequency.year: 'tahun',
};

/// Mis. "Setiap bulan" atau "Setiap 6 bulan".
String freqText(RecurringRule r) => r.every <= 1
    ? freqLabel[r.frequency]!
    : 'Setiap ${r.every} ${_unit[r.frequency]}';

/// Jadwal satu aturan dalam satu baris.
String ruleSchedule(RecurringRule r) => r.paused
    ? '${freqText(r)} · dijeda'
    : r.ended
    ? '${freqText(r)} · selesai ${fdate(r.until!)}'
    : '${freqText(r)} · ${fshort(r.nextDate)}, ${dueLabel(r.nextDate)}'
          '${r.until == null ? '' : ' · sampai ${fdate(r.until!)}'}'
          '${r.ask ? ' · jumlahnya ditanya' : ''}';

/// Yang masih berjalan dulu, lalu yang dijeda atau sudah selesai.
List<RecurringRule> sortedRules(Iterable<RecurringRule> l) => [
  ...l.where((x) => x.active),
  ...l.where((x) => !x.active),
];

class RecurringEditor extends StatefulWidget {
  const RecurringEditor({super.key, this.existing, this.kind = TxKind.expense});
  final RecurringRule? existing;

  /// Jenis awal untuk aturan baru.
  final TxKind kind;
  @override
  State<RecurringEditor> createState() => _RecurringEditorState();
}

class _RecurringEditorState extends State<RecurringEditor> {
  late RecurringRule x = widget.existing != null
      ? RecurringRule.fromJson(widget.existing!.toJson())
      : RecurringRule(
          id: newId(),
          bookId: context.repo.defaultBookId,
          kind: widget.kind,
          amount: 0,
          categoryId: context.repo.rootsOf(widget.kind).firstOrNull?.id,
          accountId: context.repo.mainAccount?.id,
          nextDate: () {
            final n = DateTime.now();
            return DateTime(n.year, n.month, n.day + 1);
          }(),
        );
  late final amount = TextEditingController(text: fmtInput(x.amount));
  late final memo = TextEditingController(text: x.memo);

  /// Tanggal awal yang sudah lewat: catat semuanya, atau mulai dari jadwal
  /// berikutnya? Tanpa bertanya, tanggal yang salah pilih bisa membuat ratusan
  /// catatan sekaligus. False bila batal.
  Future<bool> _confirmPast() async {
    final now = DateTime.now();
    final past = dueRecurring(RecurringRule.fromJson(x.toJson()), now);
    if (past.length < 2) return true;
    final more = past.length >= 400 ? 'Lebih dari ' : '';
    final all = await showPop<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Catat yang sudah lewat?'),
        content: Text(
          '$more${past.length} catatan dari ${fdate(past.first.occurredAt)} '
          'sampai ${fdate(past.last.occurredAt)} akan dibuat dan mengubah '
          'saldo dompet.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Catat semua'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Mulai berikutnya'),
          ),
        ],
      ),
    );
    if (all == false) skipMissed(x, now);
    return all != null;
  }

  late final every = TextEditingController(text: '${x.every}');
  bool get move => x.kind == TxKind.transfer;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          widget.existing == null ? 'Aturan berulang baru' : 'Ubah aturan',
        ),
        panelBody([
          Segmented<TxKind>(
            segments: const [
              ButtonSegment(value: TxKind.expense, label: Text('Pengeluaran')),
              ButtonSegment(value: TxKind.income, label: Text('Pemasukan')),
              ButtonSegment(value: TxKind.transfer, label: Text('Transfer')),
            ],
            selected: {x.kind},
            onSelectionChanged: (s) => setState(() {
              x.kind = s.first;
              x.categoryId = r.rootsOf(x.kind).firstOrNull?.id;
              x.toAccountId = move
                  ? r.accounts.where((a) => a.id != x.accountId).firstOrNull?.id
                  : null;
              if (move) x.ask = false;
            }),
          ),
          const SizedBox(height: 10),
          moneyField(context, amount, x.ask ? 'Perkiraan jumlah' : 'Jumlah'),
          const SizedBox(height: 10),
          if (!move)
            DropdownButtonFormField<String>(
              isExpanded: true,
              icon: const Icon(PhB.caretDown, size: 16),
              key: ValueKey(x.kind),
              // Bisa sudah dihapus di perangkat lain.
              initialValue: r.treeOf(x.kind).any((c) => c.id == x.categoryId)
                  ? x.categoryId
                  : null,
              decoration: const InputDecoration(labelText: 'Kategori'),
              items: [
                for (final c in r.treeOf(x.kind))
                  DropdownMenuItem(
                    value: c.id,
                    child: Text(c.parentId == null ? c.name : '    ${c.name}'),
                  ),
              ],
              onChanged: (v) => x.categoryId = v,
            ),
          if (!move) const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            isExpanded: true,
            icon: const Icon(PhB.caretDown, size: 16),
            initialValue: r.accounts.any((a) => a.id == x.accountId)
                ? x.accountId
                : null,
            decoration: InputDecoration(
              labelText: move ? 'Dari dompet' : 'Dompet',
            ),
            items: [
              for (final a in r.accounts)
                DropdownMenuItem(value: a.id, child: Text(a.name)),
            ],
            onChanged: (v) => x.accountId = v,
          ),
          if (move) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              isExpanded: true,
              icon: const Icon(PhB.caretDown, size: 16),
              initialValue: r.accounts.any((a) => a.id == x.toAccountId)
                  ? x.toAccountId
                  : null,
              decoration: const InputDecoration(labelText: 'Ke dompet'),
              items: [
                for (final a in r.accounts)
                  DropdownMenuItem(value: a.id, child: Text(a.name)),
              ],
              onChanged: (v) => x.toAccountId = v,
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              SizedBox(
                width: 96,
                child: TextField(
                  controller: every,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Setiap'),
                  onChanged: (v) =>
                      setState(() => x.every = parseAmount(v).clamp(1, 60)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<Frequency>(
                  isExpanded: true,
                  icon: const Icon(PhB.caretDown, size: 16),
                  initialValue: x.frequency,
                  decoration: const InputDecoration(labelText: 'Satuan'),
                  items: [
                    for (final f in Frequency.values)
                      DropdownMenuItem(value: f, child: Text(_unit[f]!)),
                  ],
                  onChanged: (v) => setState(() => x.frequency = v!),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (n, f, l) in [
                (1, Frequency.month, 'Bulanan'),
                (3, Frequency.month, '3 bulan'),
                (6, Frequency.month, 'Semester'),
                (1, Frequency.year, 'Tahunan'),
                (5, Frequency.year, '5 tahun'),
              ])
                ChoiceChip(
                  label: Text(l),
                  selected: x.every == n && x.frequency == f,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() {
                    x.frequency = f;
                    x.every = n;
                    every.text = '$n';
                  }),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            freqText(x),
            style: TextStyle(fontSize: 13, color: context.c.mute),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                avatar: const Icon(PhR.calendarBlank, size: 18),
                label: Text('Mulai / berikutnya: ${fdate(x.nextDate)}'),
                onPressed: () async {
                  final p = await showDatePicker(
                    context: context,
                    initialDate: x.nextDate,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (p != null) {
                    setState(() {
                      x.nextDate = p;
                      x.anchorDay = p.day;
                    });
                  }
                },
              ),
              InputChip(
                avatar: const Icon(PhR.calendarBlank, size: 18),
                label: Text(
                  x.until == null
                      ? 'Sampai: tanpa batas'
                      : 'Sampai: ${fdate(x.until!)}',
                ),
                onPressed: () async {
                  final p = await showDatePicker(
                    context: context,
                    initialDate: x.until ?? x.nextDate,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (p != null) setState(() => x.until = p);
                },
                onDeleted: x.until == null
                    ? null
                    : () => setState(() => x.until = null),
                deleteIcon: const Icon(PhB.x, size: 14),
                deleteButtonTooltipMessage: 'Hapus batas tanggal',
              ),
            ],
          ),
          if (!move)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tanya jumlahnya dulu'),
              subtitle: const Text(
                'Untuk yang berubah tiap bulan, seperti listrik dan air',
              ),
              value: x.ask,
              onChanged: (v) => setState(() => x.ask = v),
            ),
          if (widget.existing != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Jeda sementara'),
              subtitle: const Text(
                'Tidak dicatat sampai dilanjutkan. Yang terlewat tidak ikut dicatat',
              ),
              value: x.paused,
              onChanged: (v) => setState(() => x.paused = v),
            ),
          const SizedBox(height: 10),
          TextField(
            controller: memo,
            maxLength: 80,
            decoration: InputDecoration(
              labelText: 'Catatan',
              hintText: move ? 'Contoh: Isi tabungan' : 'Contoh: Sewa kos',
              counterText: '',
            ),
          ),
          Text(
            x.ask ? 'Saat tanggalnya tiba, jumlahnya ditanyakan di Beranda.' : 'Saat tanggalnya tiba, catatan dibuat otomatis ketika aplikasi dibuka.',
            style: TextStyle(fontSize: 13, color: context.c.mute),
          ),
          saveRow(
            context,
            onSave: () async {
              x
                ..amount = parseAmount(amount.text)
                ..memo = memo.text.trim();
              if (x.amount <= 0) return toast(context, 'Isi jumlah');
              if (move) {
                bool live(String? id) => r.accounts.any((a) => a.id == id);
                if (!live(x.accountId) || !live(x.toAccountId)) {
                  return toast(context, 'Pilih dompet asal dan tujuan');
                }
                if (x.accountId == x.toAccountId) {
                  return toast(context, 'Dompet asal dan tujuan harus berbeda');
                }
                x.categoryId = null;
              }
              // Yang sudah lewat sebelum aturannya dibuat tidak ditagih.
              if (x.ask && widget.existing == null) {
                skipMissed(x, DateTime.now());
              }
              if (widget.existing?.paused == true && !x.paused) {
                skipMissed(x, DateTime.now());
              }
              // Pada aturan lama, berhentinya aturan tidak perlu ditahan.
              if (x.ended && widget.existing == null) {
                return toast(context, 'Batas tanggal harus setelah mulai');
              }
              if (!await _confirmPast()) return;
              await r.upsert(x);
              final n = r.runRecurring();
              if (context.mounted) {
                Navigator.pop(context);
                if (n > 0) toast(context, '$n transaksi berulang dicatat');
              }
            },
            onDelete: widget.existing == null
                ? null
                : () async {
                    await r.remove(widget.existing!);
                    if (context.mounted) Navigator.pop(context);
                  },
          ),
        ]),
      ],
    );
  }
}

// ---------------------------------------------------------------- reimburse, bookmark, daftar
Future<void> openTxnSheet(
  BuildContext c,
  String title,
  List<Txn> Function(Repository) query, {
  Widget? header,
}) => showPanel(c, (ctx) {
  final list = query(ctx.repo);
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(title),
      panelBody([?header, TxnList(list)]),
    ],
  );
});

Future<void> openReimburse(BuildContext c) => showPanel(c, (ctx) {
  final r = ctx.repo;
  final m = moneyOf(ctx);
  final pending = r.allTxns.where((t) => t.reimburse == 1).toList();
  final done = r.allTxns.where((t) => t.reimburse == 2).toList();
  final byPayer = reimburseByPayer(pending);
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader('Reimburse'),
      panelBody([
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Menunggu diganti',
                  style: TextStyle(
                    color: ctx.c.mute,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  m(pending.fold(0, (s, t) => s + r.reimburseLeft(t))),
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: ctx.c.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (pending.isEmpty)
          Text(
            'Tidak ada yang menunggu. Tandai pengeluaran sebagai Reimburse saat mencatat.',
            style: TextStyle(color: ctx.c.mute),
          ),
        for (final (name, list) in byPayer) ...[
          // Tanpa satu pun nama, daftarnya tetap polos seperti biasa.
          if (byPayer.length > 1 || name != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      name ?? 'Belum ada nama',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ctx.heading,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    m(list.fold(0, (s, t) => s + r.reimburseLeft(t))),
                    style: TextStyle(
                      color: ctx.c.mute,
                      fontWeight: FontWeight.w700,
                      fontFeatures: moneyFeatures,
                    ),
                  ),
                ],
              ),
            ),
          for (final t in list) ...[
            TxnTile(t),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => openReimbursePay(ctx, t),
                icon: const Icon(PhB.check),
                label: const Text('Catat penggantian'),
              ),
            ),
          ],
        ],
        if (done.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Sudah diganti', style: ctx.heading),
          for (final t in done) TxnTile(t),
        ],
      ]),
    ],
  );
});

// ---------------------------------------------------------------- pilihan sederhana
Future<T?> choose<T>(
  BuildContext c,
  String title,
  List<(T, String)> options,
  T current,
) => showPanel<T>(
  c,
  (ctx) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(title),
      panelBody([
        for (final (v, label) in options)
          ListTile(
            title: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            trailing: v == current ? const Icon(PhB.check) : null,
            onTap: () => Navigator.pop(ctx, v),
          ),
      ]),
    ],
  ),
);
