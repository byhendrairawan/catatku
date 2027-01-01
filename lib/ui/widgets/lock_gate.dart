import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/scope.dart';
import '../../data/repository.dart';
import '../screens/lock_screen.dart';
import '../sheets/update_sheet.dart' show appMessenger;
import 'guard.dart';
import 'motion.dart';

/// Navigator utama aplikasi (dipakai [LockGate] untuk menahan tombol kembali).
final appNavigator = GlobalKey<NavigatorState>();

/// Lama diam sebelum terkunci otomatis saat aplikasi tetap terbuka (minimal
/// 1 menit supaya tidak mengunci saat sedang membaca statistik).
Duration? idleLockAfter(int lockAfter, bool hasPin) => !hasPin || lockAfter < 0
    ? null
    : Duration(seconds: lockAfter < 60 ? 60 : lockAfter);

/// Kunci PIN di atas seluruh aplikasi.
///
/// Layar kunci dipasang di atas Navigator, bukan sebagai salah satu halamannya.
/// Dengan begitu tidak ada lembar atau halaman yang bisa muncul di atasnya
/// (mis. dari widget layar utama atau pemilih berkas yang baru selesai), dan
/// `Navigator.pop` dari proses yang masih berjalan tidak bisa menutupnya.
/// Isi yang terkunci tidak digambar, tidak bisa disentuh, tidak menerima
/// ketikan, dan tidak dibaca pembaca layar.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  static LockGateState? _current;

  /// true selama layar kunci tampil.
  static bool get isLocked => _current?.locked ?? false;

  /// Menjalankan [fn] sekarang, atau setelah kunci dibuka bila sedang terkunci.
  /// Hanya satu yang ditahan: yang terakhir diminta pengguna. Sekadar
  /// pemberitahuan ([notice]) tidak menggesernya.
  static void whenUnlocked(VoidCallback fn, {bool notice = false}) {
    final g = _current;
    if (g != null && g.locked) {
      if (!notice || g._pending == null) g._pending = fn;
    } else {
      fn();
    }
  }

  @override
  State<LockGate> createState() => LockGateState();
}

class LockGateState extends State<LockGate> with WidgetsBindingObserver {
  late final Repository _repo = AppScope.read(context);
  late bool locked = _repo.settings.pin.isNotEmpty;

  VoidCallback? _pending;
  FocusNode? _focus;
  Route<void>? _barrier;

  /// Kapan aplikasi ditinggal ke latar belakang. Dicatat dengan dua jam: jam
  /// dinding bisa dimundurkan orang, stopwatch bisa berhenti saat perangkat
  /// tidur. Salah satu saja lewat batas sudah cukup untuk mengunci.
  DateTime? _away;
  final _awayFor = Stopwatch();

  @override
  void initState() {
    super.initState();
    LockGate._current = this;
    WidgetsBinding.instance.addObserver(this);
    _repo.addListener(_syncPrivacy);
    _syncPrivacy();
  }

  @override
  void dispose() {
    if (LockGate._current == this) LockGate._current = null;
    WidgetsBinding.instance.removeObserver(this);
    _repo.removeListener(_syncPrivacy);
    super.dispose();
  }

  static const _privacy = MethodChannel('catatku/privacy');
  bool? _hidden;

  /// Android: isi aplikasi tidak tampil di daftar aplikasi terakhir selama PIN
  /// aktif (lihat CatatkuActivity.kt).
  void _syncPrivacy() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final hide = _repo.settings.pin.isNotEmpty;
    if (hide == _hidden) return;
    _hidden = hide;
    unawaited(
      _privacy
          .invokeMethod<void>('hideInRecents', hide)
          .catchError((Object e) => debugPrint('Privasi: $e')),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final after = _repo.settings.lockAfter;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_away != null) return;
      _away = DateTime.now();
      _awayFor
        ..reset()
        ..start();
      if (after == 0) lock();
    } else if (state == AppLifecycleState.resumed) {
      final away = _away;
      _away = null;
      _awayFor.stop();
      if (away == null || after < 0) return;
      final wall = DateTime.now().difference(away);
      if (wall.isNegative ||
          wall.inSeconds >= after ||
          _awayFor.elapsed.inSeconds >= after) {
        lock();
      }
    }
  }

  void _onIdle() {
    if (_repo.settings.lockAfter >= 0) lock();
  }

  /// Mengunci sekarang. Lembar yang terbuka beserta isiannya tetap ada di
  /// bawahnya.
  void lock() {
    if (!mounted || locked || _repo.settings.pin.isEmpty) return;
    resetConfirmGrace();
    _repo.lockBooks();
    _focus = FocusManager.instance.primaryFocus;
    appMessenger.currentState?.clearSnackBars();
    // Tombol kembali tidak boleh menutup lembar yang sedang tertutup kunci.
    final barrier = PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, _, _) =>
          const PopScope(canPop: false, child: SizedBox.shrink()),
    );
    _barrier = barrier;
    unawaited(appNavigator.currentState?.push(barrier));
    setState(() => locked = true);
  }

  void _unlock() {
    if (!mounted || !locked) return;
    final barrier = _barrier, focus = _focus, pending = _pending;
    _barrier = _focus = _pending = null;
    setState(() => locked = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (barrier != null && barrier.isActive) {
        barrier.navigator?.removeRoute(barrier);
      }
      if (focus?.context != null) focus!.requestFocus();
      pending?.call();
    });
  }

  @override
  Widget build(BuildContext context) => IdleWatcher(
    after: idleLockAfter(
      _repo.settings.lockAfter,
      _repo.settings.pin.isNotEmpty,
    ),
    onIdle: _onIdle,
    child: Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: locked,
          child: ExcludeFocus(excluding: locked, child: widget.child),
        ),
        // Mengunci seketika supaya isinya tidak sempat terlihat; membuka
        // kunci memudar pelan ke layar di bawahnya.
        AnimatedSwitcher(
          duration: Duration.zero,
          reverseDuration: Motion.of(context, Motion.page),
          layoutBuilder: (now, before) =>
              Stack(fit: StackFit.expand, children: [?now, ...before]),
          transitionBuilder: (child, anim) => AnimatedBuilder(
            animation: anim,
            builder: (_, child) {
              final leaving = anim.status == AnimationStatus.reverse;
              final t = Curves.easeOut.transform(anim.value);
              return IgnorePointer(
                ignoring: leaving,
                child: ExcludeSemantics(
                  excluding: leaving,
                  child: ExcludeFocus(
                    excluding: leaving,
                    child: Opacity(
                      opacity: t,
                      child: Transform.scale(
                        scale: 1.04 - .04 * t,
                        child: child,
                      ),
                    ),
                  ),
                ),
              );
            },
            child: child,
          ),
          child: locked
              ? LockScreen(onUnlock: _unlock)
              : const IgnorePointer(child: SizedBox.expand()),
        ),
      ],
    ),
  );
}
