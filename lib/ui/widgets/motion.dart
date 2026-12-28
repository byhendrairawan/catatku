import 'package:animations/animations.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'painting.dart';

/// Satu irama gerak untuk seluruh aplikasi, supaya semua transisi terasa
/// berasal dari satu tangan. Yang masuk mendarat pelan, yang pergi lebih cepat.
abstract final class Motion {
  /// Tekanan jari dan ikon kecil.
  static const quick = Duration(milliseconds: 160);

  /// Buka-tutup, geser penanda, baris daftar.
  static const base = Duration(milliseconds: 260);

  /// Pindah tab dan lembar yang naik.
  static const page = Duration(milliseconds: 340);

  /// Angka dan grafik yang berubah nilainya.
  static const data = Duration(milliseconds: 520);

  /// Mendarat pelan tanpa memantul.
  static const curve = Cubic(.22, .8, .24, 1);
  static const exit = Cubic(.4, 0, 1, 1);

  /// Nol saat pengguna meminta gerakan dikurangi.
  static Duration of(BuildContext context, Duration d) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : d;

  static const sheet = AnimationStyle(
    duration: Duration(milliseconds: 380),
    reverseDuration: Duration(milliseconds: 240),
    curve: curve,
    reverseCurve: exit,
  );
}

/// Membuka layar penuh. Geraknya diatur tema (lihat [buildTheme]) sehingga
/// sama untuk semua layar, dan gestur kembali di HP tetap mengikuti jari.
Future<T?> pushScreen<T>(BuildContext context, WidgetBuilder builder) =>
    Navigator.of(context).push(
      MaterialPageRoute<T>(
        builder: (_) => PaintedScreen(child: Builder(builder: builder)),
      ),
    );

/// Dialog kecil: memudar sambil sedikit membesar, sama di semua tempat.
Future<T?> showPop<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  // Dialog dan lembar memakai warna tab tempat ia dibuka.
  final themes = InheritedTheme.capture(
    from: context,
    to: Navigator.of(context, rootNavigator: true).context,
  );
  return showModal<T>(
    context: context,
    configuration: FadeScaleTransitionConfiguration(
      barrierColor: Colors.black.withValues(alpha: .45),
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 140),
    ),
    builder: (_) => themes.wrap(Builder(builder: builder)),
  );
}

/// Isi yang dibuka dan ditutup di tempat: tingginya bertambah pelan sambil
/// memudar masuk. Setelah tertutup, isinya dilepas dari pohon widget.
class Reveal extends StatefulWidget {
  const Reveal({
    super.key,
    required this.open,
    required this.child,
    this.appear = false,
    this.onClosed,
  });
  final bool open;

  /// Dipanggil setelah selesai menutup.
  final VoidCallback? onClosed;

  /// Ikut beranimasi saat pertama kali muncul dalam keadaan terbuka.
  final bool appear;
  final Widget child;
  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(
    vsync: this,
    duration: Motion.base,
    reverseDuration: const Duration(milliseconds: 200),
    value: widget.open && !widget.appear ? 1 : 0,
  );
  late final _size = CurvedAnimation(
    parent: _anim,
    curve: Motion.curve,
    reverseCurve: Curves.easeInOutCubic,
  );

  /// Isi terakhir selagi terbuka, dipakai sampai selesai menutup.
  late Widget _last = widget.child;

  @override
  void initState() {
    super.initState();
    _anim.addStatusListener(_onStatus);
    if (widget.open && widget.appear) _anim.forward();
    // Baru dibangun setelah tertutup, misalnya baris di luar layar.
    if (!widget.open) _closed();
  }

  /// Dikabarkan setelah bingkai ini selesai: menutup sebelum sempat membuka
  /// langsung selesai di tengah pembangunan widget.
  void _closed() {
    if (widget.onClosed == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.open) widget.onClosed?.call();
    });
  }

  void _onStatus(AnimationStatus s) {
    if (s.isDismissed || s.isCompleted) setState(() {});
    if (s.isDismissed && !widget.open) _closed();
  }

  @override
  void didUpdateWidget(Reveal old) {
    super.didUpdateWidget(old);
    if (widget.open) _last = widget.child;
    if (widget.open == old.open) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _anim.value = widget.open ? 1 : 0;
    } else {
      widget.open ? _anim.forward() : _anim.reverse();
    }
  }

  @override
  void dispose() {
    _size.dispose();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_anim.isDismissed && !widget.open) return const SizedBox.shrink();
    return IgnorePointer(
      ignoring: !widget.open,
      child: ExcludeSemantics(
        excluding: !widget.open,
        child: AnimatedBuilder(
          animation: _anim,
          builder: (_, child) => ClipRect(
            // Bayangan dan riak di tepi tidak terpotong setelah terbuka.
            clipBehavior: _anim.isCompleted ? Clip.none : Clip.hardEdge,
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: _size.value,
              child: child,
            ),
          ),
          child: FadeTransition(
            opacity: _anim,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [_last],
            ),
          ),
        ),
      ),
    );
  }
}

