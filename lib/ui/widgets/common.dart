import 'dart:async';

import '../../core/look.dart';
import '../../core/ph.dart';

import 'dart:math' as math;

import 'package:animated_flip_counter/animated_flip_counter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lottie/lottie.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/presets.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../platform/sfx.dart';
import 'cover.dart';
import 'mascot.dart';
import 'motion.dart';
import 'painting.dart';

export '../../platform/sfx.dart' show Sfx;

export 'cover.dart' show KawungPainter, Motif, NotebookCover;
export 'mascot.dart' show Mascot, Mood;
export 'motion.dart';
export 'segmented.dart' show Segmented;

/// Format uang sesuai pengaturan (bawaan bila belum ada data, mis. di uji).
Money moneyOf(BuildContext c) =>
    Money(AppScope.maybeRepo(c)?.settings ?? Settings());

void toast(BuildContext c, String msg) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

final _running = <Object>{};

/// Menjalankan [fn] satu kali pada satu waktu untuk [key] (State atau context
/// tombolnya). Ketukan kedua saat data masih disimpan diabaikan, supaya tidak
/// tercatat dua kali atau menutup layar di bawahnya.
Future<void> once(Object key, FutureOr<void> Function() fn) async {
  if (!_running.add(key)) return;
  try {
    await fn();
  } finally {
    _running.remove(key);
  }
}

void haptic(BuildContext c) {
  if (c.repo.settings.haptics) HapticFeedback.selectionClick();
}

/// Mainkan efek suara bila diaktifkan di Pengaturan.
void sfx(BuildContext c, Sfx s) {
  if (AppScope.maybeRepo(c)?.settings.sounds ?? false) s.play();
}

/// Lembar bawah di HP, dialog di layar lebar.
Future<T?> showPanel<T>(
  BuildContext c,
  Widget Function(BuildContext) builder, {
  double maxWidth = 640,
}) {
  if (c.wide) {
    return showPop<T>(
      context: c,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: maxWidth,
            maxHeight: MediaQuery.sizeOf(ctx).height * .9,
          ),
          child: builder(ctx),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: c,
    isScrollControlled: true,
    useSafeArea: true,
    clipBehavior: Clip.antiAlias,
    sheetAnimationStyle: Motion.sheet,
    // Pegangan digambar sendiri: bawaan Material menyisakan 48 px kosong di
    // atas judul setiap laci.
    showDragHandle: false,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * .92,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 10),
                decoration: BoxDecoration(
                  color: Color.lerp(ctx.c.line, ctx.c.faint, .35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Flexible(
              // Isi yang bertambah atau berkurang membuat lacinya naik turun
              // pelan, bukan melompat.
              child: AnimatedSize(
                duration: Motion.of(ctx, Motion.base),
                curve: Motion.curve,
                alignment: Alignment.topCenter,
                child: builder(ctx),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class PanelHeader extends StatelessWidget {
  const PanelHeader(this.title, {super.key, this.trailing, this.subtitle});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, context.wide ? 18 : 0, 10, 8),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    subtitle!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        ),
        ?trailing,
        IconButton(
          tooltip: 'Tutup',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: Icon(PhR.x, color: context.c.mute),
        ),
      ],
    ),
  );
}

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

/// Ikon kategori, akun, dan buku. Gaya "Berwarna" (bawaan): kotak bergradasi
/// dengan kilau halus dan ikon penuh warna. Gaya "Garis": latar tipis + ikon berwarna.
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
    final saved = AppScope.maybeRepo(context)?.settings.iconStyle ?? 'illus';
    // Di tema lukisan ikon bawaan dibuat kalem supaya menyatu dengan
    // latarnya; pilihan emoji dan garis tetap dihormati.
    final calm = context.look.painted && saved == 'illus';
    final style = calm ? 'line' : saved;
    final hue = toneOf(color, dark: dark);
    final tone = !calm
        ? hue
        : dark
        ? Color.lerp(hue, const Color(0xFFF0C987), .5)!
        : Color.lerp(hue, const Color(0xFF17464F), .4)!;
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
      final g = illusOf(color);
      final tile = Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: g,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(size * context.look.icon),
          boxShadow: size < 30 || dark
              ? null
              : [
                  BoxShadow(
                    color: g[1].withValues(alpha: .28),
                    blurRadius: size * .22,
                    offset: Offset(0, size * .08),
                  ),
                ],
        ),
        child: CustomPaint(
          painter: _GlossPainter(size * context.look.icon),
          child: Center(
            child: ArtIcon.onTile(icon, size: size * .72, tile: jewelOf(color)),
          ),
        ),
      );
      return AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: size,
        height: size,
        padding: EdgeInsets.all(filled ? size * .07 : 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(
            math.min(size * (context.look.icon + .04), size / 2),
          ),
          border: filled ? Border.all(color: g[1], width: 2) : null,
        ),
        child: tile,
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

