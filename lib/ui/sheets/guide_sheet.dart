/// Panduan fitur dan glosarium: apa fungsi tiap fitur, cara memakainya, dan
/// arti istilahnya, dengan tombol untuk langsung membuka fiturnya.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../domain/feature_guide.dart';
import '../widgets/common.dart';
import 'feature_hub.dart';
import 'form_parts.dart' show panelBody;

/// Membuka panduan. [focus] menampilkan satu fitur saja lebih dulu.
Future<void> openGuide(BuildContext c, {String? focus}) =>
    showPanel(c, (_) => GuideSheet(focus: focus));

/// Ikon untuk fitur dasar yang tidak ada di Semua fitur.
const _basicIcons = {
  'Beranda': 'home',
  'Catat transaksi': 'quick',
  'Statistik': 'pie',
  'Rencana': 'target',
  'Dompet': 'wallet',
  'Pengaturan': 'grid',
  'Kategori': 'tag',
  'Buku': 'book',
  'Sinkronisasi': 'sync',
  'Bot Telegram': 'phone',
  'Notifikasi bank': 'bell',
  'Cadangan': 'vault',
  'Kunci aplikasi': 'lock',
  'Tempat sampah': 'trash',
  'Mode sederhana': 'leaf',
  'Mode usaha': 'shop',
};

class GuideSheet extends StatefulWidget {
  const GuideSheet({super.key, this.focus});
  final String? focus;
  @override
  State<GuideSheet> createState() => _GuideSheetState();
}

class _GuideSheetState extends State<GuideSheet> {
  String q = '';
  bool terms = false;
  late String? focus = widget.focus == null
      ? null
      : guideFor(widget.focus!)?.name;

  @override
  Widget build(BuildContext context) {
    final tools = {
      for (final (_, list) in featureGroups(
        simple: context.repo.settings.simple,
      ))
        for (final t in list) t.$1: t,
    };
    final text = Theme.of(context).textTheme;
    final shown = focus != null ? [guideFor(focus!)!] : searchGuide(q);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Panduan & glosarium',
          subtitle: 'Fungsi tiap fitur, cara memakainya, dan arti istilahnya',
        ),
        panelBody([
          if (focus == null) ...[
            TextField(
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                prefixIcon: const Icon(PhR.magnifyingGlass),
                hintText: terms
                    ? 'Cari istilah, mis. "kantong"'
                    : 'Cari fitur, mis. "utang" atau "struk"',
              ),
              onChanged: (v) => setState(() => q = v),
            ),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Fitur')),
                ButtonSegment(value: true, label: Text('Istilah')),
              ],
              selected: {terms},
              onSelectionChanged: (v) => setState(() => terms = v.first),
            ),
            const SizedBox(height: 12),
          ],
          if (terms && focus == null)
            ..._terms(context)
          else ...[
            if (shown.isEmpty)
              const EmptyState(
                icon: 'scan',
                mood: Mood.think,
                title: 'Fitur tidak ditemukan',
                subtitle: 'Coba kata lain, atau lihat Istilah',
              ),
            for (final group in guideGroups)
              if (shown.where((g) => g.group == group).toList() case final list
                  when list.isNotEmpty) ...[
                if (focus == null) ...[
                  const SizedBox(height: 8),
                  Text(group, style: text.titleSmall),
                  const SizedBox(height: 4),
                ],
                for (final g in list)
                  _Entry(
                    g,
                    icon: tools[g.name]?.$2 ?? _basicIcons[g.name] ?? 'list',
                    color: tools[g.name]?.$3 ?? 0xFF0CA678,
                    // Dari lembar fiturnya sendiri: fiturnya sudah terbuka.
                    open: widget.focus == null ? tools[g.name]?.$4 : null,
                    expanded: focus != null,
                  ),
              ],
            if (focus != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => focus = null),
                  icon: const Icon(PhR.notebook, size: 18),
                  label: const Text('Lihat panduan semua fitur'),
                ),
              ),
          ],
        ]),
      ],
    );
  }

  List<Widget> _terms(BuildContext context) {
    final list = searchGlossary(q);
    if (list.isEmpty) {
      return const [
        EmptyState(
          icon: 'scan',
          mood: Mood.think,
          title: 'Istilah tidak ditemukan',
          subtitle: 'Coba kata lain, atau lihat Fitur',
        ),
      ];
    }
    return [
      for (final t in list)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.term, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(t.meaning, style: TextStyle(color: context.c.mute)),
            ],
          ),
        ),
    ];
  }
}

class _Entry extends StatelessWidget {
  const _Entry(
    this.g, {
    required this.icon,
    required this.color,
    required this.open,
    required this.expanded,
  });
  final GuideEntry g;
  final String icon;
  final int color;
  final void Function(BuildContext)? open;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final mute = TextStyle(color: context.c.mute, fontSize: 13);
    return Theme(
      // Tanpa garis atas dan bawah bawaan ExpansionTile.
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: PageStorageKey('panduan-${g.name}'),
        initiallyExpanded: expanded,
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.fromLTRB(52, 0, 0, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        leading: IconTile(icon: icon, color: color, size: 40),
        title: Text(
          g.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(g.what, maxLines: expanded ? null : 2),
        children: [
          if (g.where != null) ...[
            Text('Letaknya: ${g.where}', style: mute),
            const SizedBox(height: 8),
          ],
          if (g.steps.isNotEmpty) ...[
            const Text(
              'Cara pakai',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            for (final (i, s) in g.steps.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 20, child: Text('${i + 1}.')),
                    Expanded(child: Text(s)),
                  ],
                ),
              ),
          ],
          if (g.tip != null) ...[
            const SizedBox(height: 4),
            Text('Tips: ${g.tip}', style: mute),
          ],
          if (open case final go?) ...[
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: () {
                // Tutup panduan dulu, lalu buka dari halaman di bawahnya.
                final nav = Navigator.of(context);
                final host = nav.context;
                nav.pop();
                go(host);
              },
              child: Text('Buka ${g.name}'),
            ),
          ],
        ],
      ),
    );
  }
}
