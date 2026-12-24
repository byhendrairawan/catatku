import 'package:material_ui/material_ui.dart';

import 'ph.dart';

/// Sistem desain Catatku: netral sejuk, hijau zamrud tua sebagai warna merek,
/// emas sebagai aksen kecil. Semua teks utama lolos kontras WCAG AA.
const kFont = 'PlusJakartaSans';

@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.bg,
    required this.surface,
    required this.soft,
    required this.line,
    required this.ink,
    required this.mute,
    required this.faint,
    required this.brand,
    required this.brandSoft,
    required this.onBrand,
    required this.expense,
    required this.spend,
    required this.income,
    required this.gold,
    required this.hero,
    required this.dark,
  });

  /// [spend]: cokelat soga batik untuk grafik pengeluaran. Merah ([expense])
  /// tetap untuk angka minus dan peringatan.
  final Color bg,
      surface,
      soft,
      line,
      ink,
      mute,
      faint,
      brand,
      brandSoft,
      onBrand,
      expense,
      spend,
      income,
      gold;
  final List<Color> hero;
  final bool dark;

  static const light = AppColors(
    bg: Color(0xFFF3F6F5),
    surface: Color(0xFFFFFFFF),
    soft: Color(0xFFEDF2F0),
    line: Color(0xFFE1E8E5),
    ink: Color(0xFF0B1220),
    mute: Color(0xFF5B6475),
    faint: Color(0xFF646C7D),
    brand: Color(0xFF0F5C4D),
    brandSoft: Color(0xFFE3F1EC),
    onBrand: Color(0xFFFFFFFF),
    expense: Color(0xFFC8281C),
    spend: Color(0xFFB4532A),
    income: Color(0xFF067647),
    gold: Color(0xFF8A6516),
    hero: [Color(0xFF0A2F29), Color(0xFF0F5C4D), Color(0xFF17806A)],
    dark: false,
  );
  static const darkColors = AppColors(
    bg: Color(0xFF080D0C),
    surface: Color(0xFF111816),
    soft: Color(0xFF192220),
    line: Color(0xFF24302D),
    ink: Color(0xFFF2F4F7),
    mute: Color(0xFFA0A9B8),
    faint: Color(0xFF8A93A2),
    brand: Color(0xFF3DD6AC),
    brandSoft: Color(0xFF12302A),
    onBrand: Color(0xFF04211B),
    expense: Color(0xFFFF7A6E),
    spend: Color(0xFFEE9A6C),
    income: Color(0xFF4ADE9B),
    gold: Color(0xFFE5C07B),
    hero: [Color(0xFF0B2722), Color(0xFF0E3F35), Color(0xFF13584A)],
    dark: true,
  );

  /// Bayangan halus untuk kartu (di mode gelap cukup garis tepi).
  List<BoxShadow> get shadow => dark
      ? const []
      : const [
          BoxShadow(
            color: Color(0x0D101828),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
          BoxShadow(
            color: Color(0x08101828),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ];

  @override
  AppColors copyWith({
    Color? bg,
    Color? surface,
    Color? soft,
    Color? line,
    Color? ink,
    Color? mute,
    Color? faint,
    Color? brand,
    Color? brandSoft,
    Color? onBrand,
    List<Color>? hero,
  }) => AppColors(
    bg: bg ?? this.bg,
    surface: surface ?? this.surface,
    soft: soft ?? this.soft,
    line: line ?? this.line,
    ink: ink ?? this.ink,
    mute: mute ?? this.mute,
    faint: faint ?? this.faint,
    brand: brand ?? this.brand,
    brandSoft: brandSoft ?? this.brandSoft,
    onBrand: onBrand ?? this.onBrand,
    expense: expense,
    spend: spend,
    income: income,
    gold: gold,
    hero: hero ?? this.hero,
    dark: dark,
  );
  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) =>
      t < .5 ? this : (other as AppColors? ?? this);
}

extension ColorsX on BuildContext {
  AppColors get c => Theme.of(this).extension<AppColors>()!;
}

/// Huruf sistem diperbesar cukup jauh (di atas 130%): baris yang menaruh nama
/// dan nominal bersebelahan harus bertumpuk supaya keduanya tetap terbaca.
bool isBigText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 13;

/// Warna kategori yang tersimpan (bisa pastel dari versi lama) diubah menjadi
/// nada yang tegas untuk ikon, plus latar tipis berwarna sama.
Color toneOf(int stored, {required bool dark}) {
  final h = HSLColor.fromColor(Color(stored));
  final s = h.saturation < .5 ? .62 : h.saturation.clamp(.5, .85);
  return h
      .withSaturation(s.toDouble())
      .withLightness(dark ? .68 : .44)
      .toColor();
}

Color tintOf(int stored, {required bool dark}) =>
    toneOf(stored, dark: dark).withValues(alpha: dark ? .18 : .11);

