import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'look.dart';
import 'ph.dart';

/// Sistem desain Celengin. Semua teks utama lolos kontras WCAG AA.
const kFont = 'Figtree';

/// Huruf berlebar tetap untuk kode dan catatan teknis. Dibawa sendiri karena nama
/// `monospace` tidak dikenal di iOS, macOS, dan Windows.
const kMono = 'StrukMono';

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
    required this.look,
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

  /// Bentuk, huruf, dan gambar khas tema.
  final Look look;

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
    Look? look,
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
    look: look ?? this.look,
  );
  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors || identical(other, this) || t <= 0) return this;
    if (t >= 1) return other;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    // Warnanya mengalir; bentuk dan gambar temanya berganti di tengah jalan.
    final near = t < .5 ? this : other;
    return AppColors(
      bg: mix(bg, other.bg),
      surface: mix(surface, other.surface),
      soft: mix(soft, other.soft),
      line: mix(line, other.line),
      ink: mix(ink, other.ink),
      mute: mix(mute, other.mute),
      faint: mix(faint, other.faint),
      brand: mix(brand, other.brand),
      brandSoft: mix(brandSoft, other.brandSoft),
      onBrand: mix(onBrand, other.onBrand),
      expense: mix(expense, other.expense),
      spend: mix(spend, other.spend),
      income: mix(income, other.income),
      gold: mix(gold, other.gold),
      hero: [
        for (final (i, x) in hero.indexed)
          i < other.hero.length ? mix(x, other.hero[i]) : x,
      ],
      dark: near.dark,
      look: near.look,
    );
  }
}

extension HeadingX on BuildContext {
  /// Judul kartu dan bagian, dengan huruf judul tema.
  TextStyle get heading => c.look.title(
    TextStyle(
      fontFamily: kFont,
      fontSize: 16,
      fontWeight: FontWeight.w700,
      letterSpacing: -.1,
      color: c.ink,
    ),
  );
}

extension ColorsX on BuildContext {
  AppColors get c => Theme.of(this).extension<AppColors>()!;
}

/// Huruf sistem diperbesar cukup jauh (di atas 130%): baris yang menaruh nama
/// dan nominal bersebelahan harus bertumpuk supaya keduanya tetap terbaca.
bool isBigText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 13;

/// Roda warna permata Celengin. Warna kategori bisa apa saja (pilihan pengguna,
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

/// Warna teks [col] di atas alas tipis dari warna yang sama.
Color onTint(BuildContext context, Color col, double alpha) => readableOn(
  col,
  Color.alphaBlend(col.withValues(alpha: alpha), context.c.bg),
  dark: context.c.dark,
);

/// Angka uang: tabular supaya kolom rapi, sedikit dirapatkan.
const moneyFeatures = [FontFeature.tabularFigures()];

/// Pilihan tema. Tiap tema punya versi terang dan gelap, bentuknya sendiri
/// ([Look]), dan tiga warna pendamping untuk tab lain; semua warna merek lolos
/// kontras AA terhadap latar kartu.
class Palette {
  const Palette(
    this.key,
    this.label,
    this.tagline,
    this.light,
    this.dark,
    this.tabs, {
    this.special = false,
  });
  final String key, label;

  /// Suasana tema dalam satu baris, untuk pemilih tema.
  final String tagline;
  final AppColors light, dark;

  /// Edisi khusus, diberi tanda di pemilih tema.
  final bool special;

  /// Warna Statistik, Rencana, dan Dompet: berbeda satu sama lain, serasi
  /// dengan temanya.
  final List<Color> tabs;
}

