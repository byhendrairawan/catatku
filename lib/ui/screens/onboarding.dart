import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/theme.dart';
import '../widgets/common.dart';

/// Perkenalan 3 langkah bergambar untuk pengguna baru.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onDone});

  /// [chooseProfile]: true bila pengguna menekan "Mulai" (lanjut pilih profil).
  final void Function(bool chooseProfile) onDone;
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _Step {
  const _Step(this.title, this.body, this.art);
  final String title, body;
  final Widget Function(BuildContext) art;
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final ctl = PageController();
  int page = 0;

  late final steps = [
    _Step(
      'Halo, aku Cipi!',
      'Aku akan menemanimu mencatat uang masuk dan keluar. Cukup beberapa ketukan, beres.',
      (c) => const _Art(mood: Mood.wave, tiles: []),
    ),
    _Step(
      'Lihat ke mana uangmu pergi',
      'Kategori berwarna, grafik, dan kalender harian menunjukkan pola belanjamu tanpa perlu hitung manual.',
      (c) => const _Art(
        mood: Mood.coin,
        tiles: [
          ('food', 0xFFF76707),
          ('bus', 0xFF1C7ED6),
          ('coffee', 0xFFAE7B48),
          ('cart', 0xFF0CA678),
        ],
      ),
    ),
    _Step(
      'Privat dan milikmu',
      'Data tersimpan di perangkat ini. Sinkron antarperangkat terenkripsi, hanya kalau kamu menyalakannya.',
      (c) => const _Art(
        mood: Mood.happy,
        tiles: [('shield', 0xFF0F6B57), ('lock', 0xFF7048E8)],
      ),
    ),
  ];

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  void next() {
    if (page == steps.length - 1) return widget.onDone(true);
    ctl.nextPage(
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final last = page == steps.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
                  child: Row(
                    children: [
                      const BrandMark(size: 32),
                      const SizedBox(width: 10),
                      Text(
                        'Catatku',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const Spacer(),
                      if (!last)
                        TextButton(
                          onPressed: () => widget.onDone(false),
                          child: const Text('Lewati'),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView(
                    controller: ctl,
                    onPageChanged: (i) => setState(() => page = i),
                    children: [
                      for (final s in steps)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 28),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(child: s.art(context)),
                              const SizedBox(height: 28),
                              Text(
                                s.title,
                                textAlign: TextAlign.center,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                s.body,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: c.mute,
                                  fontSize: 15,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < steps.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: i == page ? 22 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: i == page ? c.brand : c.line,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: next,
                      child: Text(last ? 'Mulai, pilih profilku' : 'Lanjut'),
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
}

/// Ilustrasi: lingkaran bergradasi tema, maskot, dan ikon yang melayang.
class _Art extends StatelessWidget {
  const _Art({required this.mood, required this.tiles});
  final Mood mood;
  final List<(String, int)> tiles;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    const spots = [
      Alignment(-.95, -.7),
      Alignment(.95, -.55),
      Alignment(-.9, .75),
      Alignment(.92, .8),
    ];
    return AspectRatio(
      aspectRatio: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutBack,
          builder: (_, t, child) =>
              Transform.scale(scale: .85 + .15 * t, child: child),
          child: LayoutBuilder(
            builder: (context, box) {
              final s = box.biggest.shortestSide;
              return Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: s * .82,
                    height: s * .82,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [c.brandSoft, c.brandSoft.withValues(alpha: 0)],
                        stops: const [.6, 1],
                      ),
                    ),
                  ),
                  Container(
                    width: s * .58,
                    height: s * .58,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [Color(0xFFFFF6DF), Color(0xFFFFDFA0)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                  ),
                  Mascot(mood: mood, size: s * .56),
                  for (final (i, x) in tiles.indexed)
                    Align(
                      alignment: spots[i % spots.length],
                      child: Transform.rotate(
                        angle: (i.isEven ? -1 : 1) * .12,
                        child: IconTile(icon: x.$1, color: x.$2, size: s * .17),
                      ),
                    ),
                  if (tiles.isEmpty)
                    Align(
                      alignment: const Alignment(.8, -.75),
                      child: Icon(PhF.star, color: c.gold, size: s * .08),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
