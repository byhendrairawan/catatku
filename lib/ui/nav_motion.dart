part of 'shell.dart';

/// Keadaan navigasi pada satu saat, juga di tengah perpindahan tab.
class _NavPose {
  const _NavPose({
    required this.open,
    required this.at,
    required this.shown,
    required this.dock,
  });

  /// Seberapa terbuka tiap tab: 0 tertutup, 1 terbuka.
  final List<double> open;

  /// Letak penanda dalam nomor tab; pecahan saat sedang bergeser.
  final double at;

  /// Seberapa terlihat penandanya (hilang di Pengaturan).
  final double shown;
  final AppColors dock;

  _NavPose to(_NavPose b, double t) => _NavPose(
    open: [for (final (i, x) in open.indexed) x + (b.open[i] - x) * t],
    // Penanda yang baru muncul langsung di tempatnya, tidak terbang dari jauh.
    at: shown == 0 ? b.at : at + (b.at - at) * t,
    shown: shown + (b.shown - shown) * t,
    dock: dock.lerp(b.dock, t),
  );
}

/// Menggerakkan navigasi dari tab lama ke tab baru sebagai satu gerakan:
/// penanda bergeser, tab lama melipat namanya, tab baru membukanya.
class _NavMotion extends StatefulWidget {
  const _NavMotion({
    required this.tab,
    required this.dock,
    required this.builder,
  });
  final int tab;
  final AppColors dock;
  final Widget Function(BuildContext context, _NavPose pose) builder;
  @override
  State<_NavMotion> createState() => _NavMotionState();
}

class _NavMotionState extends State<_NavMotion>
    with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(
    vsync: this,
    duration: Motion.page,
    value: 1,
  );
  late _NavPose _from = _goal;

  /// Letak terakhir penanda, dipakai selama ia memudar di Pengaturan.
  late int _last = widget.tab < 4 ? widget.tab : 0;

  _NavPose get _goal => _NavPose(
    open: [for (var i = 0; i < _tabs.length; i++) i == widget.tab ? 1 : 0],
    at: _last.toDouble(),
    shown: widget.tab < 4 ? 1 : 0,
    dock: widget.dock,
  );

  _NavPose get _now => _anim.isCompleted
      ? _goal
      : _from.to(_goal, Motion.curve.transform(_anim.value));

  @override
  void didUpdateWidget(_NavMotion old) {
    super.didUpdateWidget(old);
    if (old.tab == widget.tab) return;
    // Berganti tujuan di tengah jalan: lanjut dari posisi sekarang.
    final goal = _NavPose(
      open: [for (var i = 0; i < _tabs.length; i++) i == old.tab ? 1 : 0],
      at: _last.toDouble(),
      shown: old.tab < 4 ? 1 : 0,
      dock: old.dock,
    );
    _from = _anim.isCompleted
        ? goal
        : _from.to(goal, Motion.curve.transform(_anim.value));
    if (widget.tab < 4) _last = widget.tab;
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

/// Penanda tab yang sedang dibuka.
class _NavPill extends StatelessWidget {
  const _NavPill(this.color, {required this.opacity});
  final Color color;
  final double opacity;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      color: color.withValues(alpha: color.a * opacity),
      shape: const StadiumBorder(),
    ),
  );
}

/// Ikon tab yang berubah dari garis menjadi berwarna selama dibuka.
class _MorphIcon extends StatelessWidget {
  const _MorphIcon({
    required this.index,
    required this.open,
    required this.dock,
    required this.size,
  });
  final int index;
  final double open, size;
  final AppColors dock;
  @override
  Widget build(BuildContext context) {
    Widget icon(bool on) =>
        _NavIcon(index: index, on: on, dock: dock, size: size);
    if (open >= 1) return icon(true);
    if (open <= 0) return icon(false);
    return SizedBox.square(
      dimension: 24 + (size - 24) * open,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Opacity(opacity: 1 - open, child: icon(false)),
          Opacity(
            opacity: open,
            child: FittedBox(child: icon(true)),
          ),
        ],
      ),
    );
  }
}

/// Nama tab yang terbuka dari ikonnya sambil memudar masuk.
class _Unfold extends StatelessWidget {
  const _Unfold({required this.open, required this.axis, required this.child});
  final double open;
  final Axis axis;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (open >= 1) return child;
    final wide = axis == Axis.horizontal;
    return ClipRect(
      child: Align(
        alignment: wide ? Alignment.centerLeft : Alignment.topCenter,
        widthFactor: wide ? open : 1,
        heightFactor: wide ? 1 : open,
        child: Opacity(
          // Tulisannya baru terbaca setelah ruangnya mulai ada.
          opacity: ((open - .35) / .65).clamp(0, 1),
          child: child,
        ),
      ),
    );
  }
}