/// Dua nada gradasi untuk ikon bergaya ilustrasi (sama di mode terang/gelap
/// supaya ikon putih selalu terbaca).
List<Color> illusOf(int stored) {
  final h = HSLColor.fromColor(jewelOf(stored));
  return [
    h
        .withHue((h.hue - 12) % 360)
        .withLightness((h.lightness + .09).clamp(.0, .68).toDouble())
        .toColor(),
    h
        .withHue((h.hue + 8) % 360)
        .withLightness((h.lightness - .07).clamp(.0, 1.0).toDouble())
        .toColor(),
  ];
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

/// Permukaan kartu standar; sudut, garis, dan bayangannya mengikuti tema.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.color,
  });
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final body = Padding(padding: padding, child: child);
    return Container(
      decoration: BoxDecoration(
        color: color ?? c.surface,
        borderRadius: context.look.card,
        border: Border.all(color: c.look.edge(c)),
        boxShadow: c.look.shadow(c),
      ),
      // Material transparan supaya efek sentuh ListTile/InkWell di dalam
      // kartu tetap terlihat (tidak tertutup warna latar kartu).
      child: Material(
        type: MaterialType.transparency,
        child: onTap == null
            ? body
            : InkWell(
                borderRadius: context.look.card,
                onTap: onTap,
                child: body,
              ),
      ),
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.subtitle,
    this.footer,
    this.padding = const EdgeInsets.fromLTRB(20, 16, 20, 20),
  });

  /// Tombol teks penutup kartu. Ruang sentuhnya memakai jarak bawah kartu,
  /// jadi kartunya tidak berakhir dengan ruang kosong.
  final LinkButton? footer;
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? trailing;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    // Tombol di pojok punya area sentuh 48 px; jarak kartu dikurangi sebesar
    // ruang kosongnya supaya judul semua kartu mulai di garis yang sama.
    final row = trailing != null && !isBigText(context);
    final slim = !row ? 0.0 : (subtitle == null ? 14.0 : 5.0);
    return AppCard(
      padding: padding.copyWith(
        top: math.max(0, padding.top - slim),
        left: 0,
        right: 0,
        bottom: footer == null ? null : math.max(0, padding.bottom - 14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.only(
              left: padding.left,
              right: row && trailing is LinkButton
                  ? math.max(0, padding.right - LinkButton.inset)
                  : padding.right,
            ),
            child: SectionTitle(title, subtitle: subtitle, trailing: trailing),
          ),
          SizedBox(height: math.max(2, 12 - slim)),
          Padding(
            padding: EdgeInsets.only(left: padding.left, right: padding.right),
            child: child,
          ),
          if (footer != null)
            Padding(
              padding: EdgeInsets.only(
                left: padding.left,
                right: padding.right,
              ),
              child: LinkRow(child: footer!),
            ),
        ],
      ),
    );
  }
}

/// Judul halaman tab: tinggi, huruf, dan jaraknya sama di semua tab.
class PageTitle extends StatelessWidget {
  const PageTitle(
    this.text, {
    super.key,
    this.leading,
    this.actions = const [],
  });
  final String text;
  final Widget? leading;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final title = Semantics(
      header: true,
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.headlineSmall,
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: isBigText(context) && leading == null && actions.isNotEmpty
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [title, ...actions],
              )
            : Row(
                children: [
                  if (leading != null) ...[leading!, const SizedBox(width: 12)],
                  // Huruf besar: judul mengecil, bukan terpotong.
                  Expanded(
                    child: isBigText(context)
                        ? FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: title,
                          )
                        : title,
                  ),
                  ...actions,
                ],
              ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.subtitle, this.trailing});
  final String text;
  final String? subtitle;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text, style: context.heading),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              subtitle!,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
    if (trailing != null && isBigText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [head, const SizedBox(height: 4), trailing!],
      );
    }
    return Row(
      children: [
        Expanded(child: head),
        ?trailing,
      ],
    );
  }
}

/// Tombol teks kecil di pojok kartu ("Lihat semua", "Tambah").
class LinkButton extends StatelessWidget {
  const LinkButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.icon,
    this.color,
    this.onPage = false,
  });
  final String label;
  final Color? color;
  final VoidCallback onPressed;

  /// Tombol langsung di atas halaman, bukan di dalam kartu. Tema berlukisan
  /// memberinya alas supaya terbaca saat melewati gambar (bunga, awan).
  final bool onPage;
  final IconData? icon;

  /// Ruang kosong di kiri dan kanan tulisan.
  static const inset = 10.0;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final plate = onPage && c.pageArt(wide: context.wide) != null;
    return TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: color,
        backgroundColor: plate ? c.surface : null,
        side: plate ? BorderSide(color: c.line) : null,
        shape: plate ? const StadiumBorder() : null,
        padding: EdgeInsets.symmetric(horizontal: plate ? 14 : inset),
        minimumSize: const Size(0, 36),
        // Tampak ringkas, tapi area sentuh tetap 48 px.
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      onPressed: onPressed,
      icon: icon == null ? null : Icon(icon, size: 16),
      label: Text(label),
    );
  }
}

/// Tombol teks di isi kartu atau lembar: tulisannya mulai tepat di garis teks
/// di atasnya, bukan menjorok sejauh ruang sentuhnya.
class LinkRow extends StatelessWidget {
  const LinkRow({super.key, required this.child});
  final LinkButton child;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Transform.translate(
      offset: const Offset(-LinkButton.inset, 0),
      child: child,
    ),
  );
}

/// Beberapa [MenuRow] dalam satu kartu, dipisah garis tipis. Dipakai untuk
/// tujuan yang setara supaya tidak menjadi tumpukan kartu.
class MenuCard extends StatelessWidget {
  const MenuCard({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => AppCard(
    padding: EdgeInsets.zero,
    child: ClipRRect(
      borderRadius: context.look.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, x) in children.indexed) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: 72,
                endIndent: 16,
                color: context.c.line,
              ),
            x,
          ],
        ],
      ),
    ),
  );
}

/// Satu baris [MenuCard]: ikon, judul, keterangan, dan panah.
class MenuRow extends StatelessWidget {
  const MenuRow({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
    this.line,
    this.detail,
  });
  final String icon, title;
  final int color;
  final VoidCallback onTap;

  /// Keterangan satu kalimat, atau [detail] untuk isi yang berwarna.
  final String? line;
  final Widget? detail;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        children: [
          IconTile(icon: icon, color: color, size: 40),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                detail ??
                    Text(
                      line!,
                      style: TextStyle(
                        color: context.c.mute,
                        fontSize: 13,
                        fontFeatures: moneyFeatures,
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(PhB.caretRight, size: 16, color: context.c.faint),
        ],
      ),
    ),
  );
}

/// Angka yang beranimasi halus saat berubah.
class AnimatedAmount extends StatelessWidget {
  const AnimatedAmount(
    this.value, {
    super.key,
    required this.format,
    this.style,
  });
  final int value;
  final String Function(int) format;
  final TextStyle? style;

  static final _parts = RegExp(
    r"^(\D*?)(\d{1,3}(?:([.,' \u00a0])\d{3})+|\d+)(\D*)$",
  );

  @override
  Widget build(BuildContext context) {
    final calm = MediaQuery.disableAnimationsOf(context);
    final text = format(value);
    final m = _parts.firstMatch(text);
    final digits = m?.group(2)?.replaceAll(RegExp(r'\D'), '');
    // Angka berputar ala odometer bila formatnya bilangan bulat biasa
    // (mis. "Rp1.250.000"); format lain (disembunyikan, desimal) memakai teks.
    if (m != null && digits != null && int.tryParse(digits) == value.abs()) {
      return Semantics(
        label: text,
        excludeSemantics: true,
        child: AnimatedFlipCounter(
          value: value.abs(),
          prefix: m.group(1),
          suffix: m.group(4),
          thousandSeparator: m.group(3),
          textStyle: style,
          duration: Duration(milliseconds: calm ? 0 : 650),
          curve: Curves.easeOutCubic,
        ),
      );
    }
    return Text(text, style: style, maxLines: 1);
  }
}

