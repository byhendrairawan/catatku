/// Pelengkap target tabungan: foto impian yang makin jelas seiring terkumpul,
/// dan papan nabung 52 minggu.
library;

import 'dart:math' as math;

import 'dart:typed_data';
import 'dart:ui' show ImageFilter, TileMode;

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/week_save.dart';
import '../../platform/attach.dart' show canUseCamera;
import '../../platform/profile_photo.dart';
import '../widgets/common.dart';
import '../widgets/fx.dart';
import 'form_parts.dart';
import 'input_parts.dart';
import 'goal_sheets.dart';

// ================================================================ foto impian

/// Foto yang buram saat target masih kosong dan jernih saat tercapai.
class DreamPhoto extends StatelessWidget {
  const DreamPhoto(this.photo, {super.key, required this.progress, this.label});
  final Uint8List photo;

  /// 0..1.
  final double progress;

  /// Untuk pembaca layar; null = hiasan.
  final String? label;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final left = 1 - progress.clamp(0.0, 1.0);
      // Mengikuti ukurannya, supaya buramnya sama di kartu kecil dan besar.
      final sigma = left * box.biggest.shortestSide * .13;
      final img = Image.memory(
        photo,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        semanticLabel: label,
        excludeFromSemantics: label == null,
        errorBuilder: (_, _, _) => const SizedBox(),
      );
      return RepaintBoundary(
        child: ClipRect(
          child: SizedBox.expand(
            child: sigma < .3
                ? img
                : ImageFiltered(
                    imageFilter: ImageFilter.blur(
                      sigmaX: sigma,
                      sigmaY: sigma,
                      tileMode: TileMode.clamp,
                    ),
                    child: img,
                  ),
          ),
        ),
      );
    },
  );
}

/// Foto besar di rincian target, dengan persen di sudutnya.
class DreamBanner extends StatelessWidget {
  const DreamBanner(this.g, this.photo, {super.key});
  final Goal g;
  final Uint8List photo;
  @override
  Widget build(BuildContext context) {
    final p = g.target <= 0 ? 0.0 : g.saved / g.target;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: context.look.card,
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: Stack(
              fit: StackFit.expand,
              children: [
                DreamPhoto(photo, progress: p, label: 'Foto ${g.name}'),
                Positioned(
                  left: 12,
                  bottom: 12,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .62),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Text(
                        // Dibulatkan ke bawah: 100% hanya bila tercapai.
                        '${(p * 100).floor()}%',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        ProgressBar(
          value: p.clamp(0, 1).toDouble(),
          color: toneOf(g.color, dark: context.c.dark),
          height: 8,
        ),
        if (!g.done) ...[
          const SizedBox(height: 8),
          Text(
            'Fotonya makin jelas setiap kali kamu menyetor.',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.c.mute, fontSize: 13),
          ),
        ],
      ],
    );
  }
}

/// Memilih foto impian. Mengembalikan null bila batal; daftar kosong berarti
/// fotonya dihapus.
Future<Uint8List?> pickDreamPhoto(
  BuildContext context, {
  required bool has,
}) async {
  var src = 'galeri';
  if (canUseCamera || has) {
    final v = await choose(context, 'Foto impian', [
      ('galeri', 'Pilih dari galeri'),
      if (canUseCamera) ('kamera', 'Ambil foto'),
      if (has) ('hapus', 'Hapus foto'),
    ], '');
    if (v == null) return null;
    src = v;
  }
  if (src == 'hapus') return Uint8List(0);
  try {
    return await pickDream(camera: src == 'kamera');
  } catch (e) {
    debugPrint('Foto impian gagal: $e');
    if (context.mounted) {
      toast(context, 'Foto itu tidak bisa dibuka. Coba foto lain.');
    }
    return null;
  }
}

