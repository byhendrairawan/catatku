import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/category_search.dart';
import '../widgets/common.dart';

/// Pilih satu kategori dari daftar lengkap (utama dan subkategori) dengan
/// kotak pencarian. [kind] null menampilkan pengeluaran dan pemasukan.
Future<Category?> pickCategory(BuildContext c, String title, {TxKind? kind}) =>
    showPanel<Category>(c, (_) => _CategoryPicker(title: title, kind: kind));

class _CategoryPicker extends StatefulWidget {
  const _CategoryPicker({required this.title, this.kind});
  final String title;
  final TxKind? kind;
  @override
  State<_CategoryPicker> createState() => _CategoryPickerState();
}

class _CategoryPickerState extends State<_CategoryPicker> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final kinds = widget.kind == null
        ? const [TxKind.expense, TxKind.income]
        : [widget.kind!];
    // Judul bagian (String) atau kategori.
    final rows = <Object>[];
    for (final k in kinds) {
      final list = q.trim().isEmpty
          ? [
              for (final c in r.rootsOf(k)) ...[c, ...r.childrenOf(c.id)],
            ]
          : searchCategories(
              r.categoriesOf(k),
              q,
              parentOf: (c) => r.category(c.parentId),
            );
      if (list.isEmpty) continue;
      if (kinds.length > 1) {
        rows.add(k == TxKind.expense ? 'Pengeluaran' : 'Pemasukan');
      }
      rows.addAll(list);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(widget.title),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(PhR.magnifyingGlass),
              hintText: 'Cari kategori',
            ),
            onChanged: (v) => setState(() => q = v),
          ),
        ),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(28),
            child: Text(
              'Tidak ada kategori yang cocok',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.c.mute),
            ),
          )
        else
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              itemCount: rows.length,
              itemBuilder: (context, i) {
                final x = rows[i];
                if (x is! Category) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 4),
                    child: Text(
                      x as String,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  );
                }
                final sub = x.parentId != null && q.trim().isEmpty;
                return ListTile(
                  contentPadding: EdgeInsets.only(left: sub ? 28 : 0),
                  leading: IconTile(
                    icon: x.icon,
                    color: x.color,
                    size: sub ? 32 : 40,
                  ),
                  title: Text(sub ? x.name : r.catLabel(x.id)),
                  onTap: () => Navigator.pop(context, x),
                );
              },
            ),
          ),
      ],
    );
  }
}