/// Kartu utama di atas setiap tab: sampul buku catatan dengan teks putih.
class HeroCard extends StatelessWidget {
  const HeroCard({
    super.key,
    required this.label,
    required this.amount,
    this.caption,
    this.stats = const [],
    this.top,
    this.amountColor,
    this.trend,
    this.trendLabel = '7 hari terakhir',
    this.progress,
    this.progressLabel = '',
    this.motif = Motif.kawung,
    this.compact = false,
    this.large = false,
  });
  final String label;
  final int amount;

  /// Angka utama sebesar mungkin; dipakai di mozaik Beranda.
  final bool large;

  /// Lebih pendek: [top] sebaris dengan label, rincian tanpa kotak.
  final bool compact;

  /// Motif batik sampul; tiap tab punya motifnya sendiri.
  final Motif motif;

  /// Grafik mini di sisi kanan angka utama (mis. pengeluaran 7 hari).
  final List<int>? trend;
  final String trendLabel;

  /// Batang terpakai di bawah angka utama, 0 sampai 1 (null = tidak ada).
  final double? progress;
  final String progressLabel;
  final Widget? caption;
  final List<HeroStat> stats;
  final Widget? top;
  final Color? amountColor;

  Widget get _label => Text(
    label,
    style: const TextStyle(
      color: Color(0xCCFFFFFF),
      fontWeight: FontWeight.w500,
      fontSize: 14,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final big = large || context.wide ? 40.0 : 32.0;
    // Beranda: pemandangan utuh di kanan, jadi angkanya berhenti sebelum itu.
    final vivid =
        large && context.look.painted && stats.isEmpty && !isBigText(context);
    return NotebookCover(
      vivid: vivid,
      motif: motif,
      padding: compact
          ? const EdgeInsets.fromLTRB(20, 14, 20, 14)
          : EdgeInsets.all(context.wide ? 24 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (compact && isBigText(context)) ...[
            ?top,
            _label,
          ] else if (compact)
            // Pilihan buku paling lebar separuh, supaya label cukup sebaris.
            LayoutBuilder(
              builder: (context, box) => Row(
                children: [
                  Expanded(child: _label),
                  if (top != null) ...[
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: box.maxWidth / 2),
                      child: top,
                    ),
                  ],
                ],
              ),
            ),
          if (compact)
            const SizedBox(height: 4)
          else if (top != null) ...[
            top!,
            const SizedBox(height: 16),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!compact) ...[_label, const SizedBox(height: 6)],
                    _Clear(
                      on: vivid,

                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: AnimatedAmount(
                          amount,
                          format: (v) => m(v),
                          style: TextStyle(
                            color: amountColor ?? Colors.white,
                            fontSize: big,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.5,
                            height: 1.1,
                            fontFeatures: moneyFeatures,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (trend != null &&
                  trend!.length > 1 &&
                  trend!.any((v) => v != 0)) ...[
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Sparkline(
                      values: trend!,
                      width: context.wide ? 132 : 104,
                      height: compact ? 30 : 42,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      trendLabel,
                      style: const TextStyle(
                        color: Color(0xB3FFFFFF),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
          if (caption != null) ...[
            const SizedBox(height: 8),
            DefaultTextStyle.merge(
              style: const TextStyle(
                color: Color(0xD9FFFFFF),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
              child: _Clear(on: vivid, child: caption!),
            ),
          ],
          if (progress != null) ...[
            SizedBox(height: compact ? 8 : 16),
            _HeroProgress(value: progress!, label: progressLabel, clear: vivid),
          ],
          if (stats.isNotEmpty) ...[
            SizedBox(height: compact ? 10 : 16),
            // Huruf besar: angka bertumpuk, tidak dikecilkan.
            Flex(
              direction: isBigText(context) ? Axis.vertical : Axis.horizontal,
              children: [
                for (final (i, s) in stats.indexed) ...[
                  if (i > 0) const SizedBox(width: 10, height: 8),
                  if (isBigText(context)) s else Expanded(child: s),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Menahan teks supaya tidak menimpa pemandangan di sisi kanan sampul.
class _Clear extends StatelessWidget {
  const _Clear({required this.on, required this.child, this.share = .64});
  final bool on;
  final double share;
  final Widget child;
  @override
  Widget build(BuildContext context) => !on
      ? child
      : FractionallySizedBox(
          widthFactor: share,
          alignment: Alignment.centerLeft,
          child: Align(
            alignment: Alignment.centerLeft,
            heightFactor: 1,
            child: child,
          ),
        );
}

class _HeroProgress extends StatelessWidget {
  const _HeroProgress({
    required this.value,
    required this.label,
    this.clear = false,
  });
  final bool clear;
  final double value;
  final String label;
  static const _coin = 24.0;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // Tinggi tetap di luar LayoutBuilder supaya sampul bisa disejajarkan
      // dengan kotak lain (IntrinsicHeight).
      SizedBox(
        height: _coin,
        child: LayoutBuilder(
          builder: (context, box) => TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) {
              const coin = _coin;
              final x = (box.maxWidth - coin) * v;
              return Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .18),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  Container(
                    width: x + coin / 2,
                    height: 8,
                    decoration: BoxDecoration(
                      // Hampir habis atau lewat: jingga, tetap terbaca di
                      // atas semua tema.
                      color: value > .9
                          ? const Color(0xFFFF9F5A)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  // Koin dari logo menggelinding sampai bagian yang terpakai.
                  Positioned(
                    left: x,
                    child: Transform.rotate(
                      angle: x / (coin / 2),
                      child: CustomPaint(
                        size: const Size.square(coin),
                        painter: CoinPainter(rim: context.c.hero[1]),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
      const SizedBox(height: 6),
      _Clear(
        on: clear,
        share: .82,
        child: Text(
          label,
          style: const TextStyle(
            color: Color(0xCCFFFFFF),
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    ],
  );
}

/// Grafik garis mini putih untuk kartu bergradasi; titik terakhir disorot.
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    this.width = 104,
    this.height = 42,
    this.color = Colors.white,
  });
  final List<int> values;
  final double width, height;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    return Semantics(
      label: 'Grafik tren: ${values.map(m.short).join(', ')}',
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        height: height,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: Motion.of(context, const Duration(milliseconds: 1000)),
          curve: Curves.easeOutCubic,
          builder: (_, t, _) => MorphSeries(
            values: values,
            builder: (_, v) => CustomPaint(painter: _SparkPainter(v, color, t)),
          ),
        ),
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.v, this.color, this.t);
  final List<int> v;
  final Color color;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) return;
    final mx = math.max(1, v.reduce(math.max)).toDouble();
    const pad = 5.0;
    final h = size.height - pad * 2;
    Offset pt(int i) => Offset(
      pad + (size.width - pad * 2) * i / (v.length - 1),
      pad + h * (1 - v[i] / mx * t),
    );
    final path = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < v.length; i++) {
      final a = pt(i - 1), b = pt(i);
      final cx = (a.dx + b.dx) / 2;
      path.cubicTo(cx, a.dy, cx, b.dy, b.dx, b.dy);
    }
    final area = Path.from(path)
      ..lineTo(pt(v.length - 1).dx, size.height)
      ..lineTo(pt(0).dx, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: .28), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final last = pt(v.length - 1);
    canvas.drawCircle(last, 5.5, Paint()..color = color.withValues(alpha: .3));
    canvas.drawCircle(last, 3.2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SparkPainter o) =>
      o.t != t || o.v != v || o.color != color;
}

class HeroStat extends StatelessWidget {
  const HeroStat({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.color = 0xFF0CA678,
    this.plain = false,
  });
  final String label, value;

  /// Tanpa kotak, untuk sampul ringkas.
  final bool plain;

  /// Kunci ikon dan warna kotaknya.
  final String? icon;
  final int color;
  @override
  Widget build(BuildContext context) => Container(
    padding: plain
        ? EdgeInsets.zero
        : const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: plain
        ? null
        : BoxDecoration(
            color: Colors.white.withValues(alpha: .10),
            borderRadius: context.look.small,
            border: Border.all(color: Colors.white.withValues(alpha: .10)),
          ),
    child: Row(
      children: [
        if (icon != null) ...[
          context.look.painted
              ? ArtIcon(icon!, size: 25, color: paintedGold)
              : IconTile(icon: icon!, color: color, size: 29),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xB3FFFFFF),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    fontFeatures: moneyFeatures,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Tombol kaca kecil untuk dipakai di dalam HeroCard.
class GlassButton extends StatelessWidget {
  const GlassButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.trailing,
  });
  final String label;
  final IconData? icon;
  final IconData? trailing;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    // Di atas pemandangan butuh alas yang pekat.
    color: context.look.painted
        ? context.c.hero[1].withValues(alpha: .9)
        : Colors.white.withValues(alpha: .12),
    shape: StadiumBorder(
      side: BorderSide(color: Colors.white.withValues(alpha: .14)),
    ),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Container(
        // Area sentuh minimal 48 px (pedoman aksesibilitas Android).
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: Colors.white),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 4),
              Icon(trailing, size: 14, color: Colors.white),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Logo Catatku: buku catatan putih berjilid dengan huruf "C" dan koin emas
/// di atas kotak zamrud. Geometri sama dengan assets/brand/logo.svg.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: const CustomPaint(painter: BrandPainter()),
  );
}

class BrandPainter extends CustomPainter {
  const BrandPainter({this.background = true});
  final bool background;
  static const green = Color(0xFF0F6B57);
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 1024;
    canvas.save();
    canvas.scale(k);
    const full = Rect.fromLTWH(0, 0, 1024, 1024);
    if (background) {
      final rr = RRect.fromRectAndRadius(full, const Radius.circular(232));
      canvas.drawRRect(
        rr,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFF0B3B33), green, Color(0xFF1FA37F)],
            stops: [0, .55, 1],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ).createShader(full),
      );
      canvas.save();
      canvas.clipRRect(rr);
      canvas.drawCircle(
        const Offset(900, 110),
        260,
        Paint()..color = Colors.white.withValues(alpha: .06),
      );
      canvas.restore();
    }
    canvas.translate(512, 540);
    canvas.rotate(-7 * math.pi / 180);
    canvas.translate(-512, -540);
    final page = RRect.fromRectAndRadius(
      const Rect.fromLTWH(262, 236, 500, 584),
      const Radius.circular(84),
    );
    if (size.width >= 28) {
      canvas.drawRRect(
        page.shift(const Offset(0, 22)),
        Paint()
          ..color = const Color(0x59021814)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26),
      );
    }
    canvas.drawRRect(page, Paint()..color = Colors.white);
    final ring = Paint()..color = green;
    for (final x in [356.0, 492.0, 628.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, 196, 40, 96),
          const Radius.circular(20),
        ),
        ring,
      );
    }
    final a = math.atan2(102, 110);
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(530, 550), radius: 150),
      -a,
      -(2 * math.pi - 2 * a),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 84
        ..strokeCap = StrokeCap.round
        ..color = green,
    );
    canvas.drawCircle(
      const Offset(628, 550),
      52,
      Paint()
        ..shader =
            const LinearGradient(
              colors: [Color(0xFFFFD66B), Color(0xFFE9A21F)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ).createShader(
              Rect.fromCircle(center: const Offset(628, 550), radius: 52),
            ),
    );
    canvas.drawCircle(
      const Offset(628, 550),
      30,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..color = const Color(0xE6FFF3C4),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant BrandPainter o) => o.background != background;
}

/// Efek tekan: sedikit mengecil saat disentuh.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, required this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool down = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapDown: (_) => setState(() => down = true),
    onTapCancel: () => setState(() => down = false),
    onTapUp: (_) => setState(() => down = false),
    onTap: widget.onTap,
    child: AnimatedScale(
      scale: down ? .96 : 1,
      // Turun cepat mengikuti jari, kembali lebih pelan.
      duration: down ? const Duration(milliseconds: 90) : Motion.base,
      curve: down ? Curves.easeOut : Motion.curve,
      child: widget.child,
    ),
  );
}

/// Muncul dari bawah saat tab dibuka. Tab dibuka puluhan kali sehari, jadi
/// geraknya singkat dan tidak memantul.
class FadeIn extends StatelessWidget {
  const FadeIn({super.key, required this.child, this.delay = 0});
  final Widget child;
  final int delay;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return child
        .animate(delay: Duration(milliseconds: delay * 40))
        .fadeIn(duration: 220.ms, curve: Curves.easeOut)
        .moveY(begin: 12, end: 0, duration: 340.ms, curve: Motion.curve);
  }
}

/// Layar kosong bergambar: maskot Cipi dengan lencana ikon kecil.
/// Kartu yang masih kosong dalam satu baris, untuk layar dengan banyak kartu.
/// Tombol tambahnya sudah ada di judul kartu.
class EmptyLine extends StatelessWidget {
  const EmptyLine({super.key, required this.icon, required this.text});
  final String icon, text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: context.c.soft,
            borderRadius: context.look.small,
          ),
          child: ArtIcon(icon, size: 24, color: context.c.mute),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: TextStyle(color: context.c.mute, fontSize: 14),
          ),
        ),
      ],
    ),
  );
}

