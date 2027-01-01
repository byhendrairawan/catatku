import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../core/icon_paint.dart';
import '../core/look.dart';
import '../core/ph.dart';
import '../core/scope.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../domain/bank_notice.dart';
import '../domain/reminders.dart';
import '../platform/attach.dart' show lostScan;
import '../platform/home_widget.dart';
import '../platform/incoming.dart';
import '../platform/notify.dart';
import '../platform/ocr.dart';
import '../platform/services.dart' show rescheduleReminders;
import 'screens/accounts_screen.dart';
import 'screens/history_screen.dart';
import 'screens/onboarding.dart';
import 'sheets/assistant_sheet.dart';
import 'sheets/profile.dart';
import 'screens/plan_screen.dart';
import 'screens/records_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/stats_screen.dart';
import 'sheets/bank_sheet.dart';
import 'sheets/quick_entry_sheet.dart';
import 'sheets/game.dart';
import 'sheets/notice_open.dart';
import 'sheets/shortcut_sheet.dart';
import 'sheets/txn_editor.dart';
import 'sheets/user_profile_sheet.dart';
import 'sheets/voice_sheet.dart';
import 'widgets/common.dart';
import 'widgets/lock_gate.dart';
import 'widgets/painting.dart';

part 'desktop_nav.dart';
part 'nav_motion.dart';
part 'tab_stack.dart';

class _Tab {
  const _Tab(this.label, this.art);

  /// Nama tab dan kunci ikonnya di paket ikon tema.
  final String label, art;
}

const _tabs = [
  _Tab('Beranda', 'home'),
  _Tab('Statistik', 'pie'),
  _Tab('Rencana', 'target'),
  _Tab('Dompet', 'wallet'),
  _Tab('Pengaturan', 'gear'),
];

/// Kerangka responsif: kapsul mengambang di bawah untuk HP, kapsul tegak di
/// kiri untuk tablet dan web, menu samping penuh untuk aplikasi Windows dan
/// Linux, dan pintasan keyboard N, Q, A, 1–5.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => ShellState();

  /// Pindah tab dari layar mana pun (mis. tombol pengaturan di Beranda).
  static void goTo(BuildContext context, int tab) =>
      context.findAncestorStateOfType<ShellState>()?.go(tab);
}

class ShellState extends State<Shell> {
  int tab = 0;

  @override
  void initState() {
    super.initState();
    _repo = AppScope.read(context)..addListener(_onRepo);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onRepo());
    listenHomeWidget(_fromWidget);
    Notifier.onOpen(_fromNotice);
    listenShare(_fromShare);
    unawaited(_takeLostScan());
    // Notifikasi bank dititipkan ke layanan Android selagi Celengin tertutup.
    _life = AppLifecycleListener(onResume: _takeBank);
    _takeBank();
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

