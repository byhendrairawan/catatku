import 'dart:async';

import 'package:material_ui/material_ui.dart';

export '../../platform/sfx.dart' show Sfx;
export 'cover.dart' show KawungPainter, Motif, NotebookCover;
export 'mascot.dart' show Mascot, Mood;
export 'motion.dart';
export 'segmented.dart' show Segmented;
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../domain/feature_guide.dart' show guideFor;
import '../sheets/guide_sheet.dart' show openGuide;
import 'badges.dart';
import 'brand.dart';
import 'cards.dart';
import 'charts.dart';
import 'feedback.dart';
import 'hero_card.dart';
import 'motion.dart';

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
        // Panduan fitur ini, bila ada.
        if (guideFor(title) != null)
          IconButton(
            tooltip: 'Cara pakai',
            onPressed: () => openGuide(context, focus: title),
            icon: Icon(PhB.info, color: context.c.mute),
          ),
        IconButton(
          tooltip: 'Tutup',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: Icon(PhR.x, color: context.c.mute),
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