/// Tombol utama di bawah lembar: selebar lembar di HP supaya mudah dijangkau
/// ibu jari, secukupnya di layar lebar.
class SheetAction extends StatelessWidget {
  const SheetAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = PhB.plus,
  });
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final button = FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
    return context.wide
        ? Align(alignment: Alignment.centerLeft, child: button)
        : SizedBox(width: double.infinity, child: button);
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.subtitle,
    this.icon = 'list',
    this.action,
    this.mood = Mood.wave,
  });
  final String title, subtitle;
  final String icon;
  final Widget? action;
  final Mood mood;
  @override
  Widget build(BuildContext context) {
    final calm = MediaQuery.disableAnimationsOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
      child: Column(
        children: [
          SizedBox(
            width: 120,
            height: 108,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  top: 8,
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      color: context.c.brandSoft,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                if (!calm)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Lottie.asset(
                        'assets/lottie/twinkle.json',
                        fit: BoxFit.contain,
                        repeat: false,
                      ),
                    ),
                  ),
                if (calm)
                  Mascot(mood: mood, size: 100)
                else
                  Mascot(mood: mood, size: 100)
                      .animate(onPlay: (a) => a.repeat(reverse: true, count: 6))
                      .moveY(
                        begin: 0,
                        end: -5,
                        duration: 1400.ms,
                        curve: Curves.easeInOutSine,
                      ),
                Positioned(
                  right: 6,
                  bottom: 6,
                  child:
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: context.c.surface,
                          shape: BoxShape.circle,
                          border: Border.all(color: context.c.line),
                        ),
                        child: Glyph(icon, size: 16, color: context.c.brand),
                      ).animate().scale(
                        begin: Offset.zero,
                        delay: 250.ms,
                        duration: 420.ms,
                        curve: Curves.elasticOut,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(title, style: context.heading, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.c.mute, fontSize: 14),
          ),
          if (action != null) ...[const SizedBox(height: 14), action!],
        ],
      ),
    );
  }
}

