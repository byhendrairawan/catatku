import 'dart:async';
import 'dart:math' as math;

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

/// Navigasi bawah mengambang: tab aktif "terangkat" ke gelembung bundar yang
/// duduk di lekukan bar dan meluncur saat pindah tab. Tombol tambah tetap di
/// tengah (ketuk = catat, tahan = catat cepat).
class _BottomBar extends StatefulWidget {
  const _BottomBar({required this.tab, required this.onTab});
  final int tab;
  final ValueChanged<int> onTab;
  @override
  State<_BottomBar> createState() => _BottomBarState();
}

class _BottomBarState extends State<_BottomBar> {
  // Urutan slot: Beranda, Statistik, [tambah], Rencana, Dompet.
  static const _slots = 5, _add = 2;
  static const _barH = 66.0, _lift = 26.0, _bubble = 26.0, _gap = 6.0;

  /// Slot terakhir yang punya gelembung; dipakai saat tab aktif tidak ada di
  /// bar (Pengaturan) supaya gelembung mengecil di tempat, tidak melompat.
  int _last = 0;

  int? _slotOf(int tab) => tab < 2 ? tab : (tab < 4 ? tab + 1 : null);

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final slot = _slotOf(widget.tab);
    if (slot != null) _last = slot;
    final calm = MediaQuery.disableAnimationsOf(context);
    final dur = calm ? Duration.zero : const Duration(milliseconds: 420);
    final active = slot == null ? null : _tabs[widget.tab];

