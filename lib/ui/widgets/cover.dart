import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/theme.dart';
import 'live_cover.dart';
import 'painting.dart';

/// Motif batik di sampul kartu utama. Tiap tab punya motif sendiri yang
/// maknanya sesuai isinya, jadi tab bisa dikenali sebelum judulnya dibaca.
enum Motif {
  /// Beranda: kawung, pengendalian diri.
  kawung,

  /// Statistik: parang, ombak yang tidak pernah berhenti.
  parang,

  /// Rencana: truntum, bintang kecil yang bersemi lagi.
  truntum,

  /// Dompet: mega mendung, awan pembawa rezeki.
  megamendung,
}

/// Sampul buku catatan berjilid spiral, bentuk khas Catatku (sama dengan
/// bukunya di logo): sampul batik, tumpukan kertas di bawahnya, dan kawat
/// jilid di tepi atas. Sudut, jilid, dan gambar sampulnya mengikuti tema.
class NotebookCover extends StatelessWidget {
  const NotebookCover({
    super.key,
    required this.child,
    this.motif = Motif.kawung,
    this.padding = const EdgeInsets.all(20),
    this.colors,
    this.vivid = false,
    this.birthday = true,
  });

  /// Tampilkan pemandangannya utuh di sisi kanan. Hanya untuk
  /// sampul yang teksnya berhenti sebelum sana.
  final bool vivid;

  /// Lihat [LiveCover.birthday].
  final bool birthday;
  final Widget child;
  final Motif motif;
  final EdgeInsets padding;

  /// Warna sampul; bawaannya warna tema.
  final List<Color>? colors;

  /// Tinggi kawat yang menonjol di atas sampul.
  static const _rise = 8.0;

