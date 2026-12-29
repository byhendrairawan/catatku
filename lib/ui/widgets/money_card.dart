import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/presets.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import 'card_scene.dart';
import 'common.dart';

/// Warna kartu dompet: warna bank atau akunnya, digelapkan sampai teks putih
/// di atasnya terbaca (kontras minimal 4,5:1 di bagian paling terang).
List<Color> moneyCardColors(int stored, {required bool dark}) {
  var hsl = HSLColor.fromColor(Color(stored));
  if (hsl.saturation > .82) hsl = hsl.withSaturation(.82);
  double onWhite(Color c) => 1.05 / (c.computeLuminance() + .05);
  while (hsl.lightness > .1 && onWhite(hsl.toColor()) < (dark ? 6.5 : 4.9)) {
    hsl = hsl.withLightness(hsl.lightness - .02);
  }
  return [
    hsl.withLightness((hsl.lightness * .62).clamp(.0, 1.0)).toColor(),
    hsl.toColor(),
  ];
}

/// Satu dompet digambar sebagai lukisan kecil sewarna banknya: logo dan jenis
/// di langit, nama dan saldo di bukit terdepan.
class MoneyCard extends StatelessWidget {
  const MoneyCard({
    super.key,
    required this.account,
    required this.balance,
    required this.onTap,
    this.variant = 0,
    this.note = '',
  });
  final Account account;
  final int balance;
  final VoidCallback onTap;

  /// Menggantikan baris nomor, mis. nilai aset di dompet investasi.
  final String note;

  /// Bentuk pemandangan, supaya kartu yang berdampingan tidak kembar.
  final int variant;

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final dark = context.c.dark;
    final liability = account.type == AccountType.liability;
    final colors = moneyCardColors(
      bankMarkOf(account.name)?.color ?? account.color,
      dark: dark,
    );
    const soft = Color(0xE6FFFFFF);
    const kindStyle = TextStyle(
      color: Colors.white,
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w600,
    );
    const numberStyle = TextStyle(
      color: soft,
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w500,
      fontFeatures: moneyFeatures,
    );
    final kind = kindOf(account.kind).label;
    final number = note.isEmpty ? account.maskedNumber : note;
    final scaler = MediaQuery.textScalerOf(context);
    final amountHeight = scaler.scale(24);
    // Tinggi baris nama dikunci supaya bukit terdepan selalu menutupi teksnya.
    final nameHeight = scaler.scale(18);
    final ground = _pad + amountHeight + 2 + nameHeight + 4;
    final look = context.look;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: context.look.card,
        color: colors.first,
        boxShadow: look.style != CardStyle.paper
            ? look.shadow(context.c)
            : dark
            ? null
            : [
                BoxShadow(
                  color: colors.last.withValues(alpha: .22),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      child: Material(
        type: MaterialType.transparency,
        clipBehavior: Clip.antiAlias,
        borderRadius: context.look.card,
        child: InkWell(
          onTap: onTap,
          child: LayoutBuilder(
            builder: (context, box) => CustomPaint(
              foregroundPainter: look.style == CardStyle.paper
                  ? null
                  : CardEdgePainter(look.card, look.edge(context.c)),
              painter: CardScenePainter(
                colors: colors,
                ground: ground,
                variant: variant,
                style: look.style,
                sun: _sunFits(context, [
                  (kind, kindStyle),
                  (number, numberStyle),
                ], box.maxWidth),
              ),
              child: Padding(
                padding: const EdgeInsets.all(_pad),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Tinggi tetap: kartu dengan nomor sama tinggi dengan yang
                    // belum diisi nomornya.
                    SizedBox(
                      // Tinggi baris teks dibulatkan ke atas, jadi dua barisnya juga.
                      height: math.max(_badge, scaler.scale(16).ceil() * 2),
                      child: Row(
                        children: [
                          AccountBadge(account, size: _badge, onColor: true),
                          const SizedBox(width: _gap),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  kind,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: kindStyle,
                                ),
                                if (number.isNotEmpty)
                                  Text(
                                    number,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    semanticsLabel: note.isNotEmpty
                                        ? null
                                        : 'nomor berakhir ${number.split(' ').last}',
                                    style: numberStyle,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 34),
                    SizedBox(
                      height: nameHeight,
                      child: Text(
                        account.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: soft,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          height: 18 / 13,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    // Tinggi tetap: angka panjang mengecil tanpa membuat kartunya
                    // lebih pendek dari kartu di sebelahnya.
                    SizedBox(
                      height: amountHeight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text.rich(
                          TextSpan(
                            text: liability
                                ? m(balance < 0 ? -balance : 0)
                                : m(balance),
                            // Angka kartu kredit adalah utang, bukan uang
                            // yang ada.
                            children: [
                              if (liability)
                                const TextSpan(
                                  text: ' terpakai',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: soft,
                                  ),
                                ),
                            ],
                          ),
                          strutStyle: const StrutStyle(
                            fontSize: 18,
                            forceStrutHeight: true,
                          ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
                            fontFeatures: moneyFeatures,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const _pad = 14.0, _badge = 36.0, _gap = 9.0;

  /// Matahari hanya digambar bila tidak menutupi jenis dan nomor dompet.
  static bool _sunFits(
    BuildContext context,
    List<(String, TextStyle)> lines,
    double width,
  ) {
    var widest = 0.0;
    for (final (line, style) in lines) {
      final text = TextPainter(
        text: TextSpan(
          text: line,
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        maxLines: 1,
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      widest = math.max(widest, text.width);
      text.dispose();
    }
    return _pad + _badge + _gap + widest <= width - CardScenePainter.sunSpace;
  }
}

/// Garis tepi kartu bergambar, di atas gambarnya.
class CardEdgePainter extends CustomPainter {
  const CardEdgePainter(this.radius, this.color);
  final BorderRadius radius;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    radius.toRRect(Offset.zero & size).deflate(.75),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color,
  );

  @override
  bool shouldRepaint(CardEdgePainter o) =>
      o.color != color || o.radius != radius;
}
