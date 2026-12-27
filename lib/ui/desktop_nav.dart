part of 'shell.dart';

/// Aplikasi Windows dan Linux memakai menu samping penuh.
bool get _desktop =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux);

/// Lebar menu samping: ikon dan nama, atau ikon saja di jendela yang sempit
/// supaya isi halaman tidak terjepit.
const _menuW = 212.0, _menuSlimW = 84.0;

const _slide = Duration(milliseconds: 260), _swap = Duration(milliseconds: 200);

Duration _calm(BuildContext context, Duration d) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : d;

/// Kerangka desktop. Latar halaman dipasang sekali di belakang menu dan isi,
/// jadi lubang tab yang dibuka di menu menyatu dengan halamannya.
class _DesktopFrame extends StatelessWidget {
  const _DesktopFrame({
    required this.tab,
    required this.onTab,
    required this.page,
  });
  final int tab;
  final ValueChanged<int> onTab;
  final Widget Function(int tab) page;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final menu = !context.wide
        ? 0.0
        : width >= 1180
        ? _menuW
        : _menuSlimW;
    return Scaffold(
      extendBody: true,
      bottomNavigationBar: menu == 0 ? _bottomBar(context, tab, onTab) : null,
      body: PaintedPage(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Theme(data: _tabTheme(context, tab), child: const _Backdrop()),
            Row(
              children: [
                if (menu > 0)
                  Theme(
                    data: _tabTheme(context, tab),
                    child: _SideMenu(tab: tab, onTab: onTab, width: menu),
                  ),
                Expanded(
                  child: _TabStack(tab: tab, page: page, menu: menu),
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
        duration: _calm(context, _slide),
        decoration: _wash(c),
        child: const SceneBackdrop(child: SizedBox.expand()),
      ),
    );
  }
}

/// Isi semua tab yang pernah dibuka. Tab tetap hidup setelah ditinggalkan,
/// jadi kembali ke sana tidak menyusun halamannya dari awal.
class _TabStack extends StatefulWidget {
  const _TabStack({required this.tab, required this.page, required this.menu});
  final int tab;
  final Widget Function(int tab) page;
  final double menu;
  @override
  State<_TabStack> createState() => _TabStackState();
}

class _TabStackState extends State<_TabStack>
    with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(vsync: this, value: 1);
  late final _ease = CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic);
  late final Set<int> _opened = {widget.tab};

  @override
  void didUpdateWidget(_TabStack old) {
    super.didUpdateWidget(old);
    if (old.tab == widget.tab) return;
    _opened.add(widget.tab);
    _anim
      ..duration = _calm(context, _swap)
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _ease.dispose();
    _anim.dispose();
    super.dispose();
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
              anim: _ease,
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
    required this.anim,
    required this.menu,
    required this.child,
  });
  final int tab;
  final bool active;
  final Animation<double> anim;
  final double menu;
  final Widget child;
  @override
  State<_KeptTab> createState() => _KeptTabState();
}

class _KeptTabState extends State<_KeptTab> {
  late MediaQueryData _media;
  late ThemeData _theme;
  late double _menu;