    Widget tabItem(int i) {
      final t = _tabs[i];
      final on = i == widget.tab;
      return Expanded(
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
                const SizedBox(height: 13),
                AnimatedOpacity(
                  duration: Duration(milliseconds: calm ? 0 : 160),
                  opacity: on ? 0 : 1,
                  child: AnimatedSlide(
                    duration: dur,
                    curve: Curves.easeOutCubic,
                    offset: on ? const Offset(0, -.6) : Offset.zero,
                    child: Icon(t.icon, size: 24, color: c.mute),
                  ),
                ),
                const Spacer(),
                AnimatedDefaultTextStyle(
                  duration: Duration(milliseconds: calm ? 0 : 200),
                  style: TextStyle(
                    fontFamily: DefaultTextStyle.of(context).style.fontFamily,
                    fontSize: 11.5,
                    height: 1.2,
                    letterSpacing: on ? .1 : 0,
                    fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                    color: on ? c.ink : c.mute,
                  ),
                  child: Text(t.label, maxLines: 1),
                ),
                const SizedBox(height: 11),
              ],
            ),
          ),
        ),
      );
    }

    final addItem = Expanded(
      child: GestureDetector(
        onLongPress: () => openQuickEntry(context),
        child: Pressable(
          onTap: () => openTxnEditor(context),
          child: Semantics(
            button: true,
            label: 'Catat transaksi',
            excludeSemantics: true,
            child: Column(
              children: [
                const SizedBox(height: 9),
                Container(
                  width: 36,
                  height: 30,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [c.hero[1], c.hero[2]],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: c.hero[1].withValues(alpha: .3),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(PhB.plus, color: Colors.white, size: 18),
                ),
                const Spacer(),
                Text(
                  'Catat',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: c.mute,
                  ),
                ),
                const SizedBox(height: 11),
              ],
            ),
          ),
        ),
      ),
    );

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: SizedBox(
          height: _barH + _lift,
          child: LayoutBuilder(
            builder: (context, box) {
              final w = box.maxWidth / _slots;
              return TweenAnimationBuilder<double>(
                tween: Tween(end: slot == null ? 0 : 1),
                duration: Duration(milliseconds: calm ? 0 : 260),
                curve: Curves.easeOut,
                builder: (context, show, _) => TweenAnimationBuilder<double>(
                  tween: Tween(end: _last.toDouble()),
                  duration: dur,
                  curve: Curves.easeOutBack,
                  builder: (context, pos, _) {
                    final cx = w * (pos + .5);
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          top: _lift,
                          child: CustomPaint(
                            painter: _NotchedBarPainter(
                              cx: cx,
                              radius: (_bubble + _gap) * show,
                              fill: c.surface,
                              ring: Color.lerp(c.surface, c.brand, show)!,
                              stroke: c.line.withValues(alpha: c.dark ? 1 : .6),
                              shadow: Colors.black.withValues(
                                alpha: c.dark ? .5 : .12,
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          top: _lift,
                          child: Row(
                            children: [
                              for (var s = 0; s < _slots; s++)
                                s == _add
                                    ? addItem
                                    : tabItem(s < _add ? s : s - 1),
                            ],
                          ),
                        ),
                        Positioned(
                          left: cx - _bubble,
                          top: _lift - _bubble + 2,
                          child: IgnorePointer(
                            child: Transform.scale(
                              scale: show,
                              child: _Bubble(
                                size: _bubble * 2,
                                icon:
                                    (active ??
                                            _tabs[_last < 2
                                                ? _last
                                                : _last - 1])
                                        .active,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Gelembung tab aktif: lingkaran putih dengan ikon terisi di atas latar
/// warna merek yang lembut.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.size, required this.icon});
  final double size;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: c.surface,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: c.brand.withValues(alpha: c.dark ? .35 : .22),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, color: c.brandSoft),
        child: AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          transitionBuilder: (ch, a) => ScaleTransition(
            scale: Tween(begin: .6, end: 1.0).animate(a),
            child: FadeTransition(opacity: a, child: ch),
          ),
          child: Icon(icon, key: ValueKey(icon), size: 24, color: c.brand),
        ),
      ),
    );
  }
}

/// Bar membulat dengan lekukan setengah lingkaran di tepi atas pada `cx`.
/// Sudut lekukan dihaluskan supaya tidak tajam.
class _NotchedBarPainter extends CustomPainter {
  _NotchedBarPainter({
    required this.cx,
    required this.radius,
    required this.fill,
    required this.ring,
    required this.stroke,
    required this.shadow,
  });
  final double cx, radius;
  final Color fill, ring, stroke, shadow;

  static const _corner = 24.0, _shoulder = 12.0, _centerY = 2.0;

  Path _path(Size s, {bool notch = true}) {
    final r = _corner, w = s.width;
    final cut = notch && radius > 1;
    final cy = _centerY;
    // Titik pada lingkaran lekukan, sedikit di bawah tepi atas, tempat bahu
    // melengkung bertemu busur.
    final dy = (cy + radius * .32).clamp(0.0, radius);
    final dx = math.sqrt(math.max(0, radius * radius - (dy - cy) * (dy - cy)));
    final sh = _shoulder * (radius / 32).clamp(0.0, 1.0);
    // Di tab paling pinggir bahu lekukan bisa masuk ke sudut bar: sudutnya
    // dipendekkan supaya garis tidak berbalik arah.
    final xl = cut ? (cx - dx - sh).clamp(2.0, r) : r;
    final xr = cut ? (cx + dx + sh).clamp(w - r, w - 2.0) : w - r;
    final p = Path()
      ..moveTo(0, r)
      ..quadraticBezierTo(0, 0, xl, 0);
    if (cut) {
      p
        ..lineTo(math.max(xl, cx - dx - sh), 0)
        ..quadraticBezierTo(cx - dx + 1, 0, cx - dx, dy);
      // Busur bawah lingkaran (lewat titik terendah), dari kiri ke kanan.
      final alpha = math.atan2(dy - cy, dx);
      p
        ..arcTo(
          Rect.fromCircle(center: Offset(cx, cy), radius: radius),
          math.pi - alpha,
          -(math.pi - 2 * alpha),
          false,
        )
        ..quadraticBezierTo(cx + dx - 1, 0, math.min(xr, cx + dx + sh), 0);
    }
    return p
      ..lineTo(xr, 0)
      ..quadraticBezierTo(w, 0, w, r)
      ..lineTo(w, s.height - r)
      ..quadraticBezierTo(w, s.height, w - r, s.height)
      ..lineTo(r, s.height)
      ..quadraticBezierTo(0, s.height, 0, s.height - r)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _path(size);
    final full = _path(size, notch: false);
    canvas.drawShadow(full.shift(const Offset(0, 2)), shadow, 12, false);
    // Celah lekukan diisi warna merek (seperti latar yang terlihat di
    // referensi) supaya isi halaman di belakang tidak mengintip.
    if (radius > 1) canvas.drawPath(full, Paint()..color = ring);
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
  bool shouldRepaint(_NotchedBarPainter o) =>
      o.cx != cx ||
      o.radius != radius ||
      o.fill != fill ||
      o.ring != ring ||
      o.stroke != stroke ||
      o.shadow != shadow;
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
