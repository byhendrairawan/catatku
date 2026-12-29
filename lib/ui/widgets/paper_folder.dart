import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/theme.dart';
import 'common.dart';
import 'money_card.dart';
import 'painting.dart';

/// Map kertas: lidah di kiri atas, dua lembar kertas mengintip dengan beberapa
/// ikon isinya, dan sampul depan bernama. Sampulnya condong saat dibuka.
class PaperFolder extends StatelessWidget {
  const PaperFolder({
    super.key,
    required this.name,
    required this.note,
    required this.color,
    required this.icons,
    required this.open,
    required this.onTap,
  });
  final String name, note;
  final Color color;

  /// Ikon dan warna isinya; yang tidak muat di kertas tidak digambar.
  final List<(String, int)> icons;
  final bool open;
  final VoidCallback onTap;

  /// Bagian belakang dan kertas yang terlihat di atas sampul.
  static const _peek = 60.0;

  /// Warna sampul: teks putih selalu terbaca di atasnya.
  static Color frontOf(Color color, {required bool dark}) =>
      moneyCardColors(color.toARGB32(), dark: dark).last;

  /// Muat dua baris nama, juga saat huruf dibesarkan, supaya semua map sama
  /// tinggi.
  static double heightOf(BuildContext context) {
    final text = MediaQuery.textScalerOf(context);
    return _peek + 24 + text.scale(15) * 1.25 * 2 + text.scale(13) * 1.4;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final [back, front] = moneyCardColors(color.toARGB32(), dark: c.dark);
    final small = context.look.small;
    final paper = c.dark
        ? Color.lerp(c.surface, c.ink, .1)!
        : Color.lerp(c.surface, Colors.white, .7)!;
    final height = heightOf(context);
    final plain = context.look.style == CardStyle.paper;
    return Semantics(
      button: true,
      expanded: open,
      child: Pressable(
        onTap: onTap,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: open ? 1 : 0),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          builder: (context, t, _) => SizedBox(
            height: height,
            child: LayoutBuilder(
              builder: (context, box) {
                final sheet = box.maxWidth - 32;
                final fit = math.max(0, (sheet - 10) ~/ 30);
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _BackPainter(back, small.topLeft.x),
                      ),
                    ),
                    Positioned(
                      left: 13,
                      top: 20 - 8 * t,
                      width: sheet,
                      height: height - 40,
                      child: _Sheet(
                        color: Color.lerp(paper, c.line, .45)!,
                        turn: -2.5,
                      ),
                    ),
                    Positioned(
                      left: 17,
                      top: 24 - 12 * t,
                      width: sheet,
                      height: height - 40,
                      child: _Sheet(
                        color: paper,
                        turn: 1.5,
                        child: Row(
                          spacing: 6,
                          children: [
                            for (final (icon, color) in icons.take(fit))
                              IconTile(icon: icon, color: color, size: 24),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: _peek,
                      bottom: 0,
                      child: Transform(
                        alignment: Alignment.bottomCenter,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 1 / 420)
                          ..rotateX(.38 * t),
                        child: Container(
                          clipBehavior: Clip.antiAlias,
                          foregroundDecoration: plain
                              ? null
                              : BoxDecoration(
                                  borderRadius: small,
                                  border: Border.all(
                                    color: context.look.edge(c),
                                    width: 1.4,
                                  ),
                                ),
                          decoration: BoxDecoration(
                            color: front,
                            borderRadius: small,
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x260B1220),
                                blurRadius: 6,
                                offset: Offset(0, -2),
                              ),
                            ],
                          ),
                          child: CustomPaint(
                            // Motif temanya memudar dari pojok sampul.
                            painter: plain
                                ? null
                                : cornerPainter(c, const Color(0xFFF6E3B8)),
                            child: Container(
                              width: double.infinity,
                              height: double.infinity,
                              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      height: 1.25,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    note,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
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
    );
  }
}

/// Isi map yang terbuka, dengan penunjuk ke map di atasnya. [pointer] = jarak
/// tengah map dari tepi kiri.
class FolderContents extends StatelessWidget {
  const FolderContents({
    super.key,
    required this.color,
    required this.pointer,
    required this.child,
  });
  final Color color;
  final double pointer;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final bg = Color.lerp(
      c.surface,
      PaperFolder.frontOf(color, dark: c.dark),
      c.dark ? .28 : .1,
    )!;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: pointer - 9,
          top: -8,
          child: Transform.rotate(
            angle: math.pi / 4,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 16),
          decoration: BoxDecoration(color: bg, borderRadius: context.look.card),
          child: child,
        ),
      ],
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.color, required this.turn, this.child});
  final Color color;

  /// Kemiringan dalam derajat.
  final double turn;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: turn * math.pi / 180,
    child: Container(
      alignment: Alignment.topLeft,
      padding: const EdgeInsets.fromLTRB(8, 7, 8, 0),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x330B1220),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: child,
    ),
  );
}

/// Bagian belakang map: lidah di kiri atas, lalu turun ke tepi map.
class _BackPainter extends CustomPainter {
  const _BackPainter(this.color, this.corner);
  final Color color;
  final double corner;

  @override
  void paint(Canvas canvas, Size size) {
    const drop = 12.0;
    final r = Radius.circular(math.min(corner, 14));
    final tab = size.width * .42;
    canvas.drawPath(
      Path()
        ..moveTo(0, r.y)
        ..arcToPoint(Offset(r.x, 0), radius: r)
        ..lineTo(tab - 10, 0)
        ..quadraticBezierTo(tab - 4, 0, tab, 5)
        ..lineTo(tab + 5, drop)
        ..lineTo(size.width - r.x, drop)
        ..arcToPoint(Offset(size.width, drop + r.y), radius: r)
        // Bawahnya tertutup sampul depan.
        ..lineTo(size.width, size.height - 28)
        ..lineTo(0, size.height - 28)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_BackPainter o) => o.color != color || o.corner != corner;
}
