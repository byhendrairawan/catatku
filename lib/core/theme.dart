import 'dart:math' as math;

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
    hero: [Color(0xFF063B3C), Color(0xFF0B6656), Color(0xFF218253)],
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
    hero: [Color(0xFF062B2E), Color(0xFF0B4A3F), Color(0xFF1B6140)],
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

/// Roda warna permata Catatku. Warna kategori bisa apa saja (pilihan pengguna,
/// pastel lama, atau hasil hitungan yang terlalu menyala), jadi untuk ditampilkan
/// ronanya dipetakan ke sini: tetap mudah dibedakan, tetapi serasi bersama.
const _jewels = <(double, Color)>[
  (0, Color(0xFFE5484D)),
  (20, Color(0xFFF0693A)),
  (36, Color(0xFFF08C1E)),
  (50, Color(0xFFE3A008)),
  (75, Color(0xFF8DB52C)),
  (120, Color(0xFF45B058)),
  (155, Color(0xFF1BA57D)),
  (175, Color(0xFF12A39B)),
  (195, Color(0xFF1797C2)),
  (215, Color(0xFF2B7CE3)),
  (235, Color(0xFF4A5FE4)),
  (258, Color(0xFF7752E2)),
  (285, Color(0xFFA04ED6)),
  (315, Color(0xFFCB45AF)),
  (338, Color(0xFFDF4482)),
  (360, Color(0xFFE5484D)),
];
const _slate = Color(0xFF64748B);

/// Nada permata untuk warna tersimpan; abu-abu menjadi batu tulis.
Color jewelOf(int stored) {
  final h = HSLColor.fromColor(Color(stored));
  if (h.saturation < .15) return _slate;
  for (var i = 1; i < _jewels.length; i++) {
    final (to, b) = _jewels[i];
    if (h.hue > to) continue;
    final (from, a) = _jewels[i - 1];
    return Color.lerp(a, b, (h.hue - from) / (to - from))!;
  }
  return _jewels.last.$2;
}

/// Warna kategori untuk ikon garis, grafik, dan batang: nada permatanya,
/// digelapkan di mode terang dan dicerahkan di mode gelap.
Color toneOf(int stored, {required bool dark}) {
  final h = HSLColor.fromColor(jewelOf(stored));
  return h
      .withSaturation(h.saturation.clamp(.0, .78).toDouble())
      .withLightness(dark ? .68 : .44)
      .toColor();
}

/// Jarak dua warna menurut mata (Oklab); di bawah sekitar .1 sulit dibedakan
/// pada irisan grafik yang kecil.
double colorDistance(Color a, Color b) {
  (double, double, double) lab(Color c) {
    double lin(double v) =>
        v <= .04045 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
    final r = lin(c.r), g = lin(c.g), b = lin(c.b);
    double root(double v) => math.pow(v, 1 / 3).toDouble();
    final l = root(.4122214708 * r + .5363325363 * g + .0514459929 * b);
    final m = root(.2119034982 * r + .6806995451 * g + .1073969566 * b);
    final s = root(.0883024619 * r + .2817188376 * g + .6299787005 * b);
    return (
      .2104542553 * l + .7936177850 * m - .0040720468 * s,
      1.9779984951 * l - 2.4285922050 * m + .4505937099 * s,
      .0259040371 * l + .7827717662 * m - .8086757660 * s,
    );
  }

  final (l1, a1, b1) = lab(a);
  final (l2, a2, b2) = lab(b);
  return math.sqrt(
    math.pow(l1 - l2, 2) + math.pow(a1 - a2, 2) + math.pow(b1 - b2, 2),
  );
}

