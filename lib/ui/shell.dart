import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/icons.dart';
import '../core/scope.dart';
import '../core/theme.dart';
import 'screens/accounts_screen.dart';
import 'screens/records_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/stats_screen.dart';
import 'sheets/txn_editor.dart';
import 'widgets/common.dart';

const _tabs = [
  ('Catatan', 'book'),
  ('Statistik', 'trend'),
  ('Akun', 'wallet'),
  ('Saya', 'user'),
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

  bool _warm = false;

  /// Muat semua ikon ke cache gambar sekali di awal supaya daftar & grid
  /// kategori tidak berkedip/tersendat saat pertama digulir.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_warm) return;
    _warm = true;
    for (final k in iconAssetKeys) {
      precacheImage(AssetImage(iconAsset(k)), context);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (locked) return LockScreen(onUnlock: () => setState(() => locked = false));
    final wide = context.wide;
    final body = AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(position: Tween(begin: const Offset(0, .015), end: Offset.zero).animate(a), child: child),
      ),
      child: KeyedSubtree(key: ValueKey(tab), child: _page()),
    );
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
                extendBody: true,
                body: SafeArea(bottom: false, child: body),
                floatingActionButton: tab == 3
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: FloatingActionButton(
                          tooltip: 'Catat transaksi',
                          elevation: 3,
                          backgroundColor: context.c.expense,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                          onPressed: () => openTxnEditor(context),
                          child: const Icon(Icons.edit_rounded, size: 28),
                        ),
                      ),
                bottomNavigationBar: _BottomBar(tab: tab, onTab: (i) => setState(() => tab = i)),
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
  Widget build(BuildContext context) {
    final rail = context.rail;
    final items = [
      for (final (i, t) in _tabs.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Tooltip(
            message: rail ? '${t.$1}  (${i + 1})' : '',
            child: Material(
              color: i == tab ? context.c.band : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => onTab(i),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: rail ? 4 : 12, vertical: rail ? 8 : 12),
                  child: rail
                      ? Column(children: [
                          AnimatedScale(scale: i == tab ? 1.08 : .94, duration: const Duration(milliseconds: 200), child: Emoji(t.$2, size: 28)),
                          const SizedBox(height: 4),
                          Text(t.$1, style: TextStyle(fontSize: 12, fontWeight: i == tab ? FontWeight.w900 : FontWeight.w700)),
                        ])
                      : Row(children: [Emoji(t.$2, size: 26), const SizedBox(width: 12), Text(t.$1, style: const TextStyle(fontWeight: FontWeight.w800)), const Spacer(), _Kbd('${i + 1}')]),
                ),
              ),
            ),
          ),
        ),
    ];
    final add = rail
        ? Tooltip(
            message: 'Catat transaksi  (N)',
            child: SizedBox(
              height: 56,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: context.c.expense, foregroundColor: Colors.white, padding: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                onPressed: () => openTxnEditor(context),
                child: const Icon(Icons.edit_rounded, size: 26),
              ),
            ),
          )
        : FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: context.c.expense,
              foregroundColor: Colors.white,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              textStyle: const TextStyle(fontFamily: 'Nunito', fontSize: 15, fontWeight: FontWeight.w800),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            onPressed: () => openTxnEditor(context),
            icon: const Icon(Icons.add_rounded),
            label: const Row(children: [Text('Catat transaksi'), Spacer(), _Kbd('N', light: true)]),
          );
    return Container(
      width: rail ? 92 : 250,
      decoration: BoxDecoration(color: context.c.surface, border: Border(right: BorderSide(color: context.c.line))),
      child: SafeArea(
        right: false,
        child: CustomScrollView(slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(rail ? 12 : 14, 18, rail ? 12 : 14, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                rail
                    ? const Center(child: Mascot(size: 48))
                    : const Row(children: [Mascot(size: 44), SizedBox(width: 8), Text('Catatku', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900))]),
                const SizedBox(height: 16),
                add,
                const SizedBox(height: 14),
                ...items,
                const Spacer(),
                if (!rail) _SyncBadge(),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Navigasi bawah mengambang: tab aktif melebar dan menampilkan labelnya.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.tab, required this.onTab});
  final int tab;
  final ValueChanged<int> onTab;
  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: context.c.surface,
            borderRadius: BorderRadius.circular(26),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .08), blurRadius: 24, offset: const Offset(0, 8))],
          ),
          child: Row(children: [
            for (final (i, t) in _tabs.indexed)
              Expanded(
                flex: i == tab ? 2 : 1,
                child: Semantics(
                  selected: i == tab,
                  button: true,
                  label: t.$1,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onTab(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      height: 52,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(color: i == tab ? context.c.band : Colors.transparent, borderRadius: BorderRadius.circular(20)),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        AnimatedScale(scale: i == tab ? 1.08 : .92, duration: const Duration(milliseconds: 220), child: Emoji(t.$2, size: 28)),
                        if (i == tab) ...[
                          const SizedBox(width: 8),
                          Flexible(child: Text(t.$1, maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: const TextStyle(fontWeight: FontWeight.w900))),
                        ],
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ),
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
