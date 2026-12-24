import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:animations/animations.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../core/ph.dart';
import '../core/scope.dart';
import '../core/theme.dart';
import '../data/models.dart';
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
  const _Tab(this.label, this.icon, this.art, this.color);
  final String label;
  final IconData icon;

  /// Ikon berwarna untuk tab yang sedang dibuka, dan warna kotaknya.
  final String art;
  final int color;
}

const _tabs = [
  _Tab('Beranda', PhR.house, 'home', 0xFF0CA678),
  _Tab('Statistik', PhR.chartPieSlice, 'pie', 0xFF7048E8),
  _Tab('Rencana', PhR.target, 'target', 0xFFE5484D),
  _Tab('Dompet', PhR.wallet, 'wallet', 0xFF1C7ED6),
  _Tab('Pengaturan', PhR.gearSix, 'gear', 0xFF64748B),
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
      // Menyimpan memberi tahu seluruh layar, jadi tunggu sampai selesai
      // digambar.
      WidgetsBinding.instance.addPostFrameCallback((_) => r.saveSettings());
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

  /// Pintasan satu tombol (Q, A, N, 1-5). Saat mengetik di kolom teks, huruf
  /// dan angkanya milik kolom itu, bukan pintasan.
  KeyEventResult _onKey(FocusNode n, KeyEvent e) {
    final k = HardwareKeyboard.instance;
    final focus = FocusManager.instance.primaryFocus?.context;
    if (e is! KeyDownEvent ||
        k.isControlPressed ||
        k.isMetaPressed ||
        k.isAltPressed ||
        k.isShiftPressed ||
        focus == null ||
        focus.widget is EditableText ||
        focus.findAncestorStateOfType<EditableTextState>() != null) {
      return KeyEventResult.ignored;
    }
    final digit = e.logicalKey.keyId - LogicalKeyboardKey.digit1.keyId;
    if (e.logicalKey == LogicalKeyboardKey.keyQ) {
      openQuickEntry(context);
    } else if (e.logicalKey == LogicalKeyboardKey.keyA) {
      openAssistant(context);
    } else if (e.logicalKey == LogicalKeyboardKey.keyN) {
      openTxnEditor(context);
    } else if (digit >= 0 && digit < _tabs.length) {
      go(digit);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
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
      child: _TabWorld(key: ValueKey(tab), tab: tab, child: _page()),
    );
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: wide
          ? Scaffold(
              body: Row(
                children: [
                  Theme(
                    data: _tabTheme(context, tab),
                    child: _Sidebar(tab: tab, onTab: go),
                  ),
                  Expanded(child: body),
                ],
              ),
            )
          : Scaffold(
              extendBody: true,
              body: body,
              bottomNavigationBar: Theme(
                data: _tabTheme(context, tab),
                child: _BottomBar(tab: tab, onTab: go),
              ),
            ),
    );
  }
}

/// Tema untuk satu tab: warna pilihan pengguna di Beranda, warna khas tab di
/// tempat lain (bisa dimatikan di Tema warna).
ThemeData _tabTheme(BuildContext context, int tab) {
  final s = context.repo.settings;
  final base = Theme.of(context);
  if (!s.tabColors) return base;
  final key = tabPalette(s.palette, tab);
  if (key == s.palette) return base;
  final b = base.brightness;
  return buildTheme(b, palette: key, amoled: s.amoled && b == Brightness.dark);
}

/// Latar satu tab: warnanya sendiri, dengan sapuan warna lembut dari atas.
/// Lembar dan dialog yang dibuka dari sini ikut memakai warnanya.
class _TabWorld extends StatelessWidget {
  const _TabWorld({super.key, required this.tab, required this.child});
  final int tab;
  final Widget child;
  @override
  Widget build(BuildContext context) => Theme(
    data: _tabTheme(context, tab),
    child: Builder(
      builder: (context) {
        final c = context.c;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color.lerp(c.bg, c.brandSoft, c.dark ? .7 : .95)!, c.bg],
              begin: Alignment.topCenter,
              end: const Alignment(0, -.1),
            ),
          ),
          child: SafeArea(bottom: context.wide, child: child),
        );
      },
    ),
  );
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
                          on
                              ? IconTile(icon: t.art, color: t.color, size: 30)
                              : Icon(t.icon, size: 24, color: fg),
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
                          SizedBox(
                            width: 28,
                            height: 28,
                            child: on
                                ? IconTile(
                                    icon: t.art,
                                    color: t.color,
                                    size: 28,
                                  )
                                : Icon(t.icon, size: 22, color: fg),
                          ),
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

