import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/theme.dart';
import 'common.dart';

/// Lencana tingkat: ikon dengan deretan titik di bawahnya. Titik yang terisi
/// menunjukkan tingkat ke berapa. Dipakai level belanja dan level kekayaan.
class LevelBadge extends StatelessWidget {
  const LevelBadge({
    super.key,
    required this.icon,
    required this.color,
    required this.step,
    required this.steps,
    this.size = 56,
  });
  final String icon;
  final int color;

  /// Tingkat yang dicapai, 1 sampai [steps].
  final int step, steps;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    // Tujuh titik pun tetap muat selebar ikonnya.
    final dot = (size / (steps * 1.6)).clamp(3.0, 7.0);
    return Semantics(
      label: 'Tingkat $step dari $steps',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconTile(icon: icon, color: color, size: size),
          SizedBox(height: dot),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 1; i <= steps; i++) ...[
                if (i > 1) SizedBox(width: dot * .5),
                Container(
                  width: dot,
                  height: dot,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i <= step ? toneOf(color, dark: c.dark) : c.line,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Kartu tingkat: lencana, julukan sebagai judul, dan satu kalimat alasan.
class LevelCard extends StatelessWidget {
  const LevelCard({
    super.key,
    required this.icon,
    required this.color,
    required this.step,
    required this.steps,
    required this.eyebrow,
    required this.title,
    required this.line,
    this.onTap,
    this.onClose,
  });
  final String icon;
  final int color, step, steps;

  /// Keterangan kecil di atas julukan, mis. "Level belanja Desember".
  final String eyebrow, title, line;
  final VoidCallback? onTap;

  /// Bila diisi, tombol tutup menggantikan tanda panah.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AppCard(
      padding: EdgeInsets.fromLTRB(16, 16, onClose == null ? 16 : 4, 16),
      onTap: onTap,
      child: Row(
        children: [
          LevelBadge(icon: icon, color: color, step: step, steps: steps),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(eyebrow, style: TextStyle(color: c.mute, fontSize: 13)),
                const SizedBox(height: 2),
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 2),
                Text(line, style: TextStyle(color: c.mute, fontSize: 13)),
              ],
            ),
          ),
          if (onClose != null)
            IconButton(
              tooltip: 'Tutup',
              onPressed: onClose,
              icon: Icon(PhB.x, size: 16, color: c.mute),
            )
          else if (onTap != null) ...[
            const SizedBox(width: 8),
            Icon(PhB.caretRight, size: 16, color: c.faint),
          ],
        ],
      ),
    );
  }
}
