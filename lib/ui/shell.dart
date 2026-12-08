import 'dart:async';

import 'package:flutter/services.dart';
import 'package:animations/animations.dart';
import 'package:material_ui/material_ui.dart';

import '../core/ph.dart';
import '../core/scope.dart';
import '../core/theme.dart';
import '../data/repository.dart';
import '../platform/home_widget.dart';
import 'screens/accounts_screen.dart';
import 'screens/onboarding.dart';
import 'sheets/assistant_sheet.dart';
import 'sheets/profile.dart';
import 'screens/plan_screen.dart';
import 'screens/records_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/stats_screen.dart';
import 'sheets/extras.dart';
import 'sheets/game.dart';
import 'sheets/txn_editor.dart';
import 'widgets/common.dart';
import 'widgets/guard.dart';

class _Tab {
  const _Tab(this.label, this.icon, this.active);
  final String label;
  final IconData icon, active;
}

const _tabs = [
  _Tab('Beranda', PhR.house, PhF.house),
  _Tab('Statistik', PhR.chartPieSlice, PhF.chartPieSlice),
  _Tab('Rencana', PhR.target, PhF.target),
  _Tab('Dompet', PhR.wallet, PhF.wallet),
  _Tab('Pengaturan', PhR.gearSix, PhF.gearSix),
];

/// Kerangka responsif: navigasi bawah + tombol tambah di tengah untuk HP,
/// sidebar (ringkas di tablet, penuh di desktop) + pintasan keyboard N dan 1–5.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => ShellState();

  /// Pindah tab dari layar mana pun (mis. tombol pengaturan di Beranda).
  static void goTo(BuildContext context, int tab) =>
      context.findAncestorStateOfType<ShellState>()?.go(tab);
}

/// Kunci aplikasi sekarang (dipakai oleh pelacak waktu diam di main.dart).
VoidCallback? lockNow;

/// Lama diam sebelum terkunci otomatis saat aplikasi tetap terbuka (minimal
/// 1 menit supaya tidak mengunci saat sedang membaca statistik).
Duration? idleLockAfter(int lockAfter, bool hasPin) => !hasPin || lockAfter < 0
    ? null
    : Duration(seconds: lockAfter < 60 ? 60 : lockAfter);

class ShellState extends State<Shell> with WidgetsBindingObserver {
  int tab = 0;
  late bool locked = AppScope.read(context).settings.pin.isNotEmpty;

