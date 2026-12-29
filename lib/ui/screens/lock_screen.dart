import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../domain/outfit.dart';
import '../../platform/biometric.dart';
import '../widgets/common.dart';
import '../widgets/guard.dart';
import '../widgets/live_cover.dart';
import '../widgets/painting.dart';
import '../widgets/pin_pad.dart';

/// Layar kunci: lukisan tema, sampul buku dengan jam dan salam, dan Cipi yang
/// menjaga catatannya.
///
/// Siapa saja bisa melihat layar ini, jadi tidak boleh ada nama, nominal,
/// catatan, atau tanggal lahir di sini.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.onUnlock});
  final VoidCallback onUnlock;
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen>
    with SingleTickerProviderStateMixin {
  String a = '';
  Timer? _tick;
  late DateTime _now = LiveCover.clock();
  bool _wrong = false, _open = false, _asking = false;
  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void initState() {
    super.initState();
    final r = AppScope.read(context);
    // Jam di sampul, dan hitung mundur saat harus menunggu.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      final now = LiveCover.clock();
      if (now.minute != _now.minute ||
          now.hour != _now.hour ||
          now.day != _now.day ||
          PinGuard(r).waitUntil != null) {
        setState(() => _now = now);
      }
    });
    HardwareKeyboard.instance.addHandler(_onKey);
    if (r.settings.biometric) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _bio());
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _tick?.cancel();
    _shake.dispose();
    super.dispose();
  }

  Future<void> _bio() async {
    if (_asking) return;
    _asking = true;
    final ok = await Biometric.authenticate();
    _asking = false;
    // PIN bisa sudah dimasukkan selagi dialog sidik jari terbuka.
    if (ok && mounted) _unlock();
  }

  void _unlock() {
    if (_open) return;
    setState(() => _open = true);
    widget.onUnlock();
  }

  static final _numpad = {
    LogicalKeyboardKey.numpad0: '0',
    LogicalKeyboardKey.numpad1: '1',
    LogicalKeyboardKey.numpad2: '2',
    LogicalKeyboardKey.numpad3: '3',
    LogicalKeyboardKey.numpad4: '4',
    LogicalKeyboardKey.numpad5: '5',
    LogicalKeyboardKey.numpad6: '6',
    LogicalKeyboardKey.numpad7: '7',
    LogicalKeyboardKey.numpad8: '8',
    LogicalKeyboardKey.numpad9: '9',
  };

  /// Keyboard laptop: angka mengisi, Backspace menghapus. Dibaca langsung dari
  /// papan ketik supaya tidak bergantung pada fokus yang ditinggalkan layar di
  /// bawahnya.
  bool _onKey(KeyEvent e) {
    if (_open || e is! KeyDownEvent) return false;
    final kb = HardwareKeyboard.instance;
    if (kb.isControlPressed || kb.isMetaPressed || kb.isAltPressed) {
      return false;
    }
    if (e.logicalKey == LogicalKeyboardKey.backspace) {
      _enter(PinPad.next(a, null));
      return true;
    }
    final k = _numpad[e.logicalKey] ?? e.character;
    if (k == null || k.length != 1 || !'0123456789'.contains(k)) return false;
    _enter(PinPad.next(a, k));
    return true;
  }

  void _enter(String v) {
    final g = PinGuard(context.repo);
    if (_open || g.remaining() != null) return;
    if (v.length < 4) {
      setState(() {
        a = v;
        if (v.isNotEmpty) _wrong = false;
      });
    } else if (g.check(v)) {
      a = v;
      _unlock();
    } else {
      setState(() {
        a = '';
        _wrong = true;
      });
      haptic(context);
      if (!MediaQuery.disableAnimationsOf(context)) _shake.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      backgroundColor: c.bg,
      body: PaintedPage(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final h = box.maxHeight;
              // Jendela pendek: sampul di samping. HP pendek: tanpa sampul,
              // supaya semua angka terlihat tanpa menggulir.
              final side = box.maxWidth >= 700 && h < 720;
              final bare = !side && h < 660;
              // Monitor lebar: semuanya sedikit lebih besar.
              final big = box.maxWidth >= 1000 && h >= 860;
              final cover = _Cover(
                _now,
                height: big
                    ? 176
                    : side || h >= 780
                    ? 150
                    : 112,
              );
              final panel = _panel(
                context,
                keyHeight: big
                    ? 62
                    : h < 460
                    ? 42
                    : 55,
                keysWidth: big ? 340 : 280,
                pad: big
                    ? 26
                    : h < 460
                    ? 12
                    : 20,
              );
              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: side
                          ? 860
                          : big
                          ? 520
                          : 440,
                    ),
                    child: side
                        ? Row(
                            spacing: 20,
                            children: [
                              Expanded(child: cover),
                              SizedBox(width: 340, child: panel),
                            ],
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 14,
                            children: [if (!bare) cover, panel],
                          ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _panel(
    BuildContext context, {
    required double keyHeight,
    required double keysWidth,
    required double pad,
  }) {
    final c = context.c, r = context.repo;
    final g = PinGuard(r);
    final wait = _open ? null : g.remaining();
    final desktop = switch (defaultTargetPlatform) {
      TargetPlatform.windows ||
      TargetPlatform.linux ||
      TargetPlatform.macOS => true,
      _ => false,
    };
    final (mood, text) = switch ((_open, wait, _wrong)) {
      (true, _, _) => (Mood.celebrate, 'Selamat datang kembali'),
      (_, final w?, _) => (
        Mood.sleep,
        'Terlalu banyak PIN salah. ${waitText(w)}.',
      ),
      (_, _, true) => (
        Mood.think,
        'PIN salah. Sisa ${math.max(1, PinGuard.freeTries - g.fails)} kali '
            'sebelum harus menunggu.',
      ),
      _ => (
        a.isEmpty ? Mood.wave : Mood.happy,
        desktop
            ? 'Catatanmu terkunci. Bisa langsung ketik di keyboard.'
            : 'Catatanmu terkunci untuk privasi',
      ),
    };
    final alert = wait != null || _wrong && !_open;
    return AppCard(
      padding: EdgeInsets.all(pad),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Mascot(
                key: ValueKey(mood),
                mood: mood,
                size: 76,
                wear: wearToday(
                  r.settings.extra['cipi'],
                  publicSeason(r, _now),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Masukkan PIN',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 2),
                    // Selalu setinggi dua baris: tombolnya tidak bergeser saat
                    // pesannya berganti.
                    Stack(
                      children: [
                        const ExcludeSemantics(
                          child: Text('\n', style: TextStyle(fontSize: 14)),
                        ),
                        Semantics(
                          liveRegion: alert,
                          child: Text(
                            text,
                            style: TextStyle(
                              fontSize: 14,
                              color: alert ? c.expense : c.mute,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: pad * .8),
          AnimatedBuilder(
            animation: _shake,
            builder: (_, child) => Transform.translate(
              offset: Offset(
                math.sin(_shake.value * math.pi * 6) * 9 * (1 - _shake.value),
                0,
              ),
              child: child,
            ),
            child: PinPad(
              value: a,
              onChanged: _enter,
              enabled: wait == null,
              keyHeight: keyHeight,
              width: keysWidth,
              onBiometric: r.settings.biometric && Biometric.platformOk
                  ? _bio
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// Sampul buku dengan salam, jam, dan tanggal di sisi kirinya.
class _Cover extends StatelessWidget {
  const _Cover(this.now, {required this.height});
  final DateTime now;
  final double height;

  @override
  Widget build(BuildContext context) {
    Widget line(String s, TextStyle style) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(s, maxLines: 1, style: style),
    );
    return NotebookCover(
      vivid: true,
      birthday: false,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: FractionallySizedBox(
          widthFactor: .56,
          alignment: Alignment.centerLeft,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: line(
                  greeting(now),
                  context.look.title(
                    const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              Flexible(
                flex: 3,
                child: line(
                  ftime(now),
                  const TextStyle(
                    color: Colors.white,
                    fontSize: 64,
                    height: 1.15,
                    letterSpacing: -1,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Flexible(
                child: line(
                  fday(now),
                  const TextStyle(color: Colors.white, fontSize: 14),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