  @override
  Widget build(BuildContext context) {
    final on = widget.active;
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
          child: SafeArea(
            left: _menu == 0,
            bottom: _menu > 0,
            child: RepaintBoundary(child: widget.child),
          ),
        ),
      ),
    );
    return Offstage(
      offstage: !on,
      child: TickerMode(
        enabled: on,
        child: ExcludeFocus(
          excluding: !on,
          child: FadeTransition(
            opacity: on ? widget.anim : kAlwaysCompleteAnimation,
            child: AnimatedBuilder(
              animation: on ? widget.anim : kAlwaysCompleteAnimation,
              builder: (_, child) => Transform.translate(
                offset: Offset(0, on ? 10 * (1 - widget.anim.value) : 0),
                child: child,
              ),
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
    );
  }
}

/// Warna bidang menu: selalu gelap, sama di semua tab.
@visibleForTesting
AppColors sideMenuColors(String palette, Brightness b, {bool amoled = false}) {
  final c = buildTheme(
    b,
    palette: palette,
    amoled: amoled,
    dock: true,
  ).extension<AppColors>()!;
  if (c.dark) return amoled ? c.copyWith(surface: c.soft) : c;
  return colorsFor(
    palette,
    Brightness.dark,
  ).copyWith(surface: Color.lerp(c.hero[0], Colors.black, .25));
}

/// Tulisan dan ikon tab yang tidak dibuka, di atas bidang menu.
@visibleForTesting
Color sideMenuInk(AppColors menu) =>
    Color.lerp(menu.surface, Colors.white, .82)!;

/// Menu samping: profil di atas, lima tab, dan tombol catat di kaki. Bidangnya
/// berlubang di tab yang dibuka, dan lubang itu bergeser saat pindah tab.
class _SideMenu extends StatefulWidget {
  const _SideMenu({
    required this.tab,
    required this.onTab,
    required this.width,
  });
  final int tab;
  final ValueChanged<int> onTab;
  final double width;
  @override
  State<_SideMenu> createState() => _SideMenuState();
}

class _SideMenuState extends State<_SideMenu>
    with SingleTickerProviderStateMixin {
  static const _itemH = 48.0, _gap = 4.0;

  /// Letak lubang dalam nomor tab; pecahan saat sedang bergeser.
  late final _pos = AnimationController.unbounded(
    vsync: this,
    value: widget.tab.toDouble(),
  );

  @override
  void didUpdateWidget(_SideMenu old) {
    super.didUpdateWidget(old);
    if (old.tab == widget.tab) return;
    final d = _calm(context, _slide);
    if (d == Duration.zero) {
      _pos.value = widget.tab.toDouble();
    } else {
      _pos.animateTo(
        widget.tab.toDouble(),
        duration: d,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.repo.settings;
    final page = context.c;
    final b = Theme.of(context).brightness;
    final menu = sideMenuColors(
      s.palette,
      b,
      amoled: s.amoled && b == Brightness.dark,
    );
    final slim = widget.width < _menuW;
    final head = slim ? 92.0 : 172.0;
    final ink = sideMenuInk(menu);

    return SizedBox(
      width: widget.width,
      child: RepaintBoundary(
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: CustomPaint(
                  painter: _MenuPainter(
                    pos: _pos,
                    top: head,
                    itemH: _itemH,
                    step: _itemH + _gap,
                    left: slim ? 12 : 16,
                    color: menu.surface,
                    edge: page.dark ? page.look.edge(page) : null,
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: head,
                          child: _MenuProfile(slim: slim, menu: menu),
                        ),
                        for (var i = 0; i < _tabs.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: _gap),
                            child: _MenuItem(
                              index: i,
                              on: i == widget.tab,
                              pos: _pos,
                              slim: slim,
                              ink: ink,
                              picked: page.ink,
                              accent: page.brand,
                              onTap: () => widget.onTab(i),
                            ),
                          ),
                        const SizedBox(height: 16),
                        const Spacer(),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                          child: _MenuAdd(slim: slim, menu: menu),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bidang menu dengan lubang berbentuk tab: bulat di kiri, melebar halus ke
/// halaman di kanan. Hanya lukisan ini yang diulang selama lubangnya bergeser.
class _MenuPainter extends CustomPainter {
  _MenuPainter({
    required this.pos,
    required this.top,
    required this.itemH,
    required this.step,
    required this.left,
    required this.color,
    this.edge,
  }) : super(repaint: pos);
  final Animation<double> pos;
  final double top, itemH, step, left;
  final Color color;

  /// Garis tepi di mode gelap, saat bidang dan halaman sama-sama gelap.
  final Color? edge;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, r = itemH / 2;
    final y = top + pos.value * step, end = y + itemH;
    const flare = Radius.circular(18);
    // Tepi kanan dari atas ke bawah, mengitari lubang.
    final side = Path()
      ..moveTo(w, 0)
      ..lineTo(w, y - 18)
      ..arcToPoint(Offset(w - 18, y), radius: flare)
      ..lineTo(left + r, y)
      ..arcToPoint(
        Offset(left + r, end),
        radius: Radius.circular(r),
        clockwise: false,
      )
      ..lineTo(w - 18, end)
      ..arcToPoint(Offset(w, end + 18), radius: flare)
      ..lineTo(w, size.height);
    final body = Path.from(side)
      ..lineTo(0, size.height)
      ..lineTo(0, 0)
      ..close();
    canvas.drawPath(body, Paint()..color = color);
    if (edge case final edge?) {
      canvas.drawPath(
        side,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = edge,
      );
    }
  }

  @override
  bool shouldRepaint(_MenuPainter o) =>
      o.pos != pos ||
      o.top != top ||
      o.left != left ||
      o.color != color ||
      o.edge != edge;
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.index,
    required this.on,
    required this.pos,
    required this.slim,
    required this.ink,
    required this.picked,
    required this.accent,
    required this.onTap,
  });
  final int index;
  final bool on, slim;

  /// Letak lubang; warnanya ikut lubang supaya terbaca sepanjang gerakan.
  final Animation<double> pos;

  /// Warna saat tidak dibuka, lalu tulisan dan ikon saat dibuka.
  final Color ink, picked, accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _tabs[index];
    return Semantics(
      selected: on,
      button: true,
      label: t.label,
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: '${t.label}  (${index + 1})',
        excludeFromSemantics: true,
        waitDuration: Duration(milliseconds: slim ? 200 : 900),
        child: Padding(
          padding: EdgeInsets.only(left: slim ? 12 : 16, right: slim ? 12 : 16),
          child: InkWell(
            customBorder: const StadiumBorder(),
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            hoverColor: on ? Colors.transparent : ink.withValues(alpha: .1),
            focusColor: (on ? accent : ink).withValues(alpha: .22),
            onTap: onTap,
            child: SizedBox(
              height: _SideMenuState._itemH,
              child: AnimatedBuilder(
                animation: pos,
                builder: (_, _) {
                  final v = 1 - (pos.value - index).abs().clamp(0.0, 1.0);
                  final icon = Icon(
                    t.icon,
                    size: 22,
                    color: Color.lerp(ink, accent, v),
                  );
                  if (slim) return Center(child: icon);
                  return Row(
                    children: [
                      const SizedBox(width: 18),
                      icon,
                      const SizedBox(width: 12),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: _NavLabel(
                            index,
                            color: Color.lerp(ink, picked, v)!,
                            size: 14.5,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Foto, nama, dan keterangan pemilik catatan; ketuk untuk mengubahnya.
class _MenuProfile extends StatelessWidget {
  const _MenuProfile({required this.slim, required this.menu});
  final bool slim;
  final AppColors menu;
  @override
  Widget build(BuildContext context) {
    final me = context.repo.profile;
    final name = me?.name ?? '';
    final photo = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: menu.look.painted ? paintedGold : menu.brand,
          width: 2,
        ),
      ),
      child: ProfileAvatar(name, photo: me?.photo, size: slim ? 40 : 62),
    );
    return Semantics(
      button: true,
      label: name.isEmpty ? 'Profil saya' : 'Profil $name',
      excludeSemantics: true,
      onTap: () => openUserProfile(context),
      child: Tooltip(
        message: 'Ubah profil',
        excludeFromSemantics: true,
        waitDuration: const Duration(milliseconds: 900),
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, slim ? 12 : 16, 12, slim ? 14 : 18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            hoverColor: Colors.white.withValues(alpha: .07),
            focusColor: Colors.white.withValues(alpha: .16),
            onTap: () => openUserProfile(context),
            child: slim
                ? Center(child: photo)
                : MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.1,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        photo,
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            name.isEmpty ? 'Profil saya' : name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              height: 1.3,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        Text(
                          name.isEmpty
                              ? 'Isi nama dan foto'
                              : '${context.repo.allTxns.length} catatan',
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            fontWeight: FontWeight.w500,
                            color: sideMenuInk(menu),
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

/// Tombol catat di kaki menu; tahan untuk catat cepat.
class _MenuAdd extends StatelessWidget {
  const _MenuAdd({required this.slim, required this.menu});
  final bool slim;
  final AppColors menu;
  @override
  Widget build(BuildContext context) {
    final painted = menu.look.painted;
    final ink = painted ? _onGold : menu.onBrand;
    void add() => openTxnEditor(context);
    void quick() => openQuickEntry(context);
    return Semantics(
      button: true,
      label: 'Catat transaksi',
      hint: 'Tahan untuk catat cepat',
      excludeSemantics: true,
      onTap: add,
      onLongPress: quick,
      child: Tooltip(
        message: 'Catat transaksi  (N)',
        excludeFromSemantics: true,
        waitDuration: Duration(milliseconds: slim ? 200 : 900),
        child: Material(
          color: painted ? paintedGold : menu.brand,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            splashFactory: NoSplash.splashFactory,
            hoverColor: Colors.white.withValues(alpha: .18),
            focusColor: Colors.white.withValues(alpha: .35),
            onTap: add,
            onLongPress: quick,
            child: SizedBox(
              height: slim ? 52 : 48,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(PhB.plus, size: slim ? 22 : 18, color: ink),
                  if (!slim) ...[
                    const SizedBox(width: 8),
                    MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.1,
                      child: Text(
                        'Catat transaksi',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