/// Membuat warna berurutan mudah dibedakan tanpa mengubah ronanya: warna yang
/// mirip dengan pendahulunya digelapkan atau diterangkan.
List<Color> distinct(List<Color> colors, {required bool dark}) {
  final out = <Color>[];
  for (final c in colors) {
    final h = HSLColor.fromColor(c);
    var best = c;
    var far = -1.0;
    for (final x in [
      c,
      for (final l in dark ? const [.5, .84, .4] : const [.27, .64])
        h.withLightness(l).toColor(),
    ]) {
      final near = out.fold(9.0, (a, o) => math.min(a, colorDistance(x, o)));
      if (near > far) {
        best = x;
        far = near;
      }
      if (near >= .1) break;
    }
    out.add(best);
  }
  return out;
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
      hero: const [Color(0xFF6B2A24), Color(0xFFA2472A), Color(0xFFA85D18)],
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
      hero: const [Color(0xFF3C1A16), Color(0xFF66301C), Color(0xFF774516)],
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
      hero: const [Color(0xFF14266B), Color(0xFF1656AE), Color(0xFF0E7F9F)],
    ),
    AppColors.darkColors.copyWith(
      bg: const Color(0xFF080C12),
      surface: const Color(0xFF11161E),
      soft: const Color(0xFF19202B),
      line: const Color(0xFF242D3A),
      brand: const Color(0xFF6CB4FF),
      brandSoft: const Color(0xFF10263F),
      onBrand: const Color(0xFF021A33),
      hero: const [Color(0xFF0E1A48), Color(0xFF103E7C), Color(0xFF0C5D74)],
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
      hero: const [Color(0xFF2B1B70), Color(0xFF5B36B8), Color(0xFF9C41B4)],
    ),
    AppColors.darkColors.copyWith(
      bg: const Color(0xFF0C0A12),
      surface: const Color(0xFF16131E),
      soft: const Color(0xFF201C2B),
      line: const Color(0xFF2D283B),
      brand: const Color(0xFFB79CFF),
      brandSoft: const Color(0xFF251A40),
      onBrand: const Color(0xFF160A33),
      hero: const [Color(0xFF1D124A), Color(0xFF3E2580), Color(0xFF6D2D7E)],
    ),
  ),
  Palette(
    'senja',
    'Senja',
    AppColors.light.copyWith(
      bg: const Color(0xFFFBF5F3),
      soft: const Color(0xFFF7ECE9),
      line: const Color(0xFFF0E0DB),
      ink: const Color(0xFF24121A),
      mute: const Color(0xFF6F5A61),
      faint: const Color(0xFF755F66),
      brand: const Color(0xFFA12C5F),
      brandSoft: const Color(0xFFFCE5EA),
      hero: const [Color(0xFF641A52), Color(0xFFB2334F), Color(0xFFBF4F22)],
    ),
    AppColors.darkColors.copyWith(
      bg: const Color(0xFF120B0D),
      surface: const Color(0xFF1C1316),
      soft: const Color(0xFF271B1F),
      line: const Color(0xFF36262B),
      mute: const Color(0xFFB9A5AB),
      faint: const Color(0xFFA08D93),
      brand: const Color(0xFFFF9C8F),
      brandSoft: const Color(0xFF3D1C22),
      onBrand: const Color(0xFF330A0D),
      hero: const [Color(0xFF3E1236), Color(0xFF751F38), Color(0xFF83381B)],
    ),
  ),
  Palette(
    'anggrek',
    'Anggrek',
    AppColors.light.copyWith(
      bg: const Color(0xFFFAF4F9),
      soft: const Color(0xFFF5EAF3),
      line: const Color(0xFFEDDDEA),
      ink: const Color(0xFF1F1220),
      mute: const Color(0xFF69586A),
      faint: const Color(0xFF705E71),
      brand: const Color(0xFFA32A86),
      brandSoft: const Color(0xFFFAE3F3),
      hero: const [Color(0xFF4A1D78), Color(0xFF9A2C8C), Color(0xFFC2366B)],
    ),
    AppColors.darkColors.copyWith(
      bg: const Color(0xFF110A11),
      surface: const Color(0xFF1B131B),
      soft: const Color(0xFF261B26),
      line: const Color(0xFF352635),
      mute: const Color(0xFFB6A5B6),
      faint: const Color(0xFF9D8C9D),
      brand: const Color(0xFFF59ADB),
      brandSoft: const Color(0xFF381831),
      onBrand: const Color(0xFF2E0726),
      hero: const [Color(0xFF2E1450), Color(0xFF661E60), Color(0xFF80264A)],
    ),
  ),
  Palette(
    'toska',
    'Toska',
    AppColors.light.copyWith(
      bg: const Color(0xFFF1F8F8),
      soft: const Color(0xFFE7F2F2),
      line: const Color(0xFFD8E9E9),
      brand: const Color(0xFF0B6A78),
      brandSoft: const Color(0xFFDDF3F4),
      hero: const [Color(0xFF0B3F66), Color(0xFF0B7285), Color(0xFF17826B)],
    ),
    AppColors.darkColors.copyWith(
      bg: const Color(0xFF070D0E),
      surface: const Color(0xFF101819),
      soft: const Color(0xFF172324),
      line: const Color(0xFF223234),
      brand: const Color(0xFF5CD6DE),
      brandSoft: const Color(0xFF0E3136),
      onBrand: const Color(0xFF02262A),
      hero: const [Color(0xFF08293F), Color(0xFF0A4C59), Color(0xFF115848)],
    ),
  ),
];

/// Kunci tema untuk tiap tab: Beranda memakai tema pilihan, tab lain punya
/// warnanya sendiri supaya langsung dikenali. Tab yang warnanya kebetulan sama
/// dengan tema pilihan memakai zamrud.
String tabPalette(String base, int tab) {
  final own = switch (tab) {
    1 => 'grape',
    2 => 'senja',
    3 => 'ocean',
    _ => base,
  };
  final clash =
      own == base ||
      (tab == 1 && base == 'anggrek') ||
      (tab == 2 && base == 'pastel');
  return tab >= 1 && tab <= 3 && clash ? 'emerald' : own;
}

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