/// Panah lipatan yang berputar, bukan berganti gambar.
class FoldCaret extends StatelessWidget {
  const FoldCaret(
    this.icon, {
    super.key,
    required this.open,
    this.size = 16,
    this.color,
  });
  final IconData icon;
  final bool open;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => AnimatedRotation(
    turns: open ? .5 : 0,
    duration: Motion.of(context, Motion.base),
    curve: Motion.curve,
    child: Icon(icon, size: size, color: color),
  );
}

/// Mengganti satu tampilan dengan yang lain di tempat yang sama: isi lama
/// memudar, isi baru muncul, dan tingginya menyesuaikan pelan. [id] menandai
/// tampilan yang mana; data yang berubah di dalamnya tidak memicu pergantian.
class SwapView extends StatelessWidget {
  const SwapView({super.key, required this.id, required this.child});
  final Object id;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final d = Motion.of(context, Motion.base);
    if (d == Duration.zero) return child;
    return AnimatedSize(
      duration: d,
      curve: Motion.curve,
      alignment: Alignment.topCenter,
      clipBehavior: Clip.none,
      child: AnimatedSwitcher(
        duration: d,
        switchInCurve: const Interval(.25, 1, curve: Curves.easeOut),
        switchOutCurve: const Interval(.6, 1, curve: Curves.easeOut),
        // Tinggi mengikuti isi yang baru; yang lama hanya memudar di atasnya.
        layoutBuilder: (now, before) => Stack(
          clipBehavior: Clip.none,
          children: [
            for (final x in before)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(child: ExcludeSemantics(child: x)),
              ),
            ?now,
          ],
        ),
        child: KeyedSubtree(key: ValueKey(id), child: child),
      ),
    );
  }
}

/// Mengalirkan nilai lama ke nilai baru, untuk grafik yang datanya berganti.
/// Selama nilainya sama (menurut [same]) tidak ada yang digambar ulang.
class Morph<T extends Object> extends StatefulWidget {
  const Morph({
    super.key,
    required this.value,
    required this.lerp,
    required this.same,
    required this.builder,
  });
  final T value;
  final T Function(T from, T to, double t) lerp;
  final bool Function(T a, T b) same;
  final Widget Function(BuildContext context, T value) builder;
  @override
  State<Morph<T>> createState() => _MorphState<T>();
}

class _MorphState<T extends Object> extends State<Morph<T>>
    with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(
    vsync: this,
    duration: Motion.data,
    value: 1,
  );
  late T _from = widget.value;

  T get _now => _anim.isCompleted
      ? widget.value
      : widget.lerp(_from, widget.value, Motion.curve.transform(_anim.value));

  @override
  void didUpdateWidget(Morph<T> old) {
    super.didUpdateWidget(old);
    if (widget.same(old.value, widget.value)) return;
    _from = _anim.isCompleted
        ? old.value
        : widget.lerp(_from, old.value, Motion.curve.transform(_anim.value));
    if (MediaQuery.disableAnimationsOf(context)) {
      _anim.value = 1;
    } else {
      _anim.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _anim,
    builder: (context, _) => widget.builder(context, _now),
  );
}

/// Nilai deret [v] di posisi [i] bila deretnya direntang menjadi [n] titik.
double _at(List<num> v, int i, int n) {
  if (v.isEmpty) return 0;
  if (v.length == n || n < 2) return v[i.clamp(0, v.length - 1)].toDouble();
  final p = i * (v.length - 1) / (n - 1);
  final a = p.floor(), b = p.ceil();
  return v[a] + (v[b] - v[a]) * (p - a);
}

/// Dua deret yang panjangnya boleh berbeda, mis. 31 hari ke 12 bulan.
@visibleForTesting
List<int> lerpSeries(List<int> a, List<int> b, double t) => [
  for (var i = 0; i < b.length; i++)
    (_at(a, i, b.length) * (1 - t) + b[i] * t).round(),
];

/// Deret angka yang mengalir ke nilai barunya.
class MorphSeries extends StatelessWidget {
  const MorphSeries({super.key, required this.values, required this.builder});
  final List<int> values;
  final Widget Function(BuildContext context, List<int> values) builder;
  @override
  Widget build(BuildContext context) => Morph<List<int>>(
    value: values,
    lerp: lerpSeries,
    same: listEquals,
    builder: builder,
  );
}
