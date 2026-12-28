part of 'shell.dart';

/// Kerangka semua ukuran layar. Latar halaman dipasang sekali di belakang menu
/// dan isi: ia diam selagi tab bergerak, dan lubang tab yang dibuka di menu
/// desktop menyatu dengan halamannya.
class _Frame extends StatelessWidget {
  const _Frame({
    required this.tab,
    required this.onTab,
    required this.page,
    required this.stack,
  });
  final int tab;
  final ValueChanged<int> onTab;
  final Widget Function(int tab) page;
  final GlobalKey<_TabStackState> stack;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final menu = !context.wide
        ? 0.0
        : !_desktop
        ? _railW
        : width >= 1180
        ? _menuW
        : _menuSlimW;
    final theme = _tabTheme(context, tab);
    return Scaffold(
      extendBody: true,
      bottomNavigationBar: menu == 0 ? _bottomBar(context, tab, onTab) : null,
      body: PaintedPage(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Theme(data: theme, child: const _Backdrop()),
            Row(
              children: [
                if (menu > 0)
                  Theme(
                    data: theme,
                    child: _desktop
                        ? _SideMenu(tab: tab, onTab: onTab, width: menu)
                        : _SideBar(
                            tab: tab,
                            onTab: onTab,
                            dock: _themeOf(
                              context,
                              tab,
                              dock: true,
                            ).extension<AppColors>()!,
                          ),
                  ),
                Expanded(
                  key: const ValueKey('isi'),
                  child: _TabStack(
                    key: stack,
                    tab: tab,
                    page: page,
                    menu: menu,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Sapuan warna dan gambar khas tema. Lukisan sudah dipasang PaintedPage.
class _Backdrop extends StatelessWidget {
  const _Backdrop();
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (c.look.painted) return const SizedBox.shrink();
    return RepaintBoundary(
      child: AnimatedContainer(
        duration: Motion.of(context, Motion.page),
        decoration: _wash(c),
        child: const SceneBackdrop(child: SizedBox.expand()),
      ),
    );
  }
}

/// Isi semua tab yang pernah dibuka. Tab tetap hidup setelah ditinggalkan,
/// jadi kembali ke sana tidak menyusun halamannya dari awal: gulungan, isian,
/// dan pilihannya masih sama.
class _TabStack extends StatefulWidget {
  const _TabStack({
    super.key,
    required this.tab,
    required this.page,
    required this.menu,
  });
  final int tab;
  final Widget Function(int tab) page;
  final double menu;
  @override
  State<_TabStack> createState() => _TabStackState();
}

class _TabStackState extends State<_TabStack>
    with SingleTickerProviderStateMixin {
  late final _anim =
      AnimationController(vsync: this, value: 1, duration: Motion.page)
        ..addStatusListener((s) {
          if (s.isCompleted && _leaving != null) {
            setState(() => _leaving = null);
          }
        });
  late final Set<int> _opened = {widget.tab};
  late final _scroll = [for (final _ in _tabs) ScrollController()];

  /// Tab yang sedang memudar pergi.
  int? _leaving;

  /// Arah geser: 1 ke tab di kanan (atau bawah), -1 ke kiri.
  double _way = 1;

  @override
  void didUpdateWidget(_TabStack old) {
    super.didUpdateWidget(old);
    if (old.tab == widget.tab) return;
    _opened.add(widget.tab);
    _way = widget.tab > old.tab ? 1 : -1;
    if (MediaQuery.disableAnimationsOf(context)) {
      _leaving = null;
      _anim.value = 1;
    } else {
      _leaving = old.tab;
      _anim.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    for (final s in _scroll) {
      s.dispose();
    }
    super.dispose();
  }

  /// Mengetuk tab yang sudah terbuka: gulung ke atas.
  void toTop() {
    final s = _scroll[widget.tab];
    for (final p in s.positions.toList()) {
      if (p.pixels <= p.minScrollExtent) continue;
      if (MediaQuery.disableAnimationsOf(context)) {
        p.jumpTo(p.minScrollExtent);
      } else {
        p.animateTo(
          p.minScrollExtent,
          duration: Motion.data,
          curve: Motion.curve,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < _tabs.length; i++)
          if (_opened.contains(i))
            _KeptTab(
              key: ValueKey(i),
              tab: i,
              active: i == widget.tab,
              leaving: i == _leaving,
              way: _way,
              anim: _anim,
              scroll: _scroll[i],
              menu: widget.menu,
              child: widget.page(i),
            ),
      ],
    ),
  );
}

/// Satu tab. Selama tersembunyi ia beku: tidak digambar, tidak beranimasi,
/// tidak ikut disusun ulang saat data atau ukuran jendela berubah, dan tidak
/// bisa mendapat fokus. Semuanya disusul saat tab dibuka lagi.
class _KeptTab extends StatefulWidget {
  const _KeptTab({
    super.key,
    required this.tab,
    required this.active,
    required this.leaving,
    required this.way,
    required this.anim,
    required this.scroll,
    required this.menu,
    required this.child,
  });
  final int tab;
  final bool active, leaving;
  final double way, menu;
  final Animation<double> anim;
  final ScrollController scroll;
  final Widget child;
  @override
  State<_KeptTab> createState() => _KeptTabState();
}

/// Isi lama habis dulu sebelum isi baru terbaca, supaya tulisannya tidak
/// bertumpuk; keduanya bergeser searah seperti lembar yang berdampingan.
const _fadeOut = Interval(0, .3, curve: Curves.easeOut);
const _fadeIn = Interval(.12, .62, curve: Curves.easeOut);

class _KeptTabState extends State<_KeptTab> {
  late MediaQueryData _media;
  late ThemeData _theme;
  late double _menu;

  @override
  Widget build(BuildContext context) {
    final on = widget.active;
    final shown = on || widget.leaving;
    if (on) {
      _media = MediaQuery.of(context);
      _theme = _tabTheme(context, widget.tab);
      _menu = widget.menu;
    }
    final page = AppScope(
      repo: AppScope.read(context),
      active: on,
      child: MediaQuery(
        data: _media,
        child: Theme(
          data: _theme,
          child: PrimaryScrollController(
            controller: widget.scroll,
            child: SafeArea(
              left: _menu == 0,
              bottom: _menu > 0,
              child: RepaintBoundary(child: widget.child),
            ),
          ),
        ),
      ),
    );
    final anim = shown ? widget.anim : kAlwaysCompleteAnimation;
    return Offstage(
      offstage: !shown,
      child: TickerMode(
        enabled: on,
        child: ExcludeFocus(
          excluding: !on,
          child: ExcludeSemantics(
            excluding: !on,
            child: IgnorePointer(
              ignoring: !on,
              child: FadeTransition(
                opacity: on
                    ? anim.drive(CurveTween(curve: _fadeIn))
                    : anim.drive(
                        Tween(
                          begin: 1.0,
                          end: 0.0,
                        ).chain(CurveTween(curve: _fadeOut)),
                      ),
                child: AnimatedBuilder(
                  animation: anim,
                  builder: (_, child) {
                    final t = Motion.curve.transform(anim.value);
                    return Transform.translate(
                      offset: on
                          ? Offset(widget.way * 32 * (1 - t), 0)
                          : Offset(widget.way * -20 * t, 0),
                      child: child,
                    );
                  },
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    minWidth: on ? null : _media.size.width - _menu,
                    maxWidth: on ? null : _media.size.width - _menu,
                    minHeight: on ? null : _media.size.height,
                    maxHeight: on ? null : _media.size.height,
                    child: page,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
