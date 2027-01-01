import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

export '../../platform/sfx.dart' show Sfx;
export 'cover.dart' show KawungPainter, Motif, NotebookCover;
export 'mascot.dart' show Mascot, Mood;
export 'motion.dart';
export 'segmented.dart' show Segmented;
import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/look.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import 'badges.dart';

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
  final st = AppScope.maybeRepo(c)?.settings;
  if (st?.sounds ?? false) s.play();
  if (st?.haptics ?? false) buzz(s);
}

/// Getar halus yang sepadan dengan suaranya: tersimpan ringan, terhapus
/// sedang, dan perayaan paling terasa.
void buzz(Sfx s) => switch (s) {
  Sfx.coin => HapticFeedback.lightImpact(),
  Sfx.pop => HapticFeedback.mediumImpact(),
  Sfx.cheer => HapticFeedback.heavyImpact(),
};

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
