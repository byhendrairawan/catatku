import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../widgets/common.dart';
import 'form_parts.dart' show panelBody;

/// Atur Beranda: tampilkan/sembunyikan kartu dan ubah urutannya.
Future<void> openHomeLayout(BuildContext c) =>
    showPanel(c, (_) => const HomeLayoutSheet());

class HomeLayoutSheet extends StatelessWidget {
  const HomeLayoutSheet({super.key});

  static const _icons = {
    'quick': 'quick',
    'due': 'bell',
    'watch': 'warn',
    'recent': 'list',
    'insight': 'sparkle',
    'forecast': 'trend',
    'bills': 'receipt',
    'budgets': 'piggy',
    'nospend': 'leaf',
  };

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final s = r.settings;
    // Keduanya selalu di atas kartu lain, jadi hanya bisa dimatikan.
    final order = [...s.homeOrder]
      ..remove('due')
      ..remove('watch');
    final hidden = s.homeHidden;
    Future<void> save(List<String> o, Set<String> h) async {
      s
        ..homeOrder = o
        ..homeHidden = h;
      await r.saveSettings();
    }

    Widget tile(String k) => SwitchListTile(
      key: ValueKey(k),
      contentPadding: const EdgeInsets.only(right: 36),
      secondary: IconTile(
        icon: _icons[k] ?? 'dots',
        color: 0xFF0F5C4D,
        size: 36,
      ),
      title: Text(
        homeCards[k]!,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      value: !hidden.contains(k),
      onChanged: (v) => save(order, v ? (hidden..remove(k)) : (hidden..add(k))),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Atur Beranda',
          subtitle: 'Seret untuk mengurutkan, matikan yang tidak perlu',
        ),
        panelBody([
          tile('due'),
          tile('watch'),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            onReorderItem: (a, b) {
              final l = [...order];
              l.insert(b, l.removeAt(a));
              save(l, hidden);
            },
            children: [for (final k in order) tile(k)],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => save(homeCards.keys.toList(), {}),
              icon: Icon(PhB.arrowsClockwise, size: 16, color: context.c.mute),
              label: const Text('Kembalikan seperti semula'),
            ),
          ),
        ]),
      ],
    );
  }
}