/// Baris foto impian di lembar ubah target.
class DreamField extends StatelessWidget {
  const DreamField({super.key, required this.photo, required this.onChanged});
  final Uint8List? photo;
  final ValueChanged<Uint8List?> onChanged;
  @override
  Widget build(BuildContext context) {
    final p = photo;
    return InkWell(
      borderRadius: context.look.small,
      onTap: () => once(context, () async {
        final v = await pickDreamPhoto(context, has: p != null);
        if (v != null) onChanged(v.isEmpty ? null : v);
      }),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 72,
                height: 54,
                child: p == null
                    ? ColoredBox(
                        color: context.c.soft,
                        child: Icon(PhR.camera, color: context.c.mute),
                      )
                    : DreamPhoto(p, progress: 1),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p == null ? 'Pasang foto impian' : 'Foto impian',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    'Buram dulu, lalu makin jelas seiring tabungan terisi',
                    style: TextStyle(color: context.c.mute, fontSize: 13),
                  ),
                ],
              ),
            ),
            Icon(PhB.caretRight, size: 16, color: context.c.faint),
          ],
        ),
      ),
    );
  }
}

// ================================================================ 52 minggu

Future<void> openWeekSave(BuildContext context) =>
    showPanel(context, (_) => const WeekSaveSetup());

class WeekSaveSetup extends StatefulWidget {
  const WeekSaveSetup({super.key});
  @override
  State<WeekSaveSetup> createState() => _WeekSaveSetupState();
}

class _WeekSaveSetupState extends State<WeekSaveSetup> {
  final name = TextEditingController(text: 'Nabung 52 minggu');
  final step = TextEditingController(text: fmtInput(10000));
  WeekShape shape = WeekShape.up;
  late DateTime start = DateUtils.dateOnly(DateTime.now());

  @override
  void dispose() {
    name.dispose();
    step.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final plan = WeekPlan(
      step: parseAmount(step.text),
      start: start,
      shape: shape,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Nabung 52 minggu',
          subtitle: 'Sisihkan sedikit tiap minggu, centang kotaknya',
        ),
        panelBody([
          TextField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Nama'),
          ),
          const SizedBox(height: 14),
          Segmented<WeekShape>(
            segments: [
              for (final s in WeekShape.values)
                ButtonSegment(value: s, label: Text(s.label)),
            ],
            selected: {shape},
            onSelectionChanged: (v) => setState(() => shape = v.first),
          ),
          const SizedBox(height: 6),
          Text(
            shape.hint,
            style: TextStyle(color: context.c.mute, fontSize: 13),
          ),
          const SizedBox(height: 14),
          ListenableBuilder(
            listenable: step,
            builder: (context, _) => moneyField(
              context,
              step,
              shape == WeekShape.flat ? 'Per minggu' : 'Selisih tiap minggu',
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final v in const [1000, 5000, 10000, 20000, 50000])
                ActionChip(
                  label: Text(m.plain(v)),
                  onPressed: () => step.text = fmtInput(v),
                ),
            ],
          ),
          const SizedBox(height: 12),
          dateChip(
            context,
            'Mulai',
            start,
            (d) => setState(() => start = d ?? start),
            clearable: false,
          ),
          const SizedBox(height: 14),
          ListenableBuilder(
            listenable: step,
            builder: (context, _) {
              final p = WeekPlan(
                step: parseAmount(step.text),
                start: plan.start,
                shape: plan.shape,
              );
              if (p.step <= 0) return const SizedBox.shrink();
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: context.c.brandSoft,
                  borderRadius: context.look.small,
                ),
                child: Text(
                  'Minggu pertama ${m.plain(p.amountOf(0))}, minggu terakhir '
                  '${m.plain(p.amountOf(weekCount - 1))}. Terkumpul '
                  '${m.plain(p.total)} pada ${fdate(p.end)}.',
                  style: const TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 14,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => once(context, _save),
            icon: const Icon(PhB.flag),
            label: const Text('Mulai menabung'),
          ),
        ]),
      ],
    );
  }

  Future<void> _save() async {
    final p = WeekPlan(
      step: parseAmount(step.text),
      start: start,
      shape: shape,
    );
    if (name.text.trim().isEmpty || p.step <= 0) {
      return toast(context, 'Isi nama dan jumlahnya');
    }
    final r = context.repo;
    final g = Goal(
      id: newId(),
      name: name.text.trim(),
      icon: 'cal',
      color: 0xFF0CA678,
      target: p.total,
      deadline: p.end,
      sort: r.goals.length,
    );
    p.saveTo(g);
    await r.upsert(g);
    if (!mounted) return;
    final nav = Navigator.of(context);
    nav.pop();
    await showPanel(nav.context, (_) => GoalDetail(g.id));
  }
}

