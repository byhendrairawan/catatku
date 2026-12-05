import 'package:material_ui/material_ui.dart';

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
    required this.income,
    required this.gold,
    required this.hero,
    required this.dark,
  });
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
      income,
      gold;
  final List<Color> hero;
  final bool dark;

  static const light = AppColors(
    bg: Color(0xFFF4F5F7),
    surface: Color(0xFFFFFFFF),
    soft: Color(0xFFF0F2F5),
    line: Color(0xFFE4E7EC),
    ink: Color(0xFF0B1220),
    mute: Color(0xFF5B6475),
    faint: Color(0xFF8A93A3),
    brand: Color(0xFF0F5C4D),
    brandSoft: Color(0xFFE3F1EC),
    onBrand: Color(0xFFFFFFFF),
    expense: Color(0xFFD92D20),
    income: Color(0xFF067647),
    gold: Color(0xFFB7892B),
    hero: [Color(0xFF0A2F29), Color(0xFF0F5C4D), Color(0xFF17806A)],
    dark: false,
  );
  static const darkColors = AppColors(
    bg: Color(0xFF090C10),
    surface: Color(0xFF12161D),
    soft: Color(0xFF1A2029),
    line: Color(0xFF252C37),
    ink: Color(0xFFF2F4F7),
    mute: Color(0xFFA0A9B8),
    faint: Color(0xFF6F7887),
    brand: Color(0xFF3DD6AC),
    brandSoft: Color(0xFF12302A),
    onBrand: Color(0xFF04211B),
    expense: Color(0xFFFF7A6E),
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
  AppColors copyWith() => this;
  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) =>
      t < .5 ? this : (other as AppColors? ?? this);
}

extension ColorsX on BuildContext {
  AppColors get c => Theme.of(this).extension<AppColors>()!;
}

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

/// Angka uang: tabular supaya kolom rapi, sedikit dirapatkan.
const moneyFeatures = [FontFeature.tabularFigures()];

ThemeData buildTheme(Brightness b) {
  final ac = b == Brightness.light ? AppColors.light : AppColors.darkColors;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF0F5C4D),
        brightness: b,
      ).copyWith(
        surface: ac.surface,
        onSurface: ac.ink,
        primary: ac.brand,
        onPrimary: ac.onBrand,
        secondaryContainer: ac.brandSoft,
        onSecondaryContainer: ac.dark ? ac.brand : const Color(0xFF0A3D33),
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
    cardTheme: CardThemeData(
      color: ac.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStatePropertyAll(BorderSide(color: ac.line)),
        shape: WidgetStatePropertyAll(r14),
        textStyle: const WidgetStatePropertyAll(label),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? ac.onBrand : ac.mute,
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? ac.brand : ac.surface,
        ),
      ),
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
