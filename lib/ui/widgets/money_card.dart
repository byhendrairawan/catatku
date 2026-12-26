import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/presets.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import 'common.dart';
import 'cover.dart';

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

/// Satu dompet digambar sebagai kartu: warna banknya, awan mega mendung samar,
/// logo di kiri atas, dan saldo di bawah.
class MoneyCard extends StatelessWidget {
  const MoneyCard({
    super.key,
    required this.account,
    required this.balance,
    required this.onTap,
  });
  final Account account;
  final int balance;
  final VoidCallback onTap;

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
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: context.look.card,
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
        ),
        boxShadow: dark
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
          child: Stack(
            children: [
              const Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: MegaMendungPainter()),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AccountBadge(account, size: 36, onColor: true),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            kindOf(account.kind).label,
                            maxLines: 1,
                            textAlign: TextAlign.right,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: soft,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      account.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: soft,
                        fontWeight: FontWeight.w500,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    // Tinggi tetap: angka panjang mengecil tanpa membuat kartunya
                    // lebih pendek dari kartu di sebelahnya.
                    SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(24),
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
            ],
          ),
        ),
      ),
    );
  }
}