/// Warna irisan grafik: rona kategorinya tetap, tetapi yang terlalu mirip
/// dengan irisan sebelumnya dibuat lebih gelap atau terang supaya beda.
/// Donat, keterangan, dan batang harus memakai fungsi yang sama.
List<Color> sliceColors(List<Slice> slices, {required bool dark}) =>
    distinct([for (final s in slices) toneOf(s.color, dark: dark)], dark: dark);

class Slice {
  Slice(this.label, this.value, this.color, {this.icon = 'dots', this.id});
  final String label;
  final int value;
  final int color;
  final String icon;
  final String? id;
}

/// Donat tipis dengan ujung membulat dan celah antar irisan; [center] tampil di tengah.
/// Ketuk irisan untuk menyorotnya: tengah donat menampilkan nama, jumlah, dan
/// persentase irisan itu. Ketuk lagi untuk kembali.
class Donut extends StatefulWidget {
  const Donut({
    super.key,
    required this.slices,
    this.size = 160,
    this.center,
    this.interactive = true,
  });
  final List<Slice> slices;
  final double size;
  final Widget? center;
  final bool interactive;
  @override
  State<Donut> createState() => _DonutState();
}

class _DonutState extends State<Donut> {
  /// Irisan terpilih disimpan menurut id/nama, bukan urutan, supaya saat
  /// periode atau jenis diganti sorotan tidak pindah ke kategori lain.
  String? selKey;

  static String _key(Slice s) => s.id ?? '#${s.label}';

  int? get sel {
    if (selKey == null) return null;
    final i = widget.slices.indexWhere((s) => _key(s) == selKey);
    return i < 0 ? null : i;
  }