/// Warna teks yang tetap terbaca di atas latar tipis berwarna sama: digelapkan
/// (mode terang) atau diterangkan (mode gelap) sampai kontrasnya minimal 4,5:1.
Color readableOn(Color text, Color background, {required bool dark}) {
  double contrast(Color a) {
    final x = a.computeLuminance(), y = background.computeLuminance();
    return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
  }

  var out = text;
  for (var i = 0; i < 20 && contrast(out) < 4.5; i++) {
    out = Color.lerp(out, dark ? Colors.white : Colors.black, .08)!;
  }
  return out;
}

/// Angka uang: tabular supaya kolom rapi, sedikit dirapatkan.
const moneyFeatures = [FontFeature.tabularFigures()];

/// Pilihan tema warna. Tiap tema punya versi terang dan gelap; semua warna
/// merek lolos kontras AA terhadap latar kartu.
class Palette {
  const Palette(this.key, this.label, this.light, this.dark);
  final String key, label;
  final AppColors light, dark;
}

final palettes = <Palette>[
  const Palette('emerald', 'Zamrud', AppColors.light, AppColors.darkColors),
  Palette(
    'pastel',
    'Pastel krem',
    AppColors.light.copyWith(
      bg: const Color(0xFFFAF5EE),
      soft: const Color(0xFFF4ECE1),
      line: const Color(0xFFEADFCF),
      ink: const Color(0xFF2A1E14),
      mute: const Color(0xFF6E5E4E),
      faint: const Color(0xFF746454),
      brand: const Color(0xFFA8461F),
      brandSoft: const Color(0xFFFBE8DD),
      hero: const [Color(0xFF6B3420), Color(0xFFA64B2A), Color(0xFFCF7A4E)],
    ),
    AppColors.darkColors.copyWith(
      bg: const Color(0xFF13100D),
      surface: const Color(0xFF1C1814),
      soft: const Color(0xFF25201A),
      line: const Color(0xFF332C24),
      ink: const Color(0xFFF5EFE6),
      mute: const Color(0xFFB5A897),
      faint: const Color(0xFF9C8F80),
      brand: const Color(0xFFF2A27E),
      brandSoft: const Color(0xFF3A2419),
      onBrand: const Color(0xFF2A1208),
      hero: const [Color(0xFF3A1E12), Color(0xFF5A2E1B), Color(0xFF7A4027)],
    ),
  ),
  Palette(
    'ocean',
    'Biru laut',
    AppColors.light.copyWith(
      bg: const Color(0xFFF3F6FA),
      soft: const Color(0xFFEDF2F8),
      line: const Color(0xFFE1E8F0),
      brand: const Color(0xFF0B5CAD),
      brandSoft: const Color(0xFFE3EEFA),
      hero: const [Color(0xFF06264A), Color(0xFF0B4F94), Color(0xFF1675CC)],
    ),
    AppColors.darkColors.copyWith(
      bg: const Color(0xFF080C12),
      surface: const Color(0xFF11161E),
      soft: const Color(0xFF19202B),
      line: const Color(0xFF242D3A),
      brand: const Color(0xFF6CB4FF),
      brandSoft: const Color(0xFF10263F),
      onBrand: const Color(0xFF021A33),
      hero: const [Color(0xFF071C33), Color(0xFF0B3157), Color(0xFF11477D)],
    ),
  ),
  Palette(
    'grape',
    'Ungu',
    AppColors.light.copyWith(
      bg: const Color(0xFFF6F4FA),
      soft: const Color(0xFFF0EDF7),
      line: const Color(0xFFE7E2F0),
      brand: const Color(0xFF6A3FC1),
      brandSoft: const Color(0xFFEEE7FB),
      hero: const [Color(0xFF24124D), Color(0xFF4E2C9A), Color(0xFF7A51DB)],
    ),
    AppColors.darkColors.copyWith(
      bg: const Color(0xFF0C0A12),
      surface: const Color(0xFF16131E),
      soft: const Color(0xFF201C2B),
      line: const Color(0xFF2D283B),
      brand: const Color(0xFFB79CFF),
      brandSoft: const Color(0xFF251A40),
      onBrand: const Color(0xFF160A33),
      hero: const [Color(0xFF1B1033), Color(0xFF2C1A55), Color(0xFF3F2775)],
    ),
  ),
];

Palette paletteOf(String key) =>
    palettes.firstWhere((p) => p.key == key, orElse: () => palettes.first);

/// Warna untuk tema dan kecerahan tertentu. [amoled] membuat latar gelap
/// benar-benar hitam (hemat baterai di layar OLED).
AppColors colorsFor(String palette, Brightness b, {bool amoled = false}) {
  final p = paletteOf(palette);
  if (b == Brightness.light) return p.light;
  if (!amoled) return p.dark;
  return p.dark.copyWith(
    bg: const Color(0xFF000000),
    surface: const Color(0xFF0B0B0D),
    soft: const Color(0xFF151518),
    line: const Color(0xFF222227),
  );
}

