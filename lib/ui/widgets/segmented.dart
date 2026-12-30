import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/theme.dart';

/// Pilihan bersegmen dengan penanda yang bergeser. Pemakaiannya sama dengan
/// SegmentedButton bawaan (satu pilihan), hanya bentuknya milik Celengin.
class Segmented<T> extends StatelessWidget {
  const Segmented({
    super.key,
    required this.segments,
    required this.selected,
    required this.onSelectionChanged,
  });
  final List<ButtonSegment<T>> segments;
  final Set<T> selected;
  final ValueChanged<Set<T>>? onSelectionChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final n = segments.length;
    final at = segments.indexWhere((s) => selected.contains(s.value));
    final dur = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 240);

    Widget item(ButtonSegment<T> s, bool on) {
      final fg = on ? c.onBrand : c.mute;
      final body = Semantics(
        button: true,
        selected: on,
        inMutuallyExclusiveGroup: true,
        label: s.label == null ? s.tooltip : null,
        child: InkWell(
          borderRadius: context.look.small,
          onTap: onSelectionChanged == null || !s.enabled
              ? null
              : () {
                  if (!on) onSelectionChanged!({s.value});
                },
          child: Padding(
            // Pilihan berisi ikon saja tetap selebar 48 px untuk jari.
            padding: EdgeInsets.symmetric(
              horizontal: s.label == null ? 16 : 12,
            ),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: IconTheme.merge(
                  data: IconThemeData(color: fg, size: 18),
                  child: DefaultTextStyle.merge(
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: kFont,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ?s.icon,
                        if (s.icon != null && s.label != null)
                          const SizedBox(width: 6),
                        ?s.label,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      return s.tooltip == null || s.label == null && s.tooltip!.isEmpty
          ? body
          : Tooltip(
              message: s.tooltip,
              excludeFromSemantics: true,
              child: body,
            );
    }

    return Material(
      type: MaterialType.transparency,
      child: IntrinsicWidth(
        // Tampak 40 px, area sentuh tetap 48 px.
        child: SizedBox(
          height: 48,
          child: Stack(
            children: [
              Positioned.fill(
                top: 4,
                bottom: 4,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: c.soft,
                    borderRadius: context.look.small,
                    border: Border.all(color: c.line),
                  ),
                ),
              ),
              if (at >= 0)
                Positioned.fill(
                  top: 7,
                  bottom: 7,
                  left: 3,
                  right: 3,
                  child: AnimatedAlign(
                    duration: dur,
                    curve: Curves.easeOutCubic,
                    alignment: Alignment(n == 1 ? 0 : at / (n - 1) * 2 - 1, 0),
                    child: FractionallySizedBox(
                      widthFactor: 1 / n,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: c.brand,
                          borderRadius: context.look.small,
                        ),
                      ),
                    ),
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, s) in segments.indexed)
                    Expanded(child: item(s, i == at)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