/// Papan 52 kotak di rincian target.
class WeekBoard extends StatelessWidget {
  const WeekBoard(this.g, {super.key});
  final Goal g;

  @override
  Widget build(BuildContext context) {
    final w = WeekPlan.of(g);
    if (w == null) return const SizedBox.shrink();
    final m = moneyOf(context);
    final c = context.c;
    final now = DateTime.now();
    final at = w.weekAt(now);
    final late = w.lateAt(now);
    final tone = toneOf(g.color, dark: c.dark);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Papan 52 minggu',
          subtitle: [
            '${w.done.length} terisi',
            if (at < 0)
              'mulai ${fdate(w.start)}'
            else if (at < weekCount)
              'sekarang minggu ke-${at + 1}',
          ].join(', '),
        ),
        if (late > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '$late minggu terlewat. Boleh diisi kapan saja.',
              style: TextStyle(color: c.mute, fontSize: 13),
            ),
          ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, box) {
            // Minimal 44 titik supaya mudah diketuk.
            final cols = (box.maxWidth / 50).floor().clamp(5, 13);
            final size = (box.maxWidth - (cols - 1) * 6) / cols;
            return Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < weekCount; i++)
                  _box(context, w, i, size, i == at, tone, m),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _box(
    BuildContext context,
    WeekPlan w,
    int i,
    double size,
    bool current,
    Color tone,
    Money m,
  ) {
    final c = context.c;
    final on = w.done.contains(i);
    return Semantics(
      button: true,
      checked: on,
      label: 'Minggu ke-${i + 1}, ${m.plain(w.amountOf(i))}',
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: on ? 1 : 0),
        duration: Motion.of(context, Motion.base),
        curve: Motion.curve,
        builder: (context, fill, inside) => Material(
          color: Color.lerp(c.soft, tone.withValues(alpha: .2), fill),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: current
                ? BorderSide(color: c.brand, width: 2)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: inside,
        ),
        child: InkWell(
          onTap: () => once('week:${g.id}', () => _toggle(context, i)),
          child: SizedBox(
            width: size,
            height: math.max(48, MediaQuery.textScalerOf(context).scale(42)),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedSwitcher(
                  duration: Motion.of(context, Motion.base),
                  transitionBuilder: (child, a) =>
                      ScaleTransition(scale: a, child: child),
                  child: on
                      ? Icon(
                          PhB.check,
                          key: const ValueKey(true),
                          size: 16,
                          color: c.ink,
                        )
                      : Text(
                          '${i + 1}',
                          key: const ValueKey(false),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: c.ink,
                          ),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      m.short(w.amountOf(i)),
                      style: TextStyle(fontSize: 11, color: c.mute),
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

  Future<void> _toggle(BuildContext context, int i) async {
    final r = context.repo;
    // Sinkron bisa mengganti isinya selagi lembar terbuka.
    final now = r.live(g);
    if (now.deleted) return;
    final wasDone = now.done;
    final last = now.deposits.reversed
        .map((d) => d.accountId)
        .where((id) => r.accounts.any((a) => a.id == id))
        .firstOrNull;
    final ok = toggleWeek(
      now,
      i,
      DateTime.now(),
      accountId: last ?? r.mainAccount?.id,
    );
    if (!ok) {
      return toast(
        context,
        'Uangnya sudah ditarik, jadi kotak ini tidak bisa dikosongkan',
      );
    }
    haptic(context);
    final filled = WeekPlan.of(now)!.done.contains(i);
    if (filled) sfx(context, Sfx.coin);
    await r.upsert(now);
    if (context.mounted && !wasDone && now.done) {
      showCelebration(
        context,
        'Target tercapai!',
        subtitle: '"${now.name}" sudah terkumpul penuh. Hebat!',
      );
    }
  }
}