  void _tap(Offset p) {
    final r = widget.size / 2;
    final d = p - Offset(r, r);
    final dist = d.distance;
    final stroke = r * .2;
    if (dist < r - stroke * 1.9 || dist > r + 4) {
      setState(() => selKey = null);
      return;
    }
    final total = widget.slices.fold<int>(0, (a, x) => a + x.value);
    if (total == 0) return;
    var ang = math.atan2(d.dy, d.dx) + math.pi / 2;
    if (ang < 0) ang += math.pi * 2;
    var acc = 0.0;
    for (final x in widget.slices) {
      acc += x.value / total * math.pi * 2;
      if (ang <= acc) {
        haptic(context);
        final k = _key(x);
        setState(() => selKey = selKey == k ? null : k);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final slices = widget.slices;
    final total = slices.fold<int>(0, (a, x) => a + x.value);
    final sel = this.sel;
    final s = sel == null ? null : slices[sel];
    Widget? center = widget.center;
    if (s != null) {
      final m = moneyOf(context);
      center = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            s.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: context.c.mute,
            ),
          ),
          FittedBox(
            child: Text(
              m.short(s.value),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: toneOf(s.color, dark: context.c.dark),
              ),
            ),
          ),
          Text(
            fmtPercent(s.value / math.max(1, total)),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: context.c.mute,
            ),
          ),
        ],
      );
    }
    final m = moneyOf(context);
    final summary = [
      for (final x in slices)
        '${x.label} ${m.short(x.value)} '
            '(${(x.value / math.max(1, total) * 100).round()}%)',
    ].join(', ');
    final body = SizedBox(
      width: widget.size,
      height: widget.size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Motion.of(context, const Duration(milliseconds: 800)),
        curve: Curves.easeOutCubic,
        builder: (_, t, _) => TweenAnimationBuilder<double>(
          tween: Tween(end: sel == null ? 0 : 1),
          duration: Motion.of(context, const Duration(milliseconds: 220)),
          curve: Curves.easeOut,
          builder: (_, pop, _) => Morph<_Shares>(
            value: _Shares.of(slices, dark: context.c.dark),
            lerp: _Shares.lerp,
            same: (a, b) => a == b,
            builder: (context, shares) => CustomPaint(
              painter: _DonutPainter(
                shares,
                context.c.soft,
                t,
                sel: sel,
                pop: pop,
              ),
              child: center == null
                  ? null
                  : Center(
                      child: Padding(
                        padding: EdgeInsets.all(widget.size * .2),
                        child: AnimatedSwitcher(
                          duration: Motion.of(context, Motion.quick),
                          child: KeyedSubtree(
                            key: ValueKey(sel),
                            child: center,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
    if (!widget.interactive || slices.isEmpty) {
      return Semantics(label: summary, child: body);
    }
    return Semantics(
      label: summary,
      hint: 'Ketuk irisan untuk melihat rinciannya',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) => _tap(d.localPosition),
        child: body,
      ),
    );
  }
}

/// Porsi tiap irisan (jumlahnya 1) beserta warnanya, supaya donat dan batang
/// bertumpuk bisa mengalir dari satu periode ke periode lain.
@immutable
class _Shares {
  const _Shares(this.parts, this.colors);
  factory _Shares.of(List<Slice> slices, {required bool dark}) {
    final total = slices.fold<int>(0, (a, x) => a + x.value);
    return _Shares([
      for (final s in slices) total == 0 ? 0 : s.value / total,
    ], sliceColors(slices, dark: dark));
  }
  final List<double> parts;
  final List<Color> colors;

  static _Shares lerp(_Shares a, _Shares b, double t) {
    final n = math.max(a.parts.length, b.parts.length);
    double part(_Shares s, int i) => i < s.parts.length ? s.parts[i] : 0;
    return _Shares(
      [for (var i = 0; i < n; i++) part(a, i) * (1 - t) + part(b, i) * t],
      [
        for (var i = 0; i < n; i++)
          Color.lerp(
            i < a.colors.length ? a.colors[i] : b.colors[i],
            i < b.colors.length ? b.colors[i] : a.colors[i],
            t,
          )!,
      ],
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _Shares &&
      listEquals(other.parts, parts) &&
      listEquals(other.colors, colors);
  @override
  int get hashCode =>
      Object.hash(Object.hashAll(parts), Object.hashAll(colors));
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.shares, this.empty, this.t, {this.sel, this.pop = 0});
  final _Shares shares;
  final Color empty;
  final double t, pop;
  final int? sel;
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final stroke = r * .2;
    final rect = Rect.fromCircle(
      center: Offset(r, r),
      radius: r - stroke / 2 - 3,
    );
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = empty,
    );
    final shown = shares.parts.where((p) => p > 0).length;
    final gap = shown > 1 ? stroke / (r - stroke / 2) * 1.05 : 0.0;
    var a = -math.pi / 2;
    for (final (i, part) in shares.parts.indexed) {
      final sweep = part * math.pi * 2 * t;
      if (sweep - gap > 0.001) {
        final on = sel == i;
        final dim = sel != null && !on;
        final col = shares.colors[i];
        canvas.drawArc(
          on ? rect.inflate(3 * pop) : rect,
          a + gap / 2,
          sweep - gap,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = on ? stroke + 6 * pop : stroke
            ..color = dim ? col.withValues(alpha: 1 - .6 * pop) : col,
        );
      }
      a += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter o) =>
      o.t != t ||
      o.shares != shares ||
      o.empty != empty ||
      o.sel != sel ||
      o.pop != pop;
}

/// Cincin progres (target tabungan, anggaran).
class Ring extends StatelessWidget {
  const Ring({
    super.key,
    required this.value,
    required this.color,
    this.size = 56,
    this.stroke = 6,
    this.child,
  });
  final double value;
  final Color color;
  final double size, stroke;
  final Widget? child;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
      duration: Motion.of(context, const Duration(milliseconds: 800)),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => CustomPaint(
        painter: _RingPainter(v, color, context.c.soft, stroke),
        child: child == null ? null : Center(child: child),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.color, this.track, this.stroke);
  final double v, stroke;
  final Color color, track;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.width / 2 - stroke / 2,
    );
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track,
    );
    if (v > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * v,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter o) => o.v != v || o.color != color;
}

class Legend extends StatelessWidget {
  const Legend({super.key, required this.slices, this.max = 5});
  final List<Slice> slices;
  final int max;
  @override
  Widget build(BuildContext context) {
    final total = slices.fold<int>(0, (s, x) => s + x.value);
    if (total == 0) {
      return Text(
        'Belum ada catatan di periode ini',
        style: TextStyle(color: context.c.mute),
      );
    }
    // Huruf besar: persen turun ke bawah nama, bukan mendorongnya keluar.
    final big = isBigText(context);
    Widget percent(Slice s) => Text(
      fmtPercent(s.value / total),
      style: TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 14,
        color: context.c.mute,
        fontFeatures: moneyFeatures,
      ),
    );
    final colors = sliceColors(slices, dark: context.c.dark);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, s) in slices.take(max).indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: colors[i],
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.label,
                        maxLines: isBigText(context) ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      if (big) percent(s),
                    ],
                  ),
                ),
                if (!big) ...[const SizedBox(width: 8), percent(s)],
              ],
            ),
          ),
        if (slices.length > max)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 0, 4),
            child: Text(
              '${slices.length - max} lainnya',
              style: TextStyle(fontSize: 13, color: context.c.mute),
            ),
          ),
      ],
    );
  }
}

