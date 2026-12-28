/// Lemari baju Cipi, tumbuhnya lukisan Beranda, dan ucapan hari raya.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart' show ymd;
import '../../domain/game.dart';
import '../../domain/outfit.dart';
import '../../domain/season.dart';
import '../widgets/common.dart';
import '../widgets/live_cover.dart';
import '../widgets/mascot.dart';
import 'game.dart' show badgeProgressOf;
import 'managers.dart' show panelBody;
import 'story_sheet.dart' show Nudge;

Future<void> openWardrobe(BuildContext context) =>
    showPanel(context, (_) => const WardrobeSheet());

class WardrobeSheet extends StatelessWidget {
  const WardrobeSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final s = r.settings;
    final c = context.c;
    final chosen = chosenWear(s.extra['cipi']);
    final prog = badgeProgressOf(r);
    bool open(Wear w) {
      final p = prog[w.badge]!;
      // Lencana yang pernah didapat tidak mengunci bajunya lagi.
      return p.$1 >= p.$2 ||
          (s.extra['badges'] as Map?)?.containsKey(w.badge) == true ||
          chosen.contains(w);
    }

    void pick(Wear w) {
      if (!open(w)) {
        final b = badges.firstWhere((b) => b.id == w.badge);
        toast(context, 'Terbuka dengan lencana "${b.title}": ${b.desc}');
        return;
      }
      final map = {for (final x in chosen) x.slot.name: x.name};
      chosen.contains(w) ? map.remove(w.slot.name) : map[w.slot.name] = w.name;
      s.extra['cipi'] = map;
      haptic(context);
      r.saveSettings();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Baju Cipi',
          subtitle: 'Terbuka satu per satu lewat lencana',
        ),
        panelBody([
          Center(
            child: Mascot(mood: Mood.wave, size: 150, wear: chosen),
          ),
          for (final slot in Slot.values) ...[
            const SizedBox(height: 16),
            Text(slot.label, style: context.heading),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final w in Wear.values)
                  if (w.slot == slot && w.badge != null)
                    _WearTile(
                      w,
                      on: chosen.contains(w),
                      open: open(w),
                      onTap: () => pick(w),
                    ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Text(
            'Di hari ulang tahunmu dan bulan Agustus, Cipi berdandan sendiri.',
            style: TextStyle(color: c.mute, fontSize: 13),
          ),
        ]),
      ],
    );
  }
}

class _WearTile extends StatelessWidget {
  const _WearTile(
    this.w, {
    required this.on,
    required this.open,
    required this.onTap,
  });
  final Wear w;
  final bool on, open;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      selected: on,
      label: open ? w.label : '${w.label}, masih terkunci',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: context.look.small,
        onTap: onTap,
        child: Container(
          width: 100,
          padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
          decoration: BoxDecoration(
            color: on ? c.brandSoft : c.surface,
            borderRadius: context.look.small,
            border: Border.all(color: on ? c.brand : c.line, width: on ? 2 : 1),
          ),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Opacity(
                    opacity: open ? 1 : .45,
                    child: CustomPaint(
                      size: const Size.square(58),
                      painter: MascotPainter(Mood.wave, 0, {w}),
                    ),
                  ),
                  if (!open)
                    Positioned(
                      right: -12,
                      top: 0,
                      child: Icon(PhB.lockKey, size: 15, color: c.mute),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                w.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                  color: open ? c.ink : c.mute,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pintu ke lemari Cipi, di bawah lencana.
class WardrobeCard extends StatelessWidget {
  const WardrobeCard({super.key});
  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
    onTap: () => openWardrobe(context),
    child: Row(
      children: [
        const Mascot(size: 48),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Baju Cipi',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                'Topi, kacamata, dan syal dari lencanamu',
                style: TextStyle(color: context.c.mute, fontSize: 13),
              ),
            ],
          ),
        ),
        Icon(PhB.caretRight, size: 16, color: context.c.mute),
      ],
    ),
  );
}

/// Kemajuan lukisan Beranda. Hanya di tema yang punya lukisan.
class GardenCard extends StatelessWidget {
  const GardenCard({super.key});
  @override
  Widget build(BuildContext context) {
    if (!context.look.painted) return const SizedBox.shrink();
    final c = context.c;
    final days = recordedDaysOf(context.repo);
    final stage = gardenStage(days);
    final next = stage < gardenStages.length ? gardenStages[stage] : null;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: AppCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              next == null
                  ? 'Lukisan Berandamu sudah lengkap'
                  : stage == 0
                  ? 'Lukisan Berandamu akan tumbuh'
                  : 'Lukisan Berandamu tumbuh: ${gardenStages[stage - 1].$2.toLowerCase()}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            ProgressBar(
              value: next == null ? 1 : days / next.$1,
              color: c.brand,
            ),
            const SizedBox(height: 6),
            Text(
              next == null
                  ? '$days hari mencatat. Terima kasih sudah merawatnya.'
                  : '${next.$1 - days} hari mencatat lagi: ${next.$2.toLowerCase()}. '
                        'Hari yang terlewat tidak membuatnya layu.',
              style: TextStyle(color: c.mute, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ucapan ulang tahun, Ramadan, Lebaran, dan 17 Agustus di Beranda.
Widget? greetingBanner(BuildContext context, DateTime now) {
  final r = context.repo;
  final s = r.settings;
  final season = seasonFor(r, now);
  if (season == null) return null;
  final name = (r.profile?.name ?? '').trim().split(RegExp(r'\s+')).first;
  final (title, line) = switch (season) {
    Season.birthday => (
      name.isEmpty ? 'Selamat ulang tahun!' : 'Selamat ulang tahun, $name!',
      'Semoga sehat, tenang, dan rezekinya lancar.',
    ),
    Season.ramadan => (
      'Selamat menjalankan ibadah Ramadan',
      'Semoga lancar puasanya dan terjaga belanjanya.',
    ),
    Season.lebaran => (
      'Selamat Idulfitri',
      'Mohon maaf lahir dan batin dari Cipi.',
    ),
    Season.agustus => ('Dirgahayu Indonesia!', 'Merdeka juga dari utang, ya.'),
  };
  // Agustus dihias sebulan, ucapannya hanya di harinya.
  if (season == Season.agustus && now.day != 17) return null;
  final key = switch (season) {
    Season.birthday || Season.agustus => '${season.name}:${ymd(now)}',
    // Lebaran bisa jatuh di pergantian tahun; cukup sekali per musim.
    _ => '${season.name}:${now.year * 12 + now.month}',
  };
  final seen = s.extra['greeted'];
  if (seen == key) return null;
  return Nudge(
    lead: const Mascot(mood: Mood.celebrate, size: 64),
    eyebrow: 'Dari Cipi',
    title: title,
    line: line,
    onClose: () {
      s.extra['greeted'] = key;
      r.saveSettings();
    },
  );
}
