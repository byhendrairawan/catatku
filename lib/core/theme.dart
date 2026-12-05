import 'package:material_ui/material_ui.dart';

/// Identitas visual Catatku: dasar mint, tinta hijau tua, coral untuk pengeluaran,
/// hijau untuk pendapatan, madu sebagai aksen.
class Palette {
  static const ink = Color(0xFF17302A);
  static const expense = Color(0xFFD9483B);
  static const income = Color(0xFF1D8A5A);
  static const honey = Color(0xFFFFC94D);
  static const iconInk = Color(0xFF17302A);
}

@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({required this.bg, required this.surface, required this.soft, required this.band, required this.line, required this.mute, required this.expense, required this.income});
  final Color bg, surface, soft, band, line, mute, expense, income;

  static const light = AppColors(
      bg: Color(0xFFF1F8F4), surface: Colors.white, soft: Color(0xFFEAF4EE), band: Color(0xFFC6EBD8), line: Color(0xFFE0EEE6), mute: Color(0xFF5A746C),
      expense: Palette.expense, income: Palette.income);
  static const dark = AppColors(
      bg: Color(0xFF0F1A17), surface: Color(0xFF1A2925), soft: Color(0xFF22332E), band: Color(0xFF173A2F), line: Color(0xFF2C403A), mute: Color(0xFFA3BCB4),
      expense: Color(0xFFFF8A7A), income: Color(0xFF5ED39A));

  @override
  AppColors copyWith() => this;
  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) => t < .5 ? this : (other as AppColors? ?? this);
}

extension ColorsX on BuildContext {
  AppColors get c => Theme.of(this).extension<AppColors>()!;
}

ThemeData buildTheme(Brightness b) {
  final ac = b == Brightness.light ? AppColors.light : AppColors.dark;
  final ink = b == Brightness.light ? Palette.ink : const Color(0xFFE8F3EE);
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2E9E6B), brightness: b).copyWith(
    surface: ac.surface,
    onSurface: ink,
    primary: ink,
    onPrimary: b == Brightness.light ? Colors.white : const Color(0xFF0F1A17),
    error: ac.expense,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b, scaffoldBackgroundColor: ac.bg, fontFamily: 'Nunito', extensions: [ac],
      splashFactory: InkSparkle.splashFactory, visualDensity: VisualDensity.standard);
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink).copyWith(
          headlineSmall: base.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900, color: ink),
          titleLarge: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, color: ink),
          titleMedium: base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: ink),
        ),
    cardTheme: CardThemeData(color: ac.surface, elevation: 0, margin: EdgeInsets.zero, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStatePropertyAll(BorderSide(color: ac.line)),
        textStyle: const WidgetStatePropertyAll(TextStyle(fontWeight: FontWeight.w800, fontFamily: 'Nunito')),
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? ac.band : ac.surface),
      ),
    ),
    chipTheme: ChipThemeData(backgroundColor: ac.surface, side: BorderSide(color: ac.line), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontFamily: 'Nunito')),
    listTileTheme: const ListTileThemeData(titleTextStyle: TextStyle(fontWeight: FontWeight.w800, fontFamily: 'Nunito', fontSize: 16)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ac.surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: ac.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: ac.line)),
      labelStyle: TextStyle(fontWeight: FontWeight.w700, color: ac.mute),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: ac.bg, showDragHandle: true),
    dialogTheme: DialogThemeData(backgroundColor: ac.bg),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(48, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), textStyle: const TextStyle(fontWeight: FontWeight.w900, fontFamily: 'Nunito', fontSize: 16))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), textStyle: const TextStyle(fontWeight: FontWeight.w800, fontFamily: 'Nunito', fontSize: 15))),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(textStyle: const TextStyle(fontWeight: FontWeight.w800, fontFamily: 'Nunito', fontSize: 15))),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