final _themes = <(Brightness, String, bool), ThemeData>{};

/// Tema aplikasi. Disimpan per pilihan: menyusunnya mahal, dan objek yang sama
/// membuat Flutter tidak menggambar ulang seluruh layar (selama animasi ganti
/// tema 300 ms) setiap ada catatan yang berubah.
ThemeData buildTheme(
  Brightness b, {
  String palette = 'emerald',
  bool amoled = false,
}) => _themes[(b, palette, amoled)] ??= _buildTheme(b, palette, amoled);

ThemeData _buildTheme(Brightness b, String palette, bool amoled) {
  final ac = colorsFor(palette, b, amoled: amoled);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: paletteOf(palette).light.brand,
        brightness: b,
      ).copyWith(
        surface: ac.surface,
        onSurface: ac.ink,
        primary: ac.brand,
        onPrimary: ac.onBrand,
        secondaryContainer: ac.brandSoft,
        onSecondaryContainer: ac.dark
            ? ac.brand
            : Color.lerp(ac.brand, Colors.black, .3),
        surfaceContainerHighest: ac.soft,
        outline: ac.line,
        outlineVariant: ac.line,
        error: ac.expense,
      );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: b,
    scaffoldBackgroundColor: ac.bg,
    fontFamily: kFont,
    extensions: [ac],
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.standard,
    dividerColor: ac.line,
  );
  TextStyle t(
    double size,
    FontWeight w, {
    double? h,
    double ls = 0,
    Color? c,
  }) => TextStyle(
    fontFamily: kFont,
    fontSize: size,
    fontWeight: w,
    height: h,
    letterSpacing: ls,
    color: c ?? ac.ink,
  );
  const label = TextStyle(
    fontFamily: kFont,
    fontWeight: FontWeight.w600,
    fontSize: 14,
  );
  final r14 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  return base.copyWith(
    textTheme: base.textTheme
        .apply(bodyColor: ac.ink, displayColor: ac.ink, fontFamily: kFont)
        .copyWith(
          displaySmall: t(34, FontWeight.w700, ls: -1, h: 1.1),
          headlineMedium: t(28, FontWeight.w700, ls: -.6, h: 1.15),
          headlineSmall: t(22, FontWeight.w700, ls: -.4),
          titleLarge: t(19, FontWeight.w700, ls: -.3),
          titleMedium: t(16, FontWeight.w700, ls: -.2),
          titleSmall: t(14, FontWeight.w700),
          bodyLarge: t(16, FontWeight.w500),
          bodyMedium: t(14, FontWeight.w500),
          bodySmall: t(12.5, FontWeight.w500, c: ac.mute),
          labelLarge: t(14, FontWeight.w600),
          labelMedium: t(12.5, FontWeight.w600, c: ac.mute),
        ),
    // Tombol kembali dan tutup memakai keluarga ikon yang sama dengan aplikasi.
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const Icon(PhB.arrowLeft),
      closeButtonIconBuilder: (_) => const Icon(PhB.x),
    ),
    cardTheme: CardThemeData(
      color: ac.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: ac.surface,
      selectedColor: ac.brandSoft,
      side: BorderSide(color: ac.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      labelStyle: label.copyWith(color: ac.ink),
      iconTheme: IconThemeData(color: ac.mute, size: 18),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: t(15, FontWeight.w600),
      subtitleTextStyle: t(13, FontWeight.w500, c: ac.mute),
      iconColor: ac.mute,
    ),
    iconTheme: IconThemeData(color: ac.ink),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ac.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: ac.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: ac.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: ac.brand, width: 1.6),
      ),
      labelStyle: t(14, FontWeight.w500, c: ac.mute),
      hintStyle: t(14, FontWeight.w500, c: ac.faint),
      prefixIconColor: ac.mute,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: ac.bg,
      showDragHandle: true,
      dragHandleColor: ac.line,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: ac.bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(ac.surface),
        shape: WidgetStatePropertyAll(r14),
        elevation: const WidgetStatePropertyAll(6),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: ac.brand,
        foregroundColor: ac.onBrand,
        minimumSize: const Size(48, 50),
        shape: r14,
        textStyle: label.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ac.ink,
        side: BorderSide(color: ac.line),
        minimumSize: const Size(48, 48),
        shape: r14,
        textStyle: label,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: ac.brand, textStyle: label),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: ac.ink),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? ac.onBrand : ac.surface,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? ac.brand : ac.line,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: ac.brand,
      linearTrackColor: ac.soft,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: ac.ink,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: t(12.5, FontWeight.w600, c: ac.bg),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ac.ink,
      contentTextStyle: t(14, FontWeight.w600, c: ac.bg),
      shape: r14,
    ),
  );
}