  /// Tebal kertas yang mengintip di bawah sampul.
  static const _pages = 8.0;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final look = c.look;
    // Buku berwarna pilihan pengguna tetap memakai warnanya dan batik.
    final art = colors == null ? c.coverArt : null;
    Widget page(double inset, double bottom, Color color) => Positioned(
      left: inset,
      right: inset,
      bottom: bottom,
      height: 48,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.only(
            bottomLeft: look.cover.bottomLeft,
            bottomRight: look.cover.bottomRight,
          ),
          border: Border.all(color: c.line),
          boxShadow: bottom == 0 ? look.shadow(c) : null,
        ),
      ),
    );
    return Stack(
      // Sampul ikut setinggi kotak di sebelahnya (mozaik Beranda).
      fit: StackFit.passthrough,
      children: [
        page(14, 0, c.dark ? c.soft : c.surface),
        page(7, _pages / 2, c.surface),
        Container(
          margin: const EdgeInsets.only(top: _rise, bottom: _pages),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: look.cover,
            gradient: LinearGradient(
              colors: colors ?? c.hero,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Stack(
            children: [
              // Cahaya hangat dari pojok kanan atas, seperti lampu meja.
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [Color(0x2EFFC46B), Color(0x00FFC46B)],
                      center: Alignment(1.05, -1.1),
                      radius: 1.1,
                    ),
                  ),
                ),
              ),
              if (art != null)
                Positioned.fill(
                  child: RepaintBoundary(
                    child: vivid
                        ? LiveCover(birthday: birthday)
                        : CoverArt(art, vivid: false),
                  ),
                )
              else
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(painter: painterOf(motif)),
                  ),
                ),
              Padding(
                padding: padding.copyWith(top: padding.top + 12),
                child: child,
              ),
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: _rise + 20,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: switch (look.binding) {
                  Binding.gold => const SpiralPainter(),
                  Binding.toji => const StitchPainter(),
                  Binding.tumpal => const TumpalPainter(),
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

CustomPainter painterOf(Motif m) => switch (m) {
  Motif.kawung => const KawungPainter(),
  Motif.parang => const ParangPainter(),
  Motif.truntum => const TruntumPainter(),
  Motif.megamendung => const MegaMendungPainter(),
};

/// Kawat jilid: pasangan lubang dan cincin yang jaraknya rata selebar sampul.
class SpiralPainter extends CustomPainter {
  const SpiralPainter();
  @override
  void paint(Canvas canvas, Size size) {
    const side = 30.0, gap = 24.0, w = 5.0, holeY = 21.0;
    final n = math.max(2, ((size.width - side * 2) / gap).round());
    final step = (size.width - side * 2) / n;
    final hole = Paint()..color = const Color(0x73000000);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..color = const Color(0x59333D47);
    for (var i = 0; i <= n; i++) {
      final x = side + step * i;
      canvas.drawCircle(Offset(x, holeY), 4.5, hole);
      final ring = RRect.fromRectAndRadius(
        Rect.fromLTWH(x - w / 2, 1, w, holeY - 1),
        const Radius.circular(w / 2),
      );
      canvas
        ..drawRRect(
          ring,
          Paint()
            ..shader = const LinearGradient(
              colors: [Color(0xFFC08A3E), Color(0xFFFFEBC2), Color(0xFFB07A32)],
              stops: [0, .4, 1],
            ).createShader(ring.outerRect),
        )
        ..drawRRect(ring, edge);
    }
  }

  @override
  bool shouldRepaint(covariant SpiralPainter o) => false;
}

/// Jahitan yotsume toji: benang mendatar sejajar tepi, dililitkan ke tepi atas
/// di tiap lubang, seperti buku cetak kayu.
class StitchPainter extends CustomPainter {
  const StitchPainter();
  @override
  void paint(Canvas canvas, Size size) {
    const top = 8.0, line = 20.0, side = 26.0;
    final n = math.max(3, ((size.width - side * 2) / 62).round());
    final step = (size.width - side * 2) / n;
    final path = Path()
      ..moveTo(0, line)
      ..lineTo(size.width, line);
    for (var i = 0; i <= n; i++) {
      final x = side + step * i;
      path
        ..moveTo(x, line)
        ..lineTo(x, top);
    }
    Paint pen(Color c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..color = c;
    canvas
      ..drawPath(
        path.shift(const Offset(1, 1.2)),
        pen(const Color(0x59000000), 2.4),
      )
      ..drawPath(path, pen(const Color(0xFFF3DFB8), 2.4));
    // Pilinan benang.
    final twist = Path();
    for (var x = 3.0; x < size.width; x += 5) {
      twist
        ..moveTo(x, line + 1.1)
        ..lineTo(x + 1.6, line - 1.1);
    }
    canvas.drawPath(twist, pen(const Color(0x80916B3A), .8));
    final hole = Paint()..color = const Color(0xB3000000);
    for (var i = 0; i <= n; i++) {
      canvas.drawCircle(Offset(side + step * i, line), 2.1, hole);
    }
  }

  @override
  bool shouldRepaint(covariant StitchPainter o) => false;
}

/// Pinggiran kain: deretan tumpal emas yang menggantung dari tepi atas, dengan
/// titik isen di antaranya.
class TumpalPainter extends CustomPainter {
  const TumpalPainter();
  @override
  void paint(Canvas canvas, Size size) {
    const top = 8.0, band = 13.0, tip = 23.0;
    final n = math.max(6, (size.width / 15).round());
    final step = size.width / n;
    final gold = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFF6D98F), Color(0xFFC98A2F)],
      ).createShader(Rect.fromLTRB(0, band, size.width, tip));
    final line = Paint()
      ..strokeWidth = 1.2
      ..color = const Color(0xFFE2AD4C);
    final teeth = Path(), core = Path();
    for (var i = 0; i < n; i++) {
      final x = step * i, mid = x + step / 2;
      teeth
        ..moveTo(x + 1, band)
        ..lineTo(mid, tip)
        ..lineTo(x + step - 1, band)
        ..close();
      core
        ..moveTo(mid - step * .2, band)
        ..lineTo(mid, band + 5)
        ..lineTo(mid + step * .2, band)
        ..close();
    }
    canvas
      ..save()
      // Mengikuti sudut sampul supaya tidak keluar dari kainnya.
      ..clipRRect(
        RRect.fromLTRBAndCorners(
          0,
          top,
          size.width,
          size.height + 40,
          topLeft: const Radius.circular(14),
          topRight: const Radius.circular(14),
        ),
      )
      ..drawRect(
        Rect.fromLTRB(0, top, size.width, band),
        Paint()..color = const Color(0xFF2B130A),
      )
      ..drawPath(teeth, gold)
      ..drawPath(core, Paint()..color = const Color(0xFF8A2F1C))
      ..drawLine(const Offset(0, band), Offset(size.width, band), line);
    final dot = Paint()..color = const Color(0xFFF6D98F);
    for (var i = 0; i <= n * 2; i++) {
      canvas.drawCircle(Offset(step * i / 2, (top + band) / 2), 1, dot);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant TumpalPainter o) => false;
}

