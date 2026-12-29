import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/painting.dart';

/// Pemilih tema dengan contoh kecil: latar, sampul, dan kartu tiap tema.
class PalettePicker extends StatelessWidget {
  const PalettePicker({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final s = r.settings;
    final dark = context.c.dark;
    final big = isBigText(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Gaya tema',
          subtitle: 'Mengubah lukisan, warna, bentuk, huruf judul, dan ikon',
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
            child: LayoutBuilder(
              builder: (context, box) {
                final w = (box.maxWidth - 12) / 2;
                final h = w / (big ? .62 : .92);
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final (i, p) in palettes.indexed)
                      SizedBox(
                        // Yang terakhir selebar layar bila tidak berpasangan.
                        width: i.isEven && i == palettes.length - 1
                            ? box.maxWidth
                            : w,
                        height: h,
                        child: _ThemeSample(
                          p,
                          dark ? p.dark : p.light,
                          on: s.palette == p.key,
                          onTap: () {
                            haptic(context);
                            s.palette = p.key;
                            r.saveSettings();
                          },
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// Contoh kecil satu tema: latar, sampul dengan jilidnya, kartu, dan huruf
/// judulnya, digambar dengan bagian yang sama dengan aplikasinya.
class _ThemeSample extends StatelessWidget {
  const _ThemeSample(this.p, this.ac, {required this.on, required this.onTap});
  final Palette p;
  final AppColors ac;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: on,
      label: '${p.label}. ${p.tagline}',
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.base),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: ac.bg,
            borderRadius: BorderRadius.circular(16),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: on ? ac.brand : context.c.line,
              width: on ? 2.4 : 1,
            ),
          ),
          child: Theme(
            data: Theme.of(context).copyWith(extensions: [ac]),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: PaintedPage(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                      child: ClipRect(
                        child: LayoutBuilder(
                          builder: (context, box) => FittedBox(
                            fit: BoxFit.contain,
                            alignment: Alignment.topCenter,
                            child: SizedBox(
                              width: box.maxWidth > box.maxHeight * 2
                                  ? 470
                                  : 230,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const NotebookCover(
                                    vivid: true,
                                    child: SizedBox(
                                      width: double.infinity,
                                      child: Text(
                                        'Rp 125.000',
                                        textScaler: TextScaler.noScaling,
                                        style: TextStyle(
                                          letterSpacing: -.5,
                                          fontSize: 28,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  // Beberapa ikon dari paketnya.
                                  AppCard(
                                    padding: const EdgeInsets.all(12),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        for (final (icon, color)
                                            in const [
                                              ('home', 0xFF2F9E6E),
                                              ('noodle', 0xFFE07A2F),
                                              ('plane', 0xFF2B7BD6),
                                              ('cat', 0xFFD6409F),
                                              ('bell', 0xFFC0392B),
                                              ('rice', 0xFF2F9E6E),
                                              ('cap', 0xFF7752E2),
                                              ('umbrella', 0xFF12A39B),
                                            ].take(
                                              box.maxWidth > box.maxHeight * 2
                                                  ? 8
                                                  : 4,
                                            ))
                                          IconTile(
                                            icon: icon,
                                            color: color,
                                            size: 42,
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Tulisannya di atas warna polos, bukan di atas lukisan.
                Container(
                  color: ac.surface,
                  padding: const EdgeInsets.fromLTRB(12, 8, 10, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              p.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: ac.look.font,
                                color: ac.ink,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          if (p.special)
                            Container(
                              margin: const EdgeInsets.only(right: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: ac.brandSoft,
                                borderRadius: ac.look.small,
                              ),
                              child: Text(
                                'Edisi khusus',
                                style: TextStyle(color: ac.ink, fontSize: 12),
                              ),
                            ),
                          if (on)
                            Icon(PhF.checkCircle, size: 18, color: ac.brand),
                        ],
                      ),
                      Text(
                        p.tagline,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: ac.mute, fontSize: 12),
                      ),
                    ],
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