  /// Dibuka dari widget layar utama atau pintasan ikon: catatku://catat membuka
  /// layar catat, `?jenis=` memilih isinya (keluar, masuk, struk, atau suara).
  void _fromWidget(Uri uri) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Widget target dan anggaran membuka tab Rencana.
      if (uri.host == 'rencana') return go(2);
      go(0);
      if (uri.host != 'catat') return;
      final what = uri.queryParameters['jenis'];
      LockGate.whenUnlocked(() {
        if (!mounted) return;
        if (what == 'suara') return unawaited(openVoice(context));
        openTxnEditor(
          context,
          kind: what == 'masuk' ? TxKind.income : TxKind.expense,
          scan: what == 'struk' && ocrSupported,
        );
      });
    });
  }

  /// Notifikasi yang diketuk membuka hal yang diingatkan, setelah kuncinya
  /// dibuka. Tombol "Ingatkan besok" tidak membuka apa-apa, jadi tidak
  /// menunggu kuncinya.
  void _fromNotice(String tag) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || onboarding) return;
      final (action, key) = NoticeAction.read(tag);
      if (action == NoticeAction.snooze) {
        final r = context.repo;
        r.settings.snoozed = snooze(r.settings.snoozed, key, DateTime.now());
        unawaited(r.saveSettings().then((_) => rescheduleReminders(r)));
        LockGate.whenUnlocked(() {
          if (mounted) toast(context, 'Diingatkan lagi besok pukul 09.00');
        }, notice: true);
        return;
      }
      if (action == NoticeAction.free) {
        // Harinya diambil dari kuncinya: notifikasi kemarin bisa baru ditekan
        // hari ini.
        final r = context.repo;
        unawaited(r.setFreeDay(keyDay(key) ?? DateTime.now(), true));
        LockGate.whenUnlocked(() {
          if (mounted) toast(context, 'Ditandai tidak belanja');
        }, notice: true);
        return;
      }
      LockGate.whenUnlocked(() {
        if (mounted) openNotice(context, key, paid: action != null);
      });
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Foto atau teks dari menu Bagikan aplikasi lain.
  Future<void> _takeLostScan() async {
    try {
      final photo = await lostScan();
      if (photo != null) _fromShare((image: photo, text: null));
    } catch (e) {
      debugPrint('Foto struk: $e');
    }
  }

  void _fromShare(SharedItem item) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || onboarding) return;
      LockGate.whenUnlocked(() {
        if (mounted) openShared(context, item);
      });
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  late final AppLifecycleListener _life;
  void _takeBank() {
    // Data dihapus dari perangkat ini: layanannya ikut dimatikan.
    if (!_repo.settings.bankOn) {
      unawaited(BankNotices.setOn(false));
      return;
    }
    unawaited(takeBankNotices(_repo).then(_tellBank));
  }

  /// Memberi tahu yang dicatat tanpa bertanya, setelah kuncinya dibuka.
  void _tellBank(List<Txn> saved) {
    if (saved.isEmpty || !mounted) return;
    LockGate.whenUnlocked(() {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              saved.length == 1
                  ? '1 transaksi bank dicatat otomatis'
                  : '${saved.length} transaksi bank dicatat otomatis',
            ),
            action: SnackBarAction(
              label: 'Lihat',
              onPressed: () => openBankInbox(context),
            ),
          ),
        );
    }, notice: true);
  }

  @override
  void dispose() {
    _life.dispose();
    _achTimer?.cancel();
    _repo.removeListener(_onRepo);
    _focus.dispose();
    super.dispose();
  }

  Timer? _achTimer;
  List<Object>? _achData;
  int _achDay = 0;
  late final Repository _repo;

  /// Periksa lencana/tantangan baru sesaat setelah data berubah.
  void _onRepo() {
    _achTimer?.cancel();
    _achTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted && !LockGate.isLocked && !onboarding) {
        // Mengubah setelan saja tidak mengubah lencana: daftar datanya tetap
        // yang sama, jadi tidak perlu menyisir semua catatan lagi.
        final r = context.repo;
        // Hari ikut dibandingkan: tantangan bisa berhasil saat periodenya
        // berakhir walau tidak ada catatan baru.
        final now = DateTime.now();
        final day = now.year * 10000 + now.month * 100 + now.day;
        final data = [r.allTxns, r.goals, r.debts, r.challenges, r.freeDays];
        final last = _achData;
        if (last != null &&
            _achDay == day &&
            [for (var i = 0; i < data.length; i++) identical(last[i], data[i])]
                .every((x) => x)) {
          return;
        }
        _achDay = day;
        _achData = data;
        checkAchievements(context);
      }
    });
  }

  final _stack = GlobalKey<_TabStackState>();

  /// Titik fokus kerangka, tempat pintasan keyboard didengarkan.
  final _focus = FocusNode(debugLabel: 'Shell');

  Widget _page(int tab) => switch (tab) {
    0 => const RecordsScreen(),
    1 => const StatsScreen(),
    2 => const PlanScreen(),
    3 => const AccountsScreen(),
    _ => const SettingsScreen(),
  };

  void go(int i) {
    if (i == tab) {
      _stack.currentState?.toTop();
      return;
    }
    haptic(context);
    // Kolom yang tadi diketik ikut tersembunyi bersama tabnya; kembalikan
    // fokus ke kerangka supaya pintasan keyboard tetap bekerja.
    if (ModalRoute.isCurrentOf(context) ?? true) {
      final focus = FocusManager.instance.primaryFocus?.context;
      if (!_focus.hasFocus ||
          focus?.findAncestorWidgetOfExactType<_KeptTab>() != null) {
        _focus.requestFocus();
      }
    }
    setState(() => tab = i);
  }

  /// Ctrl+N, Ctrl+F, F1, dan pintasan satu tombol (Q, A, N, /, 1-5). Saat mengetik di kolom teks, huruf
  /// dan angkanya milik kolom itu, bukan pintasan.
  KeyEventResult _onKey(FocusNode n, KeyEvent e) {
    final k = HardwareKeyboard.instance;
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.f1) {
      openShortcuts(context);
      return KeyEventResult.handled;
    }
    // Pintasan baku aplikasi desktop; di peramban milik perambannya.
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    if (!kIsWeb &&
        (mac ? k.isMetaPressed : k.isControlPressed) &&
        !k.isAltPressed &&
        !k.isShiftPressed) {
      if (e.logicalKey == LogicalKeyboardKey.keyN) {
        openTxnEditor(context);
        return KeyEventResult.handled;
      }
      if (e.logicalKey == LogicalKeyboardKey.keyF) {
        openHistory(context, find: true);
        return KeyEventResult.handled;
      }
    }
    final focus = FocusManager.instance.primaryFocus?.context;
    if (k.isControlPressed ||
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
    } else if (e.logicalKey == LogicalKeyboardKey.slash) {
      openHistory(context, find: true);
    } else if (digit >= 0 && digit < _tabs.length) {
      go(digit);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.data),
      child: onboarding ? OnboardingScreen(onDone: _finishOnboarding) : _home(),
    );
  }

  Widget _home() {
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: _Frame(tab: tab, onTab: go, page: _page, stack: _stack),
    );
  }
}

