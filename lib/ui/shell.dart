import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/scope.dart';
import '../core/theme.dart';
import 'screens/accounts_screen.dart';
import 'screens/records_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/stats_screen.dart';
import 'sheets/txn_editor.dart';
import 'widgets/common.dart';

const _tabs = [
  ('Catatan', Icons.menu_book_rounded),
  ('Statistik', Icons.pie_chart_rounded),
  ('Akun', Icons.account_balance_wallet_rounded),
  ('Saya', Icons.person_rounded),
];

/// Kerangka responsif: navigasi bawah + tombol mengambang di HP,
/// sidebar + pintasan keyboard (N, 1–4) di tablet lebar/desktop/web.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  late bool locked = context.repo.settings.pin.isNotEmpty;

  Widget _page() => switch (tab) {
        0 => const RecordsScreen(),
        1 => const StatsScreen(),
        2 => const AccountsScreen(),
        _ => const SettingsScreen(),
      };

  @override
  Widget build(BuildContext context) {
    if (locked) return LockScreen(onUnlock: () => setState(() => locked = false));
    final wide = context.wide;
    final body = KeyedSubtree(key: ValueKey(tab), child: _page());
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN): () => openTxnEditor(context),
        for (var i = 0; i < 4; i++) SingleActivator(LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i)): () => setState(() => tab = i),
      },
      child: Focus(
        autofocus: true,
        child: wide
            ? Scaffold(
                body: Row(children: [
                  _Sidebar(tab: tab, onTab: (i) => setState(() => tab = i)),
                  Expanded(child: body),
                ]),
              )
            : Scaffold(
                body: SafeArea(bottom: false, child: body),
                floatingActionButton: tab == 3
                    ? null
                    : FloatingActionButton.large(
                        tooltip: 'Catat transaksi',
                        backgroundColor: context.c.expense,
                        foregroundColor: Colors.white,
                        onPressed: () => openTxnEditor(context),
                        child: const Icon(Icons.edit_rounded),
                      ),
                bottomNavigationBar: NavigationBar(
                  selectedIndex: tab,
                  onDestinationSelected: (i) => setState(() => tab = i),
                  backgroundColor: context.c.surface,
                  indicatorColor: context.c.band,
                  destinations: [for (final t in _tabs) NavigationDestination(icon: Icon(t.$2), label: t.$1)],
                ),
              ),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.tab, required this.onTab});
  final int tab;
  final ValueChanged<int> onTab;
  @override
  Widget build(BuildContext context) => Container(
        width: 250,
        decoration: BoxDecoration(color: context.c.surface, border: Border(right: BorderSide(color: context.c.line))),
        padding: const EdgeInsets.fromLTRB(14, 18, 14, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Row(children: [Mascot(size: 44), SizedBox(width: 8), Text('Catatku', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900))]),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: context.c.expense, foregroundColor: Colors.white, alignment: Alignment.centerLeft, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14)),
            onPressed: () => openTxnEditor(context),
            icon: const Icon(Icons.add_rounded),
            label: const Row(children: [Text('Catat transaksi'), Spacer(), _Kbd('N', light: true)]),
          ),
          const SizedBox(height: 12),
          for (final (i, t) in _tabs.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Material(
                color: i == tab ? context.c.band : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => onTab(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    child: Row(children: [Icon(t.$2), const SizedBox(width: 12), Text(t.$1, style: const TextStyle(fontWeight: FontWeight.w800)), const Spacer(), _Kbd('${i + 1}')]),
                  ),
                ),
              ),
            ),
          const Spacer(),
          _SyncBadge(),
        ]),
      );
}

class _SyncBadge extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final s = context.sync;
    final text = !s.configured ? 'Mode lokal (offline)' : (s.user == null ? 'Belum masuk akun' : 'Tersinkron · ${s.user!.email}');
    return Text(text, style: TextStyle(fontSize: 13, color: context.c.mute, fontWeight: FontWeight.w700));
  }
}

class _Kbd extends StatelessWidget {
  const _Kbd(this.k, {this.light = false});
  final String k;
  final bool light;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: light ? Colors.white70 : context.c.line)),
        child: Text(k, style: TextStyle(fontSize: 12, color: light ? Colors.white : context.c.mute)),
      );
}
