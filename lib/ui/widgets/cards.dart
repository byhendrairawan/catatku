import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

export '../../platform/sfx.dart' show Sfx;
export 'cover.dart' show KawungPainter, Motif, NotebookCover;
export 'mascot.dart' show Mascot, Mood;
export 'motion.dart';
export 'segmented.dart' show Segmented;
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import 'badges.dart';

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
    this.bleed = 0,
  });

  /// Isi melewati bantalan kanan sejauh ini. Dipakai daftar yang barisnya
  /// punya ruang sentuh sendiri, supaya angkanya segaris dengan tombol judul.
  final double bleed;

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
    final slim = row ? SectionTitle.liftOf(context) : 0.0;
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
          SizedBox(
            height: slim > 0 && subtitle == null ? math.max(2, 12 - slim) : 12,
          ),
          Padding(
            padding: EdgeInsets.only(
              left: padding.left,
              right: math.max(0, padding.right - bleed),
            ),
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

/// Kolom cari yang sebaris dengan judul halaman di layar lebar.
class TitleSearch extends StatelessWidget {
  const TitleSearch({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      SizedBox(width: 340, height: 44, child: child);
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.subtitle, this.trailing});
  final String text;
  final String? subtitle;
  final Widget? trailing;

  static final _lines = <(TextStyle, TextScaler), double>{};

  /// Jarak dari atas area sentuh tombol (48 px) ke atas judul, supaya baris
  /// pertama judul dan tombolnya setengah tinggi yang sama.
  static double liftOf(BuildContext context) {
    final key = (context.heading, MediaQuery.textScalerOf(context));
    final line = _lines[key] ??= (TextPainter(
      text: TextSpan(text: 'Ag', style: key.$1),
      textScaler: key.$2,
      textDirection: TextDirection.ltr,
    )..layout()).height;
    return math.max(0, (48 - line) / 2);
  }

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
    if (trailing == null) return head;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: liftOf(context)),
            child: head,
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(widthFactor: 1, heightFactor: 1, child: trailing),
        ),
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

  /// Tombol langsung di atas halaman, bukan di dalam kartu. Diberi
  /// alas supaya terbaca saat melewati gambar (bunga, awan).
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
                indent: 76,
                endIndent: 20,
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
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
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