  /// Kapan aplikasi ditinggal ke latar belakang (untuk mengunci ulang dengan PIN).
  DateTime? _away;
  bool _relocked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    lockNow = _idleLock;
    _repo = AppScope.read(context)..addListener(_onRepo);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onRepo());
    listenHomeWidget(_fromWidget);
    final r = AppScope.read(context);
    // Pengguna lama yang sudah punya catatan sendiri tidak perlu perkenalan.
    final fresh = r.hasSamples && r.isPristine;
    onboarding = !r.settings.onboarded && fresh;
    if (!r.settings.onboarded && !fresh) {
      r.settings.onboarded = true;
      r.saveSettings();
    }
  }

  late bool onboarding;

  void _finishOnboarding(bool chooseProfile) {
    final r = context.repo;
    r.settings.onboarded = true;
    r.saveSettings();
    setState(() => onboarding = false);
    if (chooseProfile) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => mounted ? openStarter(context) : null,
      );
    }
  }

  /// Dibuka dari widget layar utama: catatku://catat membuka layar catat.
  void _fromWidget(Uri uri) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      go(0);
      if (uri.host != 'catat') return;
      if (locked) {
        _pendingEntry = true;
      } else {
        openTxnEditor(context);
      }
    });
  }

  bool _pendingEntry = false;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (lockNow == _idleLock) lockNow = null;
    _achTimer?.cancel();
    _repo.removeListener(_onRepo);
    super.dispose();
  }

  Timer? _achTimer;
  late final Repository _repo;

  /// Periksa lencana/tantangan baru sesaat setelah data berubah.
  void _onRepo() {
    _achTimer?.cancel();
    _achTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted && !locked && !onboarding) checkAchievements(context);
    });
  }

  /// Dipanggil bila aplikasi dibiarkan tanpa sentuhan/ketikan terlalu lama.
  void _idleLock() {
    if (!mounted) return;
    final s = context.repo.settings;
    if (s.pin.isNotEmpty && s.lockAfter >= 0 && !locked && !_relocked) {
      _relock();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _away ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final away = _away;
      _away = null;
      final after = context.repo.settings.lockAfter;
      if (away != null &&
          after >= 0 &&
          DateTime.now().difference(away).inSeconds >= after &&
          context.repo.settings.pin.isNotEmpty &&
          !locked &&
          !_relocked) {
        _relock();
      }
    }
  }

  /// Kunci lagi di atas semua lembar yang terbuka, tanpa membuang isiannya.
  void _relock() {
    _relocked = true;
    resetConfirmGrace();
    Navigator.of(context, rootNavigator: true)
        .push(
          PageRouteBuilder<void>(
            opaque: true,
            transitionDuration: Duration.zero,
            pageBuilder: (ctx, _, _) => PopScope(
              canPop: false,
              child: LockScreen(onUnlock: () => Navigator.of(ctx).pop()),
            ),
          ),
        )
        .whenComplete(() => _relocked = false);
  }

  Widget _page() => switch (tab) {
    0 => const RecordsScreen(),
    1 => const StatsScreen(),
    2 => const PlanScreen(),
    3 => const AccountsScreen(),
    _ => const SettingsScreen(),
  };

  void go(int i) {
    if (i == tab) return;
    haptic(context);
    setState(() => tab = i);
  }

  @override
  Widget build(BuildContext context) {
    if (onboarding && !locked) {
      return OnboardingScreen(onDone: _finishOnboarding);
    }
    if (locked) {
      return LockScreen(
        onUnlock: () {
          setState(() => locked = false);
          if (_pendingEntry) {
            _pendingEntry = false;
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => mounted ? openTxnEditor(context) : null,
            );
          }
        },
      );
    }
    final wide = context.wide;
    // Fade-through ala Material: halaman lama memudar, yang baru muncul
    // sambil sedikit membesar.
    final body = PageTransitionSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 320),
      transitionBuilder: (child, a, b) => FadeThroughTransition(
        animation: a,
        secondaryAnimation: b,
        fillColor: Colors.transparent,
        child: child,
      ),
      child: KeyedSubtree(key: ValueKey(tab), child: _page()),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyQ): () =>
            openQuickEntry(context),
        const SingleActivator(LogicalKeyboardKey.keyA): () =>
            openAssistant(context),
        const SingleActivator(LogicalKeyboardKey.keyN): () =>
            openTxnEditor(context),
        for (var i = 0; i < _tabs.length; i++)
          SingleActivator(
            LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i),
          ): () =>
              go(i),
      },
      child: Focus(
        autofocus: true,
        child: wide
            ? Scaffold(
                body: Row(
                  children: [
                    _Sidebar(tab: tab, onTab: go),
                    Expanded(child: SafeArea(left: false, child: body)),
                  ],
                ),
              )
            : Scaffold(
                extendBody: true,
                body: SafeArea(bottom: false, child: body),
                bottomNavigationBar: _BottomBar(tab: tab, onTab: go),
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
    final c = context.c;
    Widget item(int i) {
      final t = _tabs[i];
      final on = i == tab;
      final fg = on ? c.brand : c.mute;
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Tooltip(
          message: rail ? '${t.label}  (${i + 1})' : '',
          child: Material(
            color: on ? c.brandSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onTab(i),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: rail ? 4 : 12,
                  vertical: rail ? 10 : 11,
                ),
                child: rail
                    ? Column(
                        children: [
                          Icon(on ? t.active : t.icon, size: 24, color: fg),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              t.label,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: on
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: on ? c.ink : c.mute,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          Icon(on ? t.active : t.icon, size: 22, color: fg),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              t.label,
                              style: TextStyle(
                                fontWeight: on
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: on ? c.ink : c.mute,
                                fontSize: 14.5,
                              ),
                            ),
                          ),
                          _Kbd('${i + 1}'),
                        ],
                      ),
              ),
            ),
          ),
        ),
      );
    }

    final add = rail
        ? Tooltip(
            message: 'Catat transaksi  (N)',
            child: SizedBox(
              height: 52,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: () => openTxnEditor(context),
                child: const Icon(PhB.plus, size: 22),
              ),
            ),
          )
        : FilledButton(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              minimumSize: const Size.fromHeight(50),
            ),
            onPressed: () => openTxnEditor(context),
            child: const Row(
              children: [
                Icon(PhB.plus, size: 18),
                SizedBox(width: 10),
                Expanded(child: Text('Catat transaksi')),
                _Kbd('N', light: true),
              ],
            ),
          );
    return Container(
      width: rail ? 92 : 256,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(right: BorderSide(color: c.line)),
      ),
      child: SafeArea(
        right: false,
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  rail ? 12 : 16,
                  20,
                  rail ? 12 : 16,
                  18,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    rail
                        ? const Center(child: BrandMark(size: 42))
                        : Row(
                            children: [
                              const BrandMark(size: 38),
                              const SizedBox(width: 12),
                              Text(
                                'Catatku',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ],
                          ),
                    const SizedBox(height: 24),
                    add,
                    const SizedBox(height: 18),
                    for (var i = 0; i < 4; i++) item(i),
                    const Spacer(),
                    item(4),
                    if (!rail) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(PhF.shieldCheck, size: 14, color: c.brand),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Data tersimpan di perangkat ini',
                              style: TextStyle(fontSize: 12, color: c.mute),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Navigasi bawah mengambang dengan tombol tambah di tengah.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.tab, required this.onTab});
  final int tab;
  final ValueChanged<int> onTab;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget item(int i) {
      final t = _tabs[i];
      final on = i == tab;
      return Expanded(
        child: Semantics(
          selected: on,
          button: true,
          label: t.label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onTab(i),
            child: SizedBox(
              height: 58,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (ch, a) => ScaleTransition(
                      scale: Tween(begin: .8, end: 1.0).animate(a),
                      child: FadeTransition(opacity: a, child: ch),
                    ),
                    child: Icon(
                      on ? t.active : t.icon,
                      key: ValueKey(on),
                      size: 24,
                      color: on ? c.brand : c.faint,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    t.label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                      color: on ? c.ink : c.faint,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: c.line.withValues(alpha: c.dark ? 1 : .6)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: c.dark ? .4 : .08),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          children: [
            item(0),
            item(1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: GestureDetector(
                onLongPress: () => openQuickEntry(context),
                child: Pressable(
                  onTap: () => openTxnEditor(context),
                  child: Semantics(
                    button: true,
                    label: 'Catat transaksi',
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [c.hero[1], c.hero[2]],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: c.hero[1].withValues(alpha: .35),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Icon(
                        PhB.plus,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            item(2),
            item(3),
          ],
        ),
      ),
    );
  }
}

class _Kbd extends StatelessWidget {
  const _Kbd(this.k, {this.light = false});
  final String k;
  final bool light;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: light ? Colors.white54 : context.c.line),
    ),
    child: Text(
      k,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        color: light ? Colors.white : context.c.faint,
      ),
    ),
  );
}