/// Grafik garis halus (kurva) dengan isian gradasi.
class LineChart extends StatelessWidget {
  const LineChart({
    super.key,
    required this.values,
    required this.labels,
    required this.color,
    this.height = 180,
    this.zeroBased = true,
    this.markLowest = false,
    this.format,
  });
  final List<int> values;
  final List<String> labels;
  final Color color;
  final double height;

  /// Skala selalu memuat nol. Matikan hanya untuk grafik harga atau nilai aset;
  /// isian di bawah garis lalu dihilangkan supaya tidak terbaca sebagai jumlah.
  final bool zeroBased;

  /// Sorot titik terendah (bukan tertinggi), mis. untuk perkiraan saldo.
  final bool markLowest;
  final String Function(int)? format;
  @override
  Widget build(BuildContext context) => Semantics(
    label: [
      for (var i = 0; i < values.length && i < labels.length; i++)
        if (labels[i].isNotEmpty)
          '${labels[i]}: ${format?.call(values[i]) ?? moneyOf(context).short(values[i])}',
    ].join(', '),
    child: SizedBox(
      height: height,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Motion.of(context, const Duration(milliseconds: 900)),
        curve: Curves.easeOutCubic,
        builder: (_, t, _) => MorphSeries(
          values: values,
          builder: (context, v) => CustomPaint(
            size: Size.infinite,
            painter: _LinePainter(
              v,
              labels,
              color,
              context.c.mute,
              context.c.line,
              context.c.surface,
              zeroBased,
              format ?? (v) => '$v',
              t,
              lowest: markLowest,
              warn: context.c.expense,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Batas atas dan bawah sumbu grafik garis. Dengan [zero], nol selalu termasuk
/// supaya penurunan kecil tidak terlihat seperti habis.
({double lo, double hi}) chartRange(List<int> v, {required bool zero}) {
  var lo = v.reduce(math.min).toDouble(), hi = v.reduce(math.max).toDouble();
  if (zero) {
    lo = math.min(lo, 0);
    hi = math.max(hi, 0);
  }
  return (lo: lo, hi: hi);
}

class _LinePainter extends CustomPainter {
  _LinePainter(
    this.v,
    this.l,
    this.color,
    this.mute,
    this.line,
    this.surface,
    this.zero,
    this.fmt,
    this.t, {
    this.lowest = false,
    required this.warn,
  });
  final bool lowest;
  final Color warn;
  final List<int> v;
  final List<String> l;
  final Color color, mute, line, surface;
  final bool zero;
  final String Function(int) fmt;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    if (v.isEmpty) return;
    const mr = 4.0, mt = 26.0, mb = 24.0;
    final h = size.height - mt - mb;
    final (lo: mn, hi: mx) = chartRange(v, zero: zero);
    // Angka sumbu di kiri: atas, tengah, bawah. Yang kembar cukup sekali.
    final axis = <(double, TextPainter)>[];
    final seen = <String>{};
    for (final k in mx == mn ? const [2] : const [0, 2, 1]) {
      final s = fmt((mx - (mx - mn) * k / 2).round());
      if (seen.add(s)) axis.add((mt + h * k / 2, _label(s, mute)));
    }
    final ml = axis.fold(0.0, (a, x) => math.max(a, x.$2.width)) + 10;
    for (final (yy, tp) in axis) {
      tp.paint(canvas, Offset(ml - 10 - tp.width, yy - tp.height / 2));
    }
    final w = size.width - ml - mr;
    final span = (mx - mn) == 0 ? 1.0 : mx - mn;
    double x(int i) => ml + (v.length < 2 ? w / 2 : w * i / (v.length - 1));
    double y(int i) => mt + h * (1 - (v[i] - mn) / span * t);
    final dash = Paint()
      ..color = line
      ..strokeWidth = 1;
    for (var k = 0; k <= 2; k++) {
      final yy = mt + h * k / 2;
      for (var xx = ml; xx < ml + w; xx += 6) {
        canvas.drawLine(
          Offset(xx, yy),
          Offset(math.min(xx + 3, ml + w), yy),
          dash,
        );
      }
    }
    // Garis nol bila nilainya sempat minus.
    if (mn < 0 && mx > 0) {
      final z = mt + h * (1 + mn / span * t);
      canvas.drawLine(
        Offset(ml, z),
        Offset(ml + w, z),
        Paint()
          ..color = warn.withValues(alpha: .5)
          ..strokeWidth = 1.2,
      );
    }
    final path = Path()..moveTo(x(0), y(0));
    for (var i = 1; i < v.length; i++) {
      final cx = (x(i - 1) + x(i)) / 2;
      path.cubicTo(cx, y(i - 1), cx, y(i), x(i), y(i));
    }
    // Isian berhenti di garis nol, juga saat nilainya minus.
    final base = mt + h * (1 + mn / span * t);
    final area = Path.from(path)
      ..lineTo(x(v.length - 1), base)
      ..lineTo(x(0), base)
      ..close();
    if (zero) {
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: .22),
              color.withValues(alpha: .04),
            ],
          ).createShader(Rect.fromLTWH(0, mt, size.width, h)),
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    final mi = v.indexOf(v.reduce(lowest ? math.min : math.max));
    if (mx > 0 || lowest) {
      final pt = Offset(x(mi), y(mi));
      canvas.drawCircle(pt, 6, Paint()..color = surface);
      canvas.drawCircle(
        pt,
        4,
        Paint()..color = lowest && v[mi] < 0 ? warn : color,
      );
      _text(
        canvas,
        fmt(v[mi]),
        Offset(x(mi).clamp(ml + 26, size.width - 34), y(mi) - 22),
        mute,
        center: true,
      );
    }
    final step = (v.length / (size.width < 520 ? 4 : 7)).ceil().clamp(1, 999);
    for (var i = 0; i < l.length; i += step) {
      _text(
        canvas,
        l[i],
        Offset(x(i).clamp(ml + 12, size.width - 18), size.height - 16),
        mute,
        center: true,
      );
    }
  }

  TextPainter _label(String s, Color col) => TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        color: col,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        fontFamily: kFont,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  void _text(Canvas c, String s, Offset o, Color col, {bool center = false}) {
    final tp = _label(s, col);
    tp.paint(c, Offset(center ? o.dx - tp.width / 2 : o.dx, o.dy));
  }

  @override
  bool shouldRepaint(covariant _LinePainter o) =>
      o.t != t ||
      o.v != v ||
      o.color != color ||
      o.lowest != lowest ||
      o.zero != zero;
}

/// Batang [Histogram], bergradasi lembut: pekat di puncak, ringan di kaki.
class _BarsPainter extends CustomPainter {
  _BarsPainter(
    this.v, {
    required this.t,
    required this.color,
    required this.surface,
    required this.empty,
    this.highlight,
  });
  final List<int> v;
  final double t;
  final Color color, surface, empty;
  final int? highlight;
  @override
  void paint(Canvas canvas, Size size) {
    if (v.isEmpty) return;
    final top = math.max(1, v.reduce(math.max));
    final step = size.width / v.length;
    final dense = v.length > 20;
    final gap = dense ? 1.2 : 3.0;
    for (final (i, x) in v.indexed) {
      final h = math.max(4.0, size.height * x / top * t);
      final rect = Rect.fromLTWH(
        step * i + gap,
        size.height - h,
        math.max(0, step - gap * 2),
        h,
      );
      final on = highlight == null || highlight == i;
      final paint = Paint();
      if (x == 0) {
        paint.color = empty;
      } else {
        paint.shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(surface, color, on ? 1 : .45)!,
            Color.lerp(surface, color, on ? .62 : .25)!,
          ],
        ).createShader(rect);
      }
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          rect,
          topLeft: Radius.circular(dense ? 3 : 6),
          topRight: Radius.circular(dense ? 3 : 6),
          bottomLeft: const Radius.circular(2),
          bottomRight: const Radius.circular(2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter o) =>
      o.t != t ||
      !listEquals(o.v, v) ||
      o.color != color ||
      o.surface != surface ||
      o.empty != empty ||
      o.highlight != highlight;
}

class Histogram extends StatelessWidget {
  const Histogram({
    super.key,
    required this.values,
    required this.labels,
    required this.color,
    this.highlight,
    this.height = 140,
  });
  final List<int> values;
  final List<String> labels;
  final Color color;
  final int? highlight;
  final double height;

  @override
  Widget build(BuildContext context) {
    final step = (labels.length / 6).ceil().clamp(1, 999);
    final style = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: context.c.mute,
    );
    final m = moneyOf(context);
    return Column(
      children: [
        SizedBox(
          height: height,
          child: Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: Motion.of(
                      context,
                      const Duration(milliseconds: 700),
                    ),
                    curve: Curves.easeOutCubic,
                    builder: (_, t, _) => MorphSeries(
                      values: values,
                      builder: (context, v) => CustomPaint(
                        painter: _BarsPainter(
                          v,
                          t: t,
                          color: color,
                          surface: context.c.surface,
                          empty: context.c.soft,
                          highlight: highlight,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < values.length; i++)
                    Expanded(
                      child: Tooltip(
                        message: '${labels[i]}: ${m.tight(values[i])}',
                        child: const SizedBox.expand(),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // Sedikit batang: tiap label tepat di bawah batangnya.
        if (labels.length <= 7)
          Row(
            children: [
              for (final x in labels)
                Expanded(
                  child: Text(
                    x,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: style,
                  ),
                ),
            ],
          )
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < labels.length; i += step)
                Text(labels[i], style: style),
            ],
          ),
      ],
    );
  }
}

class ProgressBar extends StatelessWidget {
  const ProgressBar({
    super.key,
    required this.value,
    required this.color,
    this.height = 8,
  });
  final double value;
  final Color color;
  final double height;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: TweenAnimationBuilder<double>(
      tween: Tween(
        begin: 0,
        end: value.isFinite ? value.clamp(0, 1).toDouble() : 0,
      ),
      duration: Motion.of(context, const Duration(milliseconds: 700)),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) =>
          CustomPaint(painter: _TrackPainter(v, color, context.c.soft)),
    ),
  );
}

/// Batang kemajuan. Digambar, bukan diatur lebarnya: selama bergerak susunan
/// layar di sekitarnya tidak perlu dihitung ulang.
class _TrackPainter extends CustomPainter {
  _TrackPainter(this.v, this.color, this.track);
  final double v;
  final Color color, track;
  @override
  void paint(Canvas canvas, Size size) {
    final round = Radius.circular(size.height / 2);
    void bar(double w, Color c) => canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, size.height), round),
      Paint()..color = c,
    );
    bar(size.width, track);
    if (v > 0) bar(size.width * v, color);
  }

  @override
  bool shouldRepaint(_TrackPainter o) =>
      o.v != v || o.color != color || o.track != track;
}