Widget _bottomBar(BuildContext context, int tab, ValueChanged<int> go) => Theme(
  data: _tabTheme(context, tab),
  child: _BottomBar(
    tab: tab,
    onTab: go,
    dock: _themeOf(context, tab, dock: true).extension<AppColors>()!,
  ),
);

/// Tema untuk satu tab: warna pilihan pengguna di Beranda, warna khas tab di
/// tempat lain (bisa dimatikan di Pengaturan).
ThemeData _tabTheme(BuildContext context, int tab) {
  final s = context.repo.settings;
  final base = Theme.of(context);
  if (!s.tabColors) return base;
  if (tab < 1 || tab > 3) return base;
  return _themeOf(context, tab);
}

ThemeData _themeOf(BuildContext context, int tab, {bool dock = false}) {
  final s = context.repo.settings;
  final b = Theme.of(context).brightness;
  return buildTheme(
    b,
    palette: s.palette,
    amoled: s.amoled && b == Brightness.dark,
    tab: s.tabColors ? tab : 0,
    dock: dock,
  );
}

/// Bidang kapsul navigasi, dipakai di bawah (HP) dan di kiri (layar lebar).
ShapeDecoration _capsule(AppColors c) => ShapeDecoration(
  color: c.surface,
  shape: StadiumBorder(side: BorderSide(color: c.look.edge(c))),
  shadows: [
    BoxShadow(
      color: Colors.black.withValues(alpha: c.dark ? .4 : .13),
      blurRadius: 22,
      offset: const Offset(0, 8),
    ),
  ],
);

/// Warna bidang dan tulisan tab yang sedang dibuka.
(Color, Color) _picked(AppColors c) => (c.look.pick, c.look.onPick);

/// Ikon satu tab dari paket ikon tema: terisi saat dibuka, garis saat tidak.
class _NavIcon extends StatelessWidget {
  const _NavIcon({
    required this.index,
    required this.on,
    required this.dock,
    required this.size,
  });
  final int index;
  final bool on;
  final AppColors dock;

  /// Garis tengah bulatan tab yang dibuka.
  final double size;
  @override
  Widget build(BuildContext context) {
    final t = _tabs[index];
    return on
        ? ArtIcon(t.art, size: size * .84, color: dock.look.onPick)
        : ArtIcon(t.art, size: 25, color: dock.mute, line: true);
  }
}

/// Nama tab. Pembesaran huruf dibatasi supaya ikon dan nama tetap muat walau
/// huruf sistem diperbesar (seperti NavigationBar).
class _NavLabel extends StatelessWidget {
  const _NavLabel(this.index, {required this.color, required this.size});
  final int index;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.1,
    child: Text(
      _tabs[index].label,
      maxLines: 1,
      softWrap: false,
      style: TextStyle(
        fontSize: size,
        height: 1.2,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    ),
  );
}

