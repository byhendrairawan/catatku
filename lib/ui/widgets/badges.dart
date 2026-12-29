import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

export '../../platform/sfx.dart' show Sfx;
export 'cover.dart' show KawungPainter, Motif, NotebookCover;
export 'mascot.dart' show Mascot, Mood;
export 'motion.dart';
export 'segmented.dart' show Segmented;
import '../../core/icons.dart';
import '../../core/look.dart';
import '../../core/presets.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';

/// Ikon satu warna, untuk chip, label, dan teks.
class Glyph extends StatelessWidget {
  const Glyph(this.icon, {super.key, this.size = 22, this.color});
  final String icon;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) =>
      ArtIcon(icon, size: size, color: color ?? context.c.ink);
}

/// Ikon kategori, akun, dan buku. Gaya bawaan mengikuti paket ikon tema
/// ([PackIcon]). Gaya "Emoji": gambar emoji 3D. Gaya "Garis": latar tipis + ikon berwarna.
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.icon,
    required this.color,
    this.size = 42,
    this.filled = false,
  });
  final String icon;
  final int color;
  final double size;

  /// Status terpilih.
  final bool filled;
  @override
  Widget build(BuildContext context) {
    final dark = context.c.dark;
    final style = AppScope.maybeRepo(context)?.settings.iconStyle ?? 'illus';
    final tone = toneOf(color, dark: dark);
    if (style == 'emoji') {
      return AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tintOf(color, dark: dark),
          borderRadius: BorderRadius.circular(size * context.look.icon),
          border: filled ? Border.all(color: tone, width: 2) : null,
        ),
        child: Image.asset(
          'assets/emoji/$icon.webp',
          width: size * .64,
          height: size * .64,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) =>
              ArtIcon(icon, size: size * .62, color: tone),
        ),
      );
    }
    if (style != 'line') {
      return AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: size,
        height: size,
        padding: EdgeInsets.all(filled ? size * .07 : 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(
            math.min(size * (context.look.icon + .04), size / 2),
          ),
          border: filled ? Border.all(color: tone, width: 2) : null,
        ),
        child: PackIcon(icon, color: color, size: size),
      );
    }
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? tone : tintOf(color, dark: dark),
        borderRadius: BorderRadius.circular(size * context.look.icon),
      ),
      child: ArtIcon(
        icon,
        size: size * .64,
        color: filled ? (dark ? const Color(0xFF0B1220) : Colors.white) : tone,
      ),
    );
  }
}

/// Lencana akun: bank/e-wallet populer tampil dengan logonya di atas kotak
/// putih (mirip ikon aplikasi); yang belum punya logo memakai kotak berwarna
/// khas dengan singkatan namanya; akun lain memakai ikonnya.
class AccountBadge extends StatelessWidget {
  const AccountBadge(
    this.account, {
    super.key,
    this.size = 40,
    this.onColor = false,
  });
  final Account account;
  final double size;

  /// Di atas kartu berwarna: tanpa logo bank, ikonnya jadi kaca bening supaya
  /// tidak menumpuk dua warna yang sama.
  final bool onColor;
  @override
  Widget build(BuildContext context) {
    final mark = bankMarkOf(account.name);
    if (onColor && mark?.asset == null) {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0x2EFFFFFF),
          borderRadius: BorderRadius.circular(size * context.look.icon),
        ),
        child: mark == null
            ? Glyph(account.icon, size: size * .56, color: Colors.white)
            : Padding(
                padding: EdgeInsets.all(size * .12),
                child: FittedBox(
                  child: Text(
                    mark.text,
                    maxLines: 1,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
      );
    }
    if (mark == null) {
      return IconTile(icon: account.icon, color: account.color, size: size);
    }
    final asset = mark.asset;
    if (asset != null) {
      return _LogoTile(asset: asset, size: size, label: mark.key);
    }
    final base = Color(mark.color);
    final hsl = HSLColor.fromColor(base);
    final top = hsl
        .withLightness((hsl.lightness + .1).clamp(0, .62).toDouble())
        .toColor();
    final txt = mark.text;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [top, base],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * context.look.icon),
        boxShadow: size < 30 || context.c.dark
            ? null
            : [
                BoxShadow(
                  color: base.withValues(alpha: .28),
                  blurRadius: size * .22,
                  offset: Offset(0, size * .08),
                ),
              ],
      ),
      child: CustomPaint(
        painter: _GlossPainter(size * context.look.icon),
        child: Padding(
          padding: EdgeInsets.all(size * .12),
          child: Center(
            child: FittedBox(
              child: Text(
                txt,
                maxLines: 1,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: size * (txt.length <= 2 ? .42 : .32),
                  letterSpacing: txt.length > 3 ? -.6 : -.2,
                  height: 1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LogoTile extends StatelessWidget {
  const _LogoTile({
    required this.asset,
    required this.size,
    required this.label,
  });
  final String asset, label;
  final double size;
  @override
  Widget build(BuildContext context) {
    final dark = context.c.dark;
    return Semantics(
      label: label,
      image: true,
      child: Container(
        width: size,
        height: size,
        padding: size < 30
            ? EdgeInsets.all(size * .07)
            : EdgeInsets.symmetric(
                horizontal: size * .08,
                vertical: size * .14,
              ),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(size * context.look.icon),
          border: dark
              ? null
              : Border.all(color: const Color(0x14000000), width: .8),
          boxShadow: size < 30 || dark
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
        ),
        child: Image.asset(
          asset,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          cacheWidth: (size * 3).round(),
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ),
    );
  }
}

class _GlossPainter extends CustomPainter {
  _GlossPainter(this.radius);
  final double radius;
  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas.save();
    canvas.clipRRect(rr);
    // kilau melengkung di bagian atas
    canvas.drawOval(
      Rect.fromLTWH(
        -size.width * .25,
        -size.height * .62,
        size.width * 1.2,
        size.height * 1.05,
      ),
      Paint()..color = Colors.white.withValues(alpha: .16),
    );
    // titik sorot kecil di pojok
    canvas.drawCircle(
      Offset(size.width * .8, size.height * .82),
      size.width * .26,
      Paint()..color = Colors.black.withValues(alpha: .06),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlossPainter o) => o.radius != radius;
}

/// Label kecil berwarna (mis. "Lunas", "Reimburse").
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = color ?? context.c.mute;
    final text = readableOn(
      c,
      Color.alphaBlend(c.withValues(alpha: .12), context.c.surface),
      dark: context.c.dark,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        this.text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: text,
          letterSpacing: .1,
        ),
      ),
    );
  }
}

Color kindColor(BuildContext c, TxKind k) => switch (k) {
  TxKind.expense => c.c.expense,
  TxKind.income => c.c.income,
  TxKind.transfer => c.c.ink,
};