/// Batang bertumpuk: komposisi beberapa bagian dalam satu garis.
class StackedBar extends StatelessWidget {
  const StackedBar({super.key, required this.slices, this.height = 16});
  final List<Slice> slices;
  final double height;
  @override
  Widget build(BuildContext context) {
    final list = slices.where((s) => s.value > 0).toList();
    final total = list.fold(0, (a, s) => a + s.value);
    if (total == 0) return SizedBox(height: height);
    return LayoutBuilder(
      builder: (context, box) => Morph<_Shares>(
        value: _Shares.of(list, dark: context.c.dark),
        lerp: _Shares.lerp,
        same: (a, b) => a == b,
        builder: (context, shares) {
          const gap = 3.0, least = 4.0;
          final n = shares.parts.length;
          final room = math.max(0.0, box.maxWidth - gap * (n - 1));
          // Bagian kecil tetap terlihat; sisanya dibagi sesuai nilainya.
          final raw = [for (final p in shares.parts) math.max(least, room * p)];
          final k = room / raw.fold(0.0, (a, b) => a + b);
          return Row(
            children: [
              for (var i = 0; i < n; i++) ...[
                if (i > 0) const SizedBox(width: gap),
                Container(
                  width: raw[i] * k,
                  height: height,
                  decoration: BoxDecoration(
                    color: shares.colors[i],
                    borderRadius: BorderRadius.horizontal(
                      left: Radius.circular(i == 0 ? height / 2 : 3),
                      right: Radius.circular(i == n - 1 ? height / 2 : 3),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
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

/// Warna grafik: pengeluaran memakai cokelat soga, bukan merah peringatan.
Color chartColor(BuildContext c, TxKind k) =>
    k == TxKind.expense ? c.c.spend : kindColor(c, k);