/// Koin emas dari logo Catatku.
class CoinPainter extends CustomPainter {
  const CoinPainter({this.rim});

  /// Garis tepi supaya koin terpisah dari batang di belakangnya.
  final Color? rim;
  @override
  void paint(Canvas canvas, Size size) {
    final o = size.center(Offset.zero);
    final r = size.width / 2;
    if (rim != null) canvas.drawCircle(o, r, Paint()..color = rim!);
    final q = rim == null ? r : r * .84;
    canvas
      ..drawCircle(
        o,
        q,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFFFFD66B), Color(0xFFE9A21F)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ).createShader(Rect.fromCircle(center: o, radius: q)),
      )
      ..drawCircle(
        o,
        q * .78,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = q * .1
          ..color = const Color(0xE6FFF3C4),
      )
      ..drawArc(
        Rect.fromCircle(center: o, radius: q * .4),
        .75,
        math.pi * 2 - 1.5,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = q * .22
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF8A5A0B),
      );
  }

  @override
  bool shouldRepaint(covariant CoinPainter o) => o.rim != rim;
}

/// Motif kawung (empat kelopak yang bertemu di satu titik). Samar di kiri
/// supaya angka tetap jelas, menguat ke kanan.
class KawungPainter extends CustomPainter {
  const KawungPainter({this.cell = 46, this.strength = 1});
  final double cell, strength;
  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint();
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final petal = Rect.fromCenter(
      center: Offset(cell * .345, 0),
      width: cell * .5,
      height: cell * .27,
    );
    for (var y = 0.0, row = 0; y < size.height + cell; y += cell / 2, row++) {
      for (
        var x = row.isOdd ? cell / 2 : 0.0;
        x < size.width + cell;
        x += cell
      ) {
        final k = (x / size.width).clamp(0.0, 1.0);
        final a = (k * k * .085 + .004) * strength;
        if (a < .01) continue;
        fill.color = Colors.white.withValues(alpha: a * .55);
        edge.color = Colors.white.withValues(alpha: a);
        canvas
          ..save()
          ..translate(x, y)
          ..rotate(math.pi / 4);
        for (var i = 0; i < 4; i++) {
          canvas
            ..drawOval(petal, fill)
            ..drawOval(petal, edge)
            ..rotate(math.pi / 2);
        }
        canvas
          ..drawCircle(Offset.zero, cell * .035, fill)
          ..restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant KawungPainter o) =>
      o.cell != cell || o.strength != strength;
}

/// Dasar motif lain: digambar rata, lalu disamarkan ke kiri dengan topeng
/// gradasi yang sama supaya teks di kiri tetap terbaca.
abstract class _FadedMotif extends CustomPainter {
  const _FadedMotif();
  void motif(Canvas canvas, Size size, Paint fill, Paint edge);

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas.saveLayer(all, Paint());
    motif(
      canvas,
      size,
      Paint()..color = Colors.white.withValues(alpha: .06),
      Paint()
        ..color = Colors.white.withValues(alpha: .17)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    canvas
      ..drawRect(
        all,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = const LinearGradient(
            colors: [Color(0x00FFFFFF), Color(0x40FFFFFF), Color(0xFFFFFFFF)],
            stops: [.15, .5, 1],
          ).createShader(all),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(covariant _FadedMotif o) => false;
}

/// Parang: barisan lengkung miring yang saling menyambung.
class ParangPainter extends _FadedMotif {
  const ParangPainter();
  @override
  void motif(Canvas canvas, Size size, Paint fill, Paint edge) {
    const band = 38.0, step = 22.0;
    final reach = size.width + size.height;
    final blade = Path()
      ..moveTo(2, band - 6)
      ..cubicTo(4, band * .5, 20, band * .62, 18, 6)
      ..cubicTo(32, 14, 26, band * .5, 17, band * .62)
      ..cubicTo(11, band * .72, 10, band - 10, 2, band - 6)
      ..close();
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..rotate(-math.pi / 4);
    for (var y = -reach / 2; y < reach / 2; y += band + 8) {
      canvas
        ..drawLine(Offset(-reach / 2, y), Offset(reach / 2, y), edge)
        ..drawLine(
          Offset(-reach / 2, y + band),
          Offset(reach / 2, y + band),
          edge,
        );
      for (var x = -reach / 2; x < reach / 2; x += step) {
        final p = blade.shift(Offset(x, y));
        canvas
          ..drawPath(p, fill)
          ..drawPath(p, edge)
          ..drawCircle(Offset(x + step / 2, y + band + 4), 1.4, fill);
      }
    }
    canvas.restore();
  }
}

/// Truntum: taburan bunga bintang kecil berkelopak delapan.
class TruntumPainter extends _FadedMotif {
  const TruntumPainter();
  @override
  void motif(Canvas canvas, Size size, Paint fill, Paint edge) {
    const cell = 44.0;
    final dot = Paint()..color = Colors.white.withValues(alpha: .14);
    for (var y = 0.0, row = 0; y < size.height + cell; y += cell / 2, row++) {
      for (
        var x = row.isOdd ? cell / 2 : 0.0;
        x < size.width + cell;
        x += cell
      ) {
        canvas
          ..save()
          ..translate(x, y);
        for (var i = 0; i < 8; i++) {
          final long = i.isEven;
          final r = Rect.fromLTWH(3.5, -2, long ? 11 : 7.5, 4);
          canvas
            ..drawOval(r, fill)
            ..drawOval(r, edge)
            ..rotate(math.pi / 4);
        }
        canvas
          ..drawCircle(Offset.zero, 2, dot)
          ..drawCircle(const Offset(cell / 2, 0), 1.3, dot)
          ..restore();
      }
    }
  }
}

/// Mega mendung: awan berlapis dengan garis yang mengikuti bentuknya.
class MegaMendungPainter extends _FadedMotif {
  const MegaMendungPainter();
  @override
  void motif(Canvas canvas, Size size, Paint fill, Paint edge) {
    // Gundukan awan: (x, y, jari-jari) dalam satuan awan.
    const puffs = [
      (-34.0, 4.0, 15.0),
      (-14.0, -8.0, 20.0),
      (12.0, -4.0, 17.0),
      (33.0, 6.0, 12.0),
    ];
    Path cloud(double grow) {
      var p = Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(-49 - grow, 4, 45 + grow, 19 + grow),
            Radius.circular(8 + grow),
          ),
        );
      for (final (x, y, r) in puffs) {
        p = Path.combine(
          PathOperation.union,
          p,
          Path()
            ..addOval(Rect.fromCircle(center: Offset(x, y), radius: r + grow)),
        );
      }
      return p;
    }

    final layers = [
      for (final g in [0.0, 5.0, 10.0, 15.0]) cloud(g),
    ];
    const dx = 142.0, dy = 62.0;
    for (var y = 10.0, row = 0; y < size.height + dy; y += dy, row++) {
      // Dari kanan supaya awan paling jelas selalu utuh di tepi kanan.
      for (var x = size.width - (row.isOdd ? 110 : 34); x > -dx; x -= dx) {
        for (final p in layers) {
          final q = p.shift(Offset(x, y));
          canvas
            ..drawPath(q, edge)
            ..drawPath(
              q,
              Paint()..color = Colors.white.withValues(alpha: .028),
            );
        }
      }
    }
  }
}