/// Navigasi bawah "dok busur": bar dengan punuk di tengah yang memegang
/// tombol tambah besar. Ketuk tombol itu untuk membuka menu kipas
/// (pengeluaran, transfer, pemasukan); tahan untuk catat cepat.
class _BottomBar extends StatefulWidget {
  const _BottomBar({required this.tab, required this.onTab});
  final int tab;
  final ValueChanged<int> onTab;
  @override
  State<_BottomBar> createState() => _BottomBarState();
}

const _dockBarH = 68.0, _dockLift = 38.0, _dockFab = 62.0;

class _BottomBarState extends State<_BottomBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fan =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 560),
        reverseDuration: const Duration(milliseconds: 240),
      )..addStatusListener((s) {
        if (s == AnimationStatus.dismissed) _portal.hide();
        if (mounted) setState(() {});
      });
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  bool _tip = false;

  bool get _open =>
      _fan.status == AnimationStatus.forward ||
      _fan.status == AnimationStatus.completed;

  @override
  void dispose() {
    _fan.dispose();
    super.dispose();
  }

  void _toggle() => _open ? _close() : _openFan();

  /// Berapa kali menu catat sudah dibuka (untuk petunjuk pengguna baru).
  int get _opens {
    final r = AppScope.maybeRepo(context);
    return (r?.settings.extra['fan_opens'] as num?)?.toInt() ?? 0;
  }

  void _openFan() {
    HapticFeedback.lightImpact();
    final r = AppScope.read(context);
    // Petunjuk hanya untuk tiga kali pertama; setelah itu tidak disimpan lagi.
    _tip = _opens < 3;
    if (_tip) {
      r.settings.extra['fan_opens'] = _opens + 1;
      unawaited(r.saveSettings());
    }
    _portal.show();
    if (MediaQuery.disableAnimationsOf(context)) {
      _fan.value = 1;
    } else {
      _fan.forward();
    }
  }

  void _close() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _fan.value = 0;
    } else {
      _fan.reverse();
    }
  }

  void _pick(TxKind kind) {
    HapticFeedback.selectionClick();
    _close();
    openTxnEditor(context, kind: kind);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final calm = MediaQuery.disableAnimationsOf(context);
    final dur = Duration(milliseconds: calm ? 0 : 380);

    Widget tabItem(int i) {
      final t = _tabs[i];
      final on = i == widget.tab;
      return Expanded(
        flex: 20,
        child: Semantics(
          selected: on,
          button: true,
          label: t.label,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (!on) HapticFeedback.selectionClick();
              widget.onTab(i);
            },
            child: Column(
              children: [
                const SizedBox(height: 9),
                AnimatedSwitcher(
                  duration: Duration(milliseconds: calm ? 0 : 220),
                  transitionBuilder: (ch, a) => ScaleTransition(
                    scale: Tween(begin: .7, end: 1.0).animate(
                      CurvedAnimation(parent: a, curve: Curves.easeOutBack),
                    ),
                    child: FadeTransition(opacity: a, child: ch),
                  ),
                  child: on
                      ? IconTile(
                          key: const ValueKey(true),
                          icon: t.art,
                          color: t.color,
                          size: 29,
                        )
                      : SizedBox.square(
                          key: const ValueKey(false),
                          dimension: 29,
                          child: Icon(t.icon, size: 24, color: c.mute),
                        ),
                ),
                const SizedBox(height: 2),
                AnimatedDefaultTextStyle(
                  duration: Duration(milliseconds: calm ? 0 : 200),
                  style: TextStyle(
                    fontFamily: DefaultTextStyle.of(context).style.fontFamily,
                    fontSize: 11.5,
                    height: 1.2,
                    fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                    color: on ? c.ink : c.mute,
                  ),
                  // Label bar dibatasi supaya ikon dan teks tetap muat
                  // walau huruf sistem diperbesar (seperti NavigationBar).
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.1,
                    child: Text(
                      t.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                AnimatedContainer(
                  duration: dur,
                  curve: Curves.easeOutBack,
                  width: on ? 16 : 0,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.brand,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final fab = CompositedTransformTarget(
      link: _link,
      child: _DockFab(
        anim: _fan,
        onTap: _toggle,
        onLongPress: () {
          _close();
          openQuickEntry(context);
        },
      ),
    );

    return PopScope(
      canPop: !_open,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (_) => _FanMenu(
          anim: _fan,
          link: _link,
          onClose: _close,
          onPick: _pick,
          tip: _tip,
          fab: _DockFab(anim: _fan, onTap: _close, onLongPress: null),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: SizedBox(
              height: _dockBarH + _dockLift,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    top: _dockLift,
                    child: CustomPaint(
                      painter: _DockPainter(
                        fill: c.surface,
                        stroke: c.line.withValues(alpha: c.dark ? 1 : .6),
                        shadow: Colors.black.withValues(
                          alpha: c.dark ? .5 : .14,
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    top: _dockLift,
                    left: 8,
                    right: 8,
                    child: Row(
                      children: [
                        tabItem(0),
                        tabItem(1),
                        const Spacer(flex: 23),
                        tabItem(2),
                        tabItem(3),
                      ],
                    ),
                  ),
                  Positioned(
                    top: _dockLift - 3 - _dockFab / 2,
                    left: 0,
                    right: 0,
                    child: Center(child: fab),
                  ),
                  // Pengguna baru: tunjukkan tempat mencatat sampai menu
                  // pertama kali dibuka. Cukup di Beranda, supaya isi tab lain
                  // tidak tertutup.
                  if (widget.tab == 0 &&
                      _opens == 0 &&
                      (AppScope.maybeRepo(context)?.settings.onboarded ??
                          false))
                    Positioned(
                      top: -30,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: Center(
                          child: _Bubble(
                            text: 'Ketuk + untuk mencatat',
                            calm: calm,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tombol tambah bundar di punuk dok; ikon + berputar jadi × saat menu
/// kipas terbuka.
class _DockFab extends StatelessWidget {
  const _DockFab({
    required this.anim,
    required this.onTap,
    required this.onLongPress,
  });
  final Animation<double> anim;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      label: 'Catat transaksi',
      hint: 'Ketuk untuk memilih jenis, tahan untuk catat cepat',
      excludeSemantics: true,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Pressable(
          onTap: onTap,
          child: Container(
            width: _dockFab,
            height: _dockFab,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [c.hero[2], c.hero[1]],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: c.hero[1].withValues(alpha: .45),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: AnimatedBuilder(
              animation: anim,
              builder: (_, child) => Transform.rotate(
                angle: Curves.easeOutBack.transform(anim.value) * math.pi / 4,
                child: child,
              ),
              child: const Icon(PhB.plus, color: Colors.white, size: 26),
            ),
          ),
        ),
      ),
    );
  }
}

/// Menu kipas di atas tombol tambah: layar diredupkan, tiga pilihan jenis
/// transaksi melompat keluar satu per satu dengan sedikit pantulan.
class _FanMenu extends StatelessWidget {
  const _FanMenu({
    required this.anim,
    required this.link,
    required this.onClose,
    required this.onPick,
    required this.fab,
    this.tip = false,
  });
  final Animation<double> anim;
  final LayerLink link;
  final VoidCallback onClose;
  final ValueChanged<TxKind> onPick;
  final Widget fab;

  /// Tampilkan petunjuk "tahan + untuk catat cepat".
  final bool tip;

  static const _boxW = 320.0, _boxH = 250.0;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final items = [
      (
        TxKind.expense,
        'Pengeluaran',
        PhB.arrowUpRight,
        c.expense,
        -100.0,
        -96.0,
      ),
      (
        TxKind.transfer,
        'Transfer',
        PhB.arrowsLeftRight,
        const Color(0xFF2563EB),
        0.0,
        -148.0,
      ),
      (TxKind.income, 'Pemasukan', PhB.arrowDownLeft, c.income, 100.0, -96.0),
    ];
    // Pusat tombol tambah di dalam kotak pengikut.
    const fx = _boxW / 2, fy = _boxH - _dockFab / 2;
    return AnimatedBuilder(
      animation: anim,
      builder: (context, _) {
        final t = anim.value;
        return Stack(
          children: [
            Positioned.fill(
              child: Semantics(
                label: 'Tutup menu catat',
                button: true,
                child: GestureDetector(
                  onTap: onClose,
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 6 * t, sigmaY: 6 * t),
                    child: ColoredBox(
                      color: Colors.black.withValues(
                        alpha:
                            (c.dark ? .6 : .45) * Curves.easeOut.transform(t),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            CompositedTransformFollower(
              link: link,
              targetAnchor: Alignment.center,
              followerAnchor: Alignment.bottomCenter,
              offset: const Offset(0, _dockFab / 2),
              child: SizedBox(
                width: _boxW,
                height: _boxH,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Builder(
                        builder: (_) {
                          final (kind, label, icon, color, dx, dy) = items[i];
                          final start = i * .1,
                              end = math.min(1.0, .62 + i * .1);
                          final local = ((t - start) / (end - start)).clamp(
                            0.0,
                            1.0,
                          );
                          final e = anim.status == AnimationStatus.reverse
                              ? Curves.easeIn.transform(local)
                              : Curves.easeOutBack.transform(local);
                          return Positioned(
                            left: fx + dx * e - 45,
                            top: fy + dy * e - 28,
                            child: Opacity(
                              opacity: Curves.easeOut.transform(local),
                              child: Transform.scale(
                                scale: .3 + .7 * e,
                                child: _FanAction(
                                  label: label,
                                  icon: icon,
                                  color: color,
                                  onTap: () => onPick(kind),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    if (tip)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: -24,
                        child: Opacity(
                          opacity: Curves.easeOut.transform(t),
                          child: const Text(
                            'Tips: tahan tombol + untuk catat cepat lewat teks',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      left: fx - _dockFab / 2,
                      top: fy - _dockFab / 2,
                      child: fab,
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _FanAction extends StatelessWidget {
  const _FanAction({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Catat ${label.toLowerCase()}',
    excludeSemantics: true,
    child: Pressable(
      onTap: onTap,
      child: SizedBox(
        width: 90,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .25),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Icon(icon, color: Colors.white, size: 24),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Bar membulat dengan punuk halus di tengah tepi atas, tempat tombol tambah
/// duduk.
class _DockPainter extends CustomPainter {
  _DockPainter({
    required this.fill,
    required this.stroke,
    required this.shadow,
  });
  final Color fill, stroke, shadow;

  static const _corner = 22.0, _hump = 24.0, _half = 74.0, _ctrl = 40.0;

  Path _path(Size s) {
    final w = s.width, h = s.height, r = _corner, cx = w / 2;
    return Path()
      ..moveTo(0, r)
      ..arcToPoint(Offset(r, 0), radius: const Radius.circular(_corner))
      ..lineTo(cx - _half, 0)
      ..cubicTo(cx - _ctrl, 0, cx - _ctrl, -_hump, cx, -_hump)
      ..cubicTo(cx + _ctrl, -_hump, cx + _ctrl, 0, cx + _half, 0)
      ..lineTo(w - r, 0)
      ..arcToPoint(Offset(w, r), radius: const Radius.circular(_corner))
      ..lineTo(w, h - r)
      ..arcToPoint(Offset(w - r, h), radius: const Radius.circular(_corner))
      ..lineTo(r, h)
      ..arcToPoint(Offset(0, h - r), radius: const Radius.circular(_corner))
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _path(size);
    canvas.drawShadow(path.shift(const Offset(0, 2)), shadow, 12, false);
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_DockPainter o) =>
      o.fill != fill || o.stroke != stroke || o.shadow != shadow;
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

/// Gelembung petunjuk kecil yang mengambang naik-turun pelan.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.text, required this.calm});
  final String text;
  final bool calm;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final bubble = DecoratedBox(
      decoration: BoxDecoration(
        color: c.ink,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          text,
          style: TextStyle(
            color: c.bg,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
    if (calm) return bubble;
    return bubble
        .animate(onPlay: (a) => a.repeat(reverse: true))
        .moveY(begin: 0, end: -4, duration: 900.ms, curve: Curves.easeInOut);
  }
}
