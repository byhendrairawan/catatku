import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/icons.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/seed.dart';
import '../../domain/category_search.dart';
import '../widgets/common.dart';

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
