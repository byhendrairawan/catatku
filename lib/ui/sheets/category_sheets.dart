import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/icons.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/seed.dart';
import '../../domain/category_search.dart';
import '../widgets/common.dart';
import 'form_parts.dart';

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