/// Navigasi layar lebar di tablet dan web: kapsul tegak yang mengambang di kiri, tombol catat di
/// bawahnya, dan Pengaturan di kaki layar.
class _SideBar extends StatelessWidget {
  const _SideBar({required this.tab, required this.onTab, required this.dock});
  final int tab;
  final ValueChanged<int> onTab;

  /// Warna kapsul; latarnya memakai warna halaman.
  final AppColors dock;
  static const _w = 68.0, _h = 56.0, _openH = 84.0;

  @override
  Widget build(BuildContext context) => _NavMotion(
    tab: tab,
    dock: dock,
    builder: (context, nav) => _bar(context, nav),
  );

  Widget _bar(BuildContext context, _NavPose nav) {
    final dock = nav.dock;
    final (fill, ink) = _picked(dock);

    Widget item(int i) {
      final open = nav.open[i];
      final foot = i == 4;
      return Tooltip(
        message: '${_tabs[i].label}  (${i + 1})',
        excludeFromSemantics: true,
        child: Semantics(
          selected: i == tab,
          button: true,
          label: _tabs[i].label,
          excludeSemantics: true,
          onTap: () => onTab(i),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => onTab(i),
              child: SizedBox(
                width: _w,
                height: foot ? 52 : _h + (_openH - _h) * open,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _MorphIcon(
                          index: i,
                          open: open,
                          dock: dock,
                          size: foot ? 34 : 38,
                        ),
                        if (!foot && open > 0)
                          _Unfold(
                            open: open,
                            axis: Axis.vertical,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: _NavLabel(i, color: ink, size: 12),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final bar = SafeArea(
      right: false,
      child: CustomScrollView(
        // Bayangan kapsul tidak terpotong di tepinya.
        clipBehavior: Clip.none,
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 12, 18),
              child: Column(
                children: [
                  const BrandMark(size: 42),
                  const SizedBox(height: 18),
                  DecoratedBox(
                    decoration: _capsule(dock),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Stack(
                        children: [
                          Positioned(
                            top: nav.at * _h,
                            width: _w,
                            height: _openH,
                            child: _NavPill(fill, opacity: nav.shown),
                          ),
                          Column(
                            children: [for (var i = 0; i < 4; i++) item(i)],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Tooltip(
                    message: 'Catat transaksi  (N)',
                    excludeFromSemantics: true,
                    child: _AddButton(
                      hint: 'Tahan untuk catat cepat',
                      onTap: () => openTxnEditor(context),
                      onLongPress: () => openQuickEntry(context),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Spacer(),
                  DecoratedBox(
                    decoration: _capsule(dock),
                    child: SizedBox(
                      width: 52,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: _NavPill(fill, opacity: nav.open[4]),
                          ),
                          item(4),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return SizedBox(width: _railW, child: bar);
  }
}

/// Navigasi bawah "kapsul": bar mengambang yang hanya menamai tab yang sedang
/// dibuka, dengan tombol tambah bundar di kanannya. Ketuk tombol itu untuk
/// membuka menu catat (pengeluaran, pemasukan, transfer); tahan untuk catat
/// cepat.
class _BottomBar extends StatefulWidget {
  const _BottomBar({
    required this.tab,
    required this.onTab,
    required this.dock,
  });

  /// Warna kapsul; tombol dan menu catat tetap memakai warna halaman.
  final AppColors dock;
  final int tab;
  final ValueChanged<int> onTab;
  @override
  State<_BottomBar> createState() => _BottomBarState();
}

const _navH = 64.0, _railW = 108.0;

class _BottomBarState extends State<_BottomBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fan =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 460),
        reverseDuration: const Duration(milliseconds: 220),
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

  /// Sudah pernah mencatat sendiri; data contoh tidak dihitung.
  bool get _recorded =>
      AppScope.maybeRepo(context)?.allTxns
          .any((t) => t.extra['sample'] != true) ??
      false;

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
    final page = context.c;
    final calm = MediaQuery.disableAnimationsOf(context);
    final compact = MediaQuery.sizeOf(context).width < 380;
    final side = compact ? 12.0 : 16.0;

    Widget tabItem(_NavPose nav, int i, double width, bool stacked) {
      final on = i == widget.tab;
      final open = nav.open[i];
      final ink = _picked(nav.dock).$2;
      void tap() {
        if (!on) HapticFeedback.selectionClick();
        widget.onTab(i);
      }

      return Semantics(
        selected: on,
        button: true,
        label: _tabs[i].label,
        excludeSemantics: true,
        onTap: tap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: tap,
          child: Container(
            width: width,
            height: 50,
            padding: EdgeInsets.symmetric(horizontal: 6 * open),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Flex(
                // HP sangat sempit: nama di bawah ikon.
                direction: stacked ? Axis.vertical : Axis.horizontal,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _MorphIcon(
                    index: i,
                    open: open,
                    dock: nav.dock,
                    size: stacked
                        ? 26
                        : compact
                        ? 30
                        : 34,
                  ),
                  if (open > 0)
                    _Unfold(
                      open: open,
                      axis: stacked ? Axis.vertical : Axis.horizontal,
                      child: Padding(
                        padding: stacked
                            ? const EdgeInsets.only(top: 2)
                            : const EdgeInsets.only(left: 6, right: 4),
                        child: _NavLabel(
                          i,
                          color: ink,
                          size: stacked
                              ? 12
                              : compact
                              ? 13
                              : 14,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final tabs = _NavMotion(
      tab: widget.tab,
      dock: widget.dock,
      builder: (context, nav) => Container(
        height: _navH,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: _capsule(nav.dock),
        child: LayoutBuilder(
          builder: (context, box) {
            const small = 48.0;
            final w = box.maxWidth, wide = w - small * 3;
            // Di Pengaturan tidak ada tab yang terbuka: keempatnya sama
            // lebar. Selama bergerak jumlah lebarnya selalu tepat [w].
            final some = nav.shown;
            final rest = w / 4 + (small - w / 4) * some;
            return Stack(
              alignment: Alignment.centerLeft,
              children: [
                Positioned(
                  left: nav.at * small,
                  width: wide,
                  height: 50,
                  child: _NavPill(_picked(nav.dock).$1, opacity: some),
                ),
                OverflowBox(
                  // Pembulatan pecahan bisa lebih sehelai rambut dari [w].
                  maxWidth: double.infinity,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < 4; i++)
                        tabItem(
                          nav,
                          i,
                          rest + (wide - small) * nav.open[i],
                          wide < 100,
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );

    return PopScope(
      canPop: !_open,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (_) => _AddMenu(
          anim: _fan,
          link: _link,
          onClose: _close,
          onPick: _pick,
          tip: _tip,
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(side, 0, side, 12),
            child: SizedBox(
              height: _navH,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Isi halaman memudar di balik kapsul, supaya tidak ada
                  // potongan teks di sela kapsul dan tombol tambah.
                  Positioned(
                    left: -side,
                    right: -side,
                    top: -20,
                    bottom: -12 - MediaQuery.paddingOf(context).bottom,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0, .45, 1],
                            colors: [
                              page.bg.withValues(alpha: 0),
                              page.bg.withValues(alpha: .88),
                              page.bg,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(child: RepaintBoundary(child: tabs)),
                      SizedBox(width: compact ? 8 : 10),
                      CompositedTransformTarget(
                        link: _link,
                        child: _AddButton(
                          anim: _fan,
                          hint:
                              'Ketuk untuk memilih jenis, tahan untuk catat '
                              'cepat',
                          onTap: _toggle,
                          onLongPress: () {
                            _close();
                            openQuickEntry(context);
                          },
                        ),
                      ),
                    ],
                  ),
                  // Pengguna baru: tunjukkan tempat mencatat sampai menu
                  // pertama kali dibuka. Cukup di Beranda, sebelum catatan
                  // pertama, dan dengan huruf biasa, supaya isinya tidak tertutup.
                  if (widget.tab == 0 &&
                      _opens == 0 &&
                      !isBigText(context) &&
                      // Beranda kosong sudah punya tombol catat sendiri.
                      (AppScope.maybeRepo(context)?.hasSamples ?? false) &&
                      !_recorded &&
                      (AppScope.maybeRepo(context)?.settings.onboarded ??
                          false))
                    Positioned(
                      top: -40,
                      right: 0,
                      child: IgnorePointer(
                        child: _Bubble(
                          text: 'Ketuk + untuk mencatat',
                          calm: calm,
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

/// Tombol catat bundar; ikon + berputar jadi × saat menu catat terbuka.
class _AddButton extends StatelessWidget {
  const _AddButton({
    this.anim = kAlwaysDismissedAnimation,
    required this.onTap,
    this.onLongPress,
    this.hint,
  });
  final Animation<double> anim;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final String? hint;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      label: 'Catat transaksi',
      hint: hint,
      excludeSemantics: true,
      onTap: onTap,
      onLongPress: onLongPress,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Pressable(
          onTap: onTap,
          child: Container(
            width: _navH,
            height: _navH,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c.look.pick,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .25),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: AnimatedBuilder(
              animation: anim,
              builder: (_, child) => Transform.rotate(
                angle: Motion.curve.transform(anim.value) * math.pi / 4,
                child: child,
              ),
              child: Icon(PhB.plus, color: c.look.onPick, size: 26),
            ),
          ),
        ),
      ),
    );
  }
}

/// Menu catat di atas tombol tambah: layar diredupkan, tiga jenis transaksi
/// muncul satu per satu ke atas. Pengeluaran paling dekat dengan ibu jari.
class _AddMenu extends StatelessWidget {
  const _AddMenu({
    required this.anim,
    required this.link,
    required this.onClose,
    required this.onPick,
    this.tip = false,
  });
  final Animation<double> anim;
  final LayerLink link;
  final VoidCallback onClose;
  final ValueChanged<TxKind> onPick;

  /// Tampilkan petunjuk "tahan + untuk catat cepat".
  final bool tip;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final items = [
      (
        TxKind.transfer,
        'Transfer',
        PhB.arrowsLeftRight,
        const Color(0xFF2563EB),
      ),
      (TxKind.income, 'Pemasukan', PhB.arrowDownLeft, c.income),
      (TxKind.expense, 'Pengeluaran', PhB.arrowUpRight, c.expense),
    ];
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
              targetAnchor: Alignment.bottomRight,
              followerAnchor: Alignment.bottomRight,
              child: SizedBox(
                width: MediaQuery.sizeOf(context).width - 32,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (tip)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Opacity(
                          opacity: Curves.easeOut.transform(t),
                          child: const Text(
                            'Tips: tahan tombol + untuk catat cepat lewat teks',
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    for (final (i, (kind, label, icon, color)) in items.indexed)
                      _step(
                        t,
                        // Yang paling dekat dengan tombol muncul lebih dulu.
                        items.length - 1 - i,
                        _MenuAction(
                          label: label,
                          icon: icon,
                          color: color,
                          onTap: () => onPick(kind),
                        ),
                      ),
                    _AddButton(anim: anim, onTap: onClose),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _step(double t, int order, Widget child) {
    final start = order * .14;
    final e = Motion.curve.transform(
      ((t - start) / (.72 - start + order * .14)).clamp(0.0, 1.0),
    );
    return Opacity(
      opacity: e,
      child: Transform.translate(
        offset: Offset(0, 28 * (1 - e)),
        child: Transform.scale(
          scale: .9 + .1 * e,
          alignment: Alignment.bottomRight,
          child: child,
        ),
      ),
    );
  }
}

class _MenuAction extends StatelessWidget {
  const _MenuAction({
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
    onTap: onTap,
    child: Pressable(
      onTap: onTap,
      child: Padding(
        // Bulatannya sejajar dengan pusat tombol tambah.
        padding: const EdgeInsets.only(right: (_navH - 54) / 2, bottom: 14),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
              ),
            ),
            const SizedBox(width: 14),
            Container(
              width: 54,
              height: 54,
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
          ],
        ),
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
      decoration: BoxDecoration(color: c.ink, borderRadius: context.look.small),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          text,
          style: TextStyle(
            color: c.bg,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
    if (calm) return bubble;
    return bubble
        .animate(onPlay: (a) => a.repeat(reverse: true, count: 6))
        .moveY(begin: 0, end: -4, duration: 900.ms, curve: Curves.easeInOut);
  }
}