final palettes = <Palette>[
  // Pertama = bawaan: kertas berlapis di mode terang, malam bulan di mode gelap.
  Palette(
    'lukisan',
    'Lukisan kertas',
    'Lanskap kertas dan malam bulan',
    AppColors(
      look: kertasLook,
      bg: const Color(0xFFFBF1E3),
      surface: const Color(0xFFFEF8EE),
      soft: const Color(0xFFF5EADB),
      line: const Color(0xFFE3D3BD),
      ink: const Color(0xFF16323B),
      mute: const Color(0xFF43565D),
      faint: const Color(0xFF4C5F65),
      brand: const Color(0xFF17525B),
      brandSoft: const Color(0xFFFBE3B6),
      onBrand: const Color(0xFFFFFFFF),
      expense: const Color(0xFFC8281C),
      spend: const Color(0xFFAB4E27),
      income: const Color(0xFF067647),
      gold: const Color(0xFF7E5B12),
      hero: const [Color(0xFF17464F), Color(0xFF1D5560), Color(0xFF2B7076)],
      dark: false,
    ),
    AppColors(
      look: kertasLook,
      bg: const Color(0xFF0C1320),
      surface: const Color(0xFF0F1826),
      soft: const Color(0xFF1B2638),
      line: const Color(0xFF33405A),
      ink: const Color(0xFFF8EFE0),
      mute: const Color(0xFFC2BBAD),
      faint: const Color(0xFFADA79B),
      brand: const Color(0xFFE9BC75),
      brandSoft: const Color(0xFF3A2F20),
      onBrand: const Color(0xFF231604),
      expense: const Color(0xFFFF7A6E),
      spend: const Color(0xFFEE9A6C),
      income: const Color(0xFF4ADE9B),
      gold: const Color(0xFFE5C07B),
      hero: const [Color(0xFF0C1320), Color(0xFF172236), Color(0xFF2A3A57)],
      dark: true,
    ),
    const [Color(0xFF7B459F), Color(0xFFA83F31), Color(0xFF2358A8)],
  ),
  // Cetak kayu di atas washi (terang), sapuan tinta dan bulan merah (gelap).
  Palette(
    'jepang',
    'Lukisan Jepang',
    'Ombak, Gunung Fuji, dan tinta',
    AppColors(
      look: jepangLook,
      bg: const Color(0xFFF5ECD8),
      surface: const Color(0xFFFCF6E8),
      soft: const Color(0xFFEFE3CA),
      line: const Color(0xFFD5C39E),
      ink: const Color(0xFF1B2740),
      mute: const Color(0xFF3F475A),
      faint: const Color(0xFF495163),
      brand: const Color(0xFF1F4272),
      brandSoft: const Color(0xFFF3D3BC),
      onBrand: const Color(0xFFFFFFFF),
      expense: const Color(0xFFB92B1B),
      spend: const Color(0xFFA54924),
      income: const Color(0xFF1F6B45),
      gold: const Color(0xFF79560F),
      hero: const [Color(0xFF17345F), Color(0xFF1F4272), Color(0xFF2A5B8B)],
      dark: false,
    ),
    AppColors(
      look: jepangLook,
      bg: const Color(0xFF171310),
      surface: const Color(0xFF201A16),
      soft: const Color(0xFF2C2520),
      line: const Color(0xFF4A4037),
      ink: const Color(0xFFF5EBDA),
      mute: const Color(0xFFC6B9A7),
      faint: const Color(0xFFB0A392),
      brand: const Color(0xFFF2937A),
      brandSoft: const Color(0xFF45271D),
      onBrand: const Color(0xFF2A0D06),
      expense: const Color(0xFFFF7F6E),
      spend: const Color(0xFFEE9A6C),
      income: const Color(0xFF7CCB9A),
      gold: const Color(0xFFE5C07B),
      hero: const [Color(0xFF171310), Color(0xFF2B211B), Color(0xFF55261A)],
      dark: true,
    ),
    const [Color(0xFF6D4287), Color(0xFF7F6211), Color(0xFF1E5139)],
  ),
  // Batik tulis di atas mori (terang), bayangan wayang di kelir (gelap).
  Palette(
    'jawa',
    'Batik Jawa',
    'Gunungan, wayang kulit, dan Merapi',
    AppColors(
      look: jawaLook,
      bg: const Color(0xFFF5E8CD),
      surface: const Color(0xFFFDF6E6),
      soft: const Color(0xFFF1E1C1),
      line: const Color(0xFFDCC398),
      ink: const Color(0xFF331A0D),
      mute: const Color(0xFF5B4433),
      faint: const Color(0xFF63503F),
      brand: const Color(0xFF6E3515),
      brandSoft: const Color(0xFFF4D9A0),
      onBrand: const Color(0xFFFFF8E8),
      expense: const Color(0xFFB3261A),
      spend: const Color(0xFFA44A1D),
      income: const Color(0xFF35692F),
      gold: const Color(0xFF7D5510),
      hero: const [Color(0xFF46200F), Color(0xFF5E2F16), Color(0xFF7A431D)],
      dark: false,
    ),
    AppColors(
      look: jawaLook,
      bg: const Color(0xFF160E09),
      surface: const Color(0xFF21160F),
      soft: const Color(0xFF302118),
      line: const Color(0xFF544030),
      ink: const Color(0xFFF9ECD3),
      mute: const Color(0xFFCDB99C),
      faint: const Color(0xFFB5A188),
      brand: const Color(0xFFEBAE4F),
      brandSoft: const Color(0xFF45290F),
      onBrand: const Color(0xFF2B1505),
      expense: const Color(0xFFFF8068),
      spend: const Color(0xFFEE9A6C),
      income: const Color(0xFFA5C878),
      gold: const Color(0xFFE5C07B),
      hero: const [Color(0xFF160E09), Color(0xFF331B0E), Color(0xFF6B3517)],
      dark: true,
    ),
    // Nila, terong, dan hijau pare anom.
    const [Color(0xFF2B4A72), Color(0xFF94234A), Color(0xFF456119)],
    special: true,
  ),
];

Palette paletteOf(String key) =>
    palettes.firstWhere((p) => p.key == key, orElse: () => palettes.first);

double _ratio(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

/// Mendekatkan [c] ke hitam atau putih sampai kontrasnya dengan [on] cukup.
Color _until(Color c, Color on, double ratio, {required bool darker}) {
  var out = c;
  for (var i = 0; i < 40 && _ratio(out, on) < ratio; i++) {
    out = Color.lerp(out, darker ? Colors.black : Colors.white, .05)!;
  }
  return out;
}

/// Versi terang [c] untuk mode gelap: dinaikkan terangnya, bukan dicampur
/// putih, supaya warnanya tetap hidup.
Color _glow(Color c, Color on) {
  var h = HSLColor.fromColor(c);
  h = h.withSaturation(h.saturation.clamp(.5, .65));
  while (h.lightness < .95 && _ratio(h.toColor(), on) < 7) {
    h = h.withLightness((h.lightness + .02).clamp(0, 1));
  }
  return h.toColor();
}

Color _turn(Color c, double hue, double light) {
  final h = HSLColor.fromColor(c);
  return h
      .withHue((h.hue + hue) % 360)
      .withLightness((h.lightness * light).clamp(0, 1))
      .toColor();
}

/// Tema [base] dengan warna merek lain untuk satu tab. Latar, kartu, dan
/// bentuknya tetap milik tema, jadi tab dikenali tanpa keluar dari suasananya.
AppColors _accented(AppColors base, Color seed) {
  final dark = base.dark;
  final brand = dark
      ? _glow(seed, base.surface)
      // Di atas lukisan butuh cadangan kontras: latarnya tidak polos.
      : _until(seed, base.bg, 7, darker: true);
  // Biru bergerak ke toska, warna lain ke arah hangat: tidak ada yang kusam.
  final hue = HSLColor.fromColor(seed).hue;
  final way = hue > 165 && hue < 250 ? -1 : 1;
  Color cover(double hue, double light) =>
      _until(_turn(seed, hue * way, light), Colors.white, 6, darker: true);
  return base.copyWith(
    brand: brand,
    brandSoft: Color.lerp(base.surface, brand, dark ? .22 : .15),
    onBrand: dark ? Color.lerp(brand, Colors.black, .85) : Colors.white,
    hero: dark
        ? [cover(-14, .4), cover(0, .62), cover(20, .68)]
        : [cover(-14, .55), cover(0, .95), cover(20, 1)],
  );
}

/// Warna aksen dari wallpaper HP (Android 12 ke atas). Null bila tidak ada
/// atau pilihan "Warna ikut wallpaper" mati.
Color? wallpaperAccent;

/// Warna untuk tema dan kecerahan tertentu. [amoled] membuat latar gelap
/// benar-benar hitam (hemat baterai di layar OLED). [tab] 1 sampai 3 memakai
/// warna pendamping tema; 0 dan lainnya warna utamanya.
AppColors colorsFor(
  String palette,
  Brightness b, {
  bool amoled = false,
  int tab = 0,
}) {
  final p = paletteOf(palette);
  var c = b == Brightness.light ? p.light : p.dark;
  if (amoled && c.dark) {
    c = c.copyWith(
      bg: const Color(0xFF000000),
      surface: const Color(0xFF0B0B0D),
      soft: const Color(0xFF151518),
      line: const Color(0xFF222227),
    );
  }
  if (tab >= 1 && tab <= p.tabs.length) return _accented(c, p.tabs[tab - 1]);
  final wall = wallpaperAccent;
  return wall == null ? c : _accented(c, wall);
}

final _themes = <(Brightness, String, bool, int, bool, int?), ThemeData>{};

/// Tema aplikasi. Disimpan per pilihan: menyusunnya mahal, dan objek yang sama
/// membuat Flutter tidak menggambar ulang seluruh layar (selama animasi ganti
/// tema 300 ms) setiap ada catatan yang berubah.
///
/// [dock]: untuk navigasi, yang berwarna malam walau aplikasinya terang.
ThemeData buildTheme(
  Brightness b, {
  String palette = 'lukisan',
  bool amoled = false,
  int tab = 0,
  bool dock = false,
}) => _themes[(b, palette, amoled, tab, dock, wallpaperAccent?.toARGB32())] ??=
    _buildTheme(b, palette, amoled, tab, dock);

ThemeData _buildTheme(
  Brightness b,
  String palette,
  bool amoled,
  int tab,
  bool dock,
) {
  var ac = colorsFor(palette, b, amoled: amoled, tab: tab);
  if (dock && !ac.dark) {
    final night = colorsFor(palette, Brightness.dark);
    final (surface, line, mute) = ac.look.dock;
    ac = colorsFor(palette, Brightness.dark, tab: tab).copyWith(
      surface: surface,
      line: line,
      mute: mute,
      brand: night.brand,
      onBrand: night.onBrand,
    );
    b = Brightness.dark;
  }
  final look = ac.look;
  final scheme = ColorScheme.fromSeed(seedColor: ac.brand, brightness: b)
      .copyWith(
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
  final r14 = RoundedRectangleBorder(borderRadius: look.small);
  return base.copyWith(
    textTheme: base.textTheme
        .apply(bodyColor: ac.ink, displayColor: ac.ink, fontFamily: kFont)
        .copyWith(
          displaySmall: look.title(t(32, FontWeight.w700, ls: -.6, h: 1.1)),
          headlineMedium: look.title(t(28, FontWeight.w700, ls: -.5, h: 1.15)),
          headlineSmall: look.title(t(22, FontWeight.w700, ls: -.3)),
          titleLarge: look.title(t(20, FontWeight.w700, ls: -.2)),
          // Juga dipakai isi kolom pilihan (dropdown), jadi hurufnya huruf isi.
          // Judul kecil memakai [HeadingX.heading].
          titleMedium: t(16, FontWeight.w600),
          titleSmall: t(14, FontWeight.w700),
          bodyLarge: t(16, FontWeight.w500),
          bodyMedium: t(14, FontWeight.w500),
          bodySmall: t(13, FontWeight.w500, c: ac.mute),
          labelLarge: t(14, FontWeight.w600),
          labelMedium: t(13, FontWeight.w600, c: ac.mute),
        ),
    // Tombol kembali dan tutup memakai keluarga ikon yang sama dengan aplikasi.
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const Icon(PhB.arrowLeft),
      closeButtonIconBuilder: (_) => const Icon(PhB.x),
    ),
    // Satu gerak untuk semua layar penuh. Di Android gestur kembali mengintip
    // layar di bawahnya, di Apple geserannya mengikuti jari.
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(
          fallbackColor: ac.bg,
        ),
        for (final p in const [TargetPlatform.iOS, TargetPlatform.macOS])
          p: const PageTransitionsTheme().builders[p]!,
        for (final p in const [
          TargetPlatform.windows,
          TargetPlatform.linux,
          TargetPlatform.fuchsia,
        ])
          p: FadeForwardsPageTransitionsBuilder(backgroundColor: ac.bg),
      },
    ),
    // Bilah atas menyatu dengan latar halaman di bawahnya.
    appBarTheme: AppBarThemeData(
      backgroundColor: ac.bg,
      foregroundColor: ac.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardThemeData(
      color: ac.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: look.card),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: ac.surface,
      selectedColor: ac.brandSoft,
      side: BorderSide(color: ac.line),
      shape: RoundedRectangleBorder(borderRadius: look.small),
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
        borderRadius: look.small,
        borderSide: BorderSide(color: ac.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: look.small,
        borderSide: BorderSide(color: ac.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: look.small,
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
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(look.sheet)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: ac.bg,
      shape: RoundedRectangleBorder(borderRadius: look.card),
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
      textStyle: t(13, FontWeight.w600, c: ac.bg),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ac.ink,
      contentTextStyle: t(14, FontWeight.w600, c: ac.bg),
      shape: r14,
    ),
  );
}
