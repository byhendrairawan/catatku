import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'look.dart';
import 'ph.dart';

/// Sistem desain Catatku: netral sejuk, hijau zamrud tua sebagai warna merek,
/// emas sebagai aksen kecil. Semua teks utama lolos kontras WCAG AA.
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
    this.look = const Look(),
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
    gold: Color(0xFF7E5B12),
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
    this.tabs,
  );
  final String key, label;

  /// Suasana tema dalam satu baris, untuk pemilih tema.
  final String tagline;
  final AppColors light, dark;

  /// Warna Statistik, Rencana, dan Dompet: berbeda satu sama lain, serasi
  /// dengan temanya.
  final List<Color> tabs;
}

final palettes = <Palette>[
  // Pertama = bawaan: kertas berlapis di mode terang, malam bulan di mode gelap.
  Palette(
    'lukisan',
    'Lukisan',
    'Lanskap kertas dan malam bulan',
    AppColors.light.copyWith(
      look: lukisanLook,
      bg: const Color(0xFFFBF1E3),
      surface: const Color(0xFFFEF8EE),
      soft: const Color(0xFFF5EADB),
      line: const Color(0xFFE3D3BD),
      ink: const Color(0xFF16323B),
      mute: const Color(0xFF43565D),
      faint: const Color(0xFF4C5F65),
      brand: const Color(0xFF17525B),
      brandSoft: const Color(0xFFFBE3B6),
      hero: const [Color(0xFF17464F), Color(0xFF1D5560), Color(0xFF2B7076)],
    ),
    AppColors.darkColors.copyWith(
      look: lukisanLook,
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
      hero: const [Color(0xFF0C1320), Color(0xFF172236), Color(0xFF2A3A57)],
    ),
    const [Color(0xFF7B459F), Color(0xFFA83F31), Color(0xFF2358A8)],
  ),
  const Palette(
    'emerald',
    'Zamrud',
    'Khas Catatku: tenang dan rapi',
    AppColors.light,
    AppColors.darkColors,
    [Color(0xFF6A3FC1), Color(0xFFA12C5F), Color(0xFF0B5CAD)],
  ),
  Palette(
    'pastel',
    'Pastel krem',
    'Kertas dan jahitan benang',
    AppColors.light.copyWith(
      look: kremLook,
      bg: const Color(0xFFF6EEDF),
      surface: const Color(0xFFFFFDF6),
      soft: const Color(0xFFF1E6D2),
      line: const Color(0xFFDECDB0),
      ink: const Color(0xFF2A1E14),
      mute: const Color(0xFF65543F),
      faint: const Color(0xFF6B5A46),
      brand: const Color(0xFF9C3F1A),
      brandSoft: const Color(0xFFFBE6D6),
      hero: const [Color(0xFF6B2A24), Color(0xFF96402A), Color(0xFF95511A)],
    ),
    AppColors.darkColors.copyWith(
      look: kremLook,
      bg: const Color(0xFF17110B),
      surface: const Color(0xFF231A12),
      soft: const Color(0xFF2F2419),
      line: const Color(0xFF453626),
      ink: const Color(0xFFF5EFE6),
      mute: const Color(0xFFBDAE9A),
      faint: const Color(0xFFA99A87),
      brand: const Color(0xFFF2A27E),
      brandSoft: const Color(0xFF45291A),
      onBrand: const Color(0xFF2A1208),
      hero: const [Color(0xFF3C1A16), Color(0xFF66301C), Color(0xFF6B3E16)],
    ),
    const [Color(0xFF5E6B1F), Color(0xFF8A2F5C), Color(0xFF33507A)],
  ),
  Palette(
    'ocean',
    'Biru laut',
    'Ombak dan tali kapal',
    AppColors.light.copyWith(
      look: lautLook,
      bg: const Color(0xFFE9F2FB),
      surface: const Color(0xFFFFFFFF),
      soft: const Color(0xFFE0ECF8),
      line: const Color(0xFFC6DAEE),
      ink: const Color(0xFF0B1B33),
      mute: const Color(0xFF4C5D75),
      faint: const Color(0xFF54657D),
      brand: const Color(0xFF0B5CAD),
      brandSoft: const Color(0xFFD6E8FA),
      hero: const [Color(0xFF14266B), Color(0xFF1656AE), Color(0xFF0B6F8C)],
    ),
    AppColors.darkColors.copyWith(
      look: lautLook,
      bg: const Color(0xFF06111F),
      surface: const Color(0xFF0D1D31),
      soft: const Color(0xFF142A44),
      line: const Color(0xFF1F3B5C),
      ink: const Color(0xFFEDF4FC),
      mute: const Color(0xFF9DB2CB),
      faint: const Color(0xFF8DA3BD),
      brand: const Color(0xFF6CB4FF),
      brandSoft: const Color(0xFF12345A),
      onBrand: const Color(0xFF021A33),
      hero: const [Color(0xFF0E1A48), Color(0xFF103E7C), Color(0xFF0C5D74)],
    ),
    const [Color(0xFF0B7A6B), Color(0xFFC2453A), Color(0xFF6A4BB5)],
  ),
  Palette(
    'grape',
    'Ungu',
    'Malam berbintang, bar gelap',
    AppColors.light.copyWith(
      look: unguLook,
      bg: const Color(0xFFECE8FA),
      surface: const Color(0xFFFBFAFF),
      soft: const Color(0xFFE6E0F7),
      line: const Color(0xFFD0C6EE),
      ink: const Color(0xFF150D2E),
      mute: const Color(0xFF554C70),
      faint: const Color(0xFF5D5478),
      brand: const Color(0xFF6A3FC1),
      brandSoft: const Color(0xFFE0D5FA),
      hero: const [Color(0xFF1C1250), Color(0xFF42279A), Color(0xFF7A2F9C)],
    ),
    AppColors.darkColors.copyWith(
      look: unguLook,
      bg: const Color(0xFF0E0920),
      surface: const Color(0xFF1A1333),
      soft: const Color(0xFF261D47),
      line: const Color(0xFF372B61),
      ink: const Color(0xFFF3F0FC),
      mute: const Color(0xFFB0A6CF),
      faint: const Color(0xFFA096C0),
      brand: const Color(0xFFB79CFF),
      brandSoft: const Color(0xFF33235E),
      onBrand: const Color(0xFF160A33),
      hero: const [Color(0xFF150D3A), Color(0xFF33207A), Color(0xFF5E2778)],
    ),
    const [Color(0xFF0B6FB8), Color(0xFFB02A8F), Color(0xFF0E7C66)],
  ),
  Palette(
    'senja',
    'Senja',
    'Poster matahari terbenam',
    AppColors.light.copyWith(
      look: senjaLook,
      bg: const Color(0xFFFFEFE1),
      surface: const Color(0xFFFFFAF5),
      soft: const Color(0xFFFCE4D3),
      line: const Color(0xFFEBC7B0),
      ink: const Color(0xFF24121A),
      mute: const Color(0xFF66505A),
      faint: const Color(0xFF6B555F),
      brand: const Color(0xFFA12C5F),
      brandSoft: const Color(0xFFFBD9DC),
      hero: const [Color(0xFF4A1446), Color(0xFF962B49), Color(0xFF9C3D1B)],
    ),
    AppColors.darkColors.copyWith(
      look: senjaLook,
      bg: const Color(0xFF1A0B12),
      surface: const Color(0xFF29131C),
      soft: const Color(0xFF371B25),
      line: const Color(0xFF512936),
      ink: const Color(0xFFFBEFEF),
      mute: const Color(0xFFC6ADB5),
      faint: const Color(0xFFB49AA3),
      brand: const Color(0xFFFF97B5),
      brandSoft: const Color(0xFF4D2029),
      onBrand: const Color(0xFF330A0D),
      hero: const [Color(0xFF3E1236), Color(0xFF751F38), Color(0xFF7A3318)],
    ),
    const [Color(0xFF4B3FA8), Color(0xFFC2410C), Color(0xFF1E6A7A)],
  ),
  Palette(
    'anggrek',
    'Anggrek',
    'Kelopak bunga dan pita',
    AppColors.light.copyWith(
      look: anggrekLook,
      bg: const Color(0xFFFCEFF6),
      surface: const Color(0xFFFFFBFE),
      soft: const Color(0xFFF8E3EF),
      line: const Color(0xFFECCBE0),
      ink: const Color(0xFF1F1220),
      mute: const Color(0xFF64516A),
      faint: const Color(0xFF6A5770),
      brand: const Color(0xFFA32A86),
      brandSoft: const Color(0xFFFADAEE),
      hero: const [Color(0xFF4A1D78), Color(0xFF9A2C8C), Color(0xFFC2366B)],
    ),
    AppColors.darkColors.copyWith(
      look: anggrekLook,
      bg: const Color(0xFF170A18),
      surface: const Color(0xFF251228),
      soft: const Color(0xFF331A36),
      line: const Color(0xFF4A284D),
      ink: const Color(0xFFF9EFF9),
      mute: const Color(0xFFC1ABC4),
      faint: const Color(0xFFAF99B2),
      brand: const Color(0xFFF59ADB),
      brandSoft: const Color(0xFF4A1F42),
      onBrand: const Color(0xFF2E0726),
      hero: const [Color(0xFF2E1450), Color(0xFF661E60), Color(0xFF80264A)],
    ),
    const [Color(0xFF3F7A2E), Color(0xFFC02A4E), Color(0xFF6D3FC0)],
  ),
  Palette(
    'toska',
    'Toska',
    'Gelembung, serba bulat',
    AppColors.light.copyWith(
      look: toskaLook,
      bg: const Color(0xFFDDF4F1),
      surface: const Color(0xFFFFFFFF),
      soft: const Color(0xFFDAF1EE),
      line: const Color(0xFFB5DDD8),
      ink: const Color(0xFF06262A),
      mute: const Color(0xFF42605F),
      faint: const Color(0xFF486665),
      brand: const Color(0xFF0B6A78),
      brandSoft: const Color(0xFFC9EDEC),
      hero: const [Color(0xFF0B3F66), Color(0xFF0B7285), Color(0xFF17826B)],
    ),
    AppColors.darkColors.copyWith(
      look: toskaLook,
      bg: const Color(0xFF041413),
      surface: const Color(0xFF0A2120),
      soft: const Color(0xFF10302E),
      line: const Color(0xFF1B4543),
      ink: const Color(0xFFECF8F7),
      mute: const Color(0xFF9DBBB9),
      faint: const Color(0xFF8CABA9),
      brand: const Color(0xFF5CD6DE),
      brandSoft: const Color(0xFF0F3F44),
      onBrand: const Color(0xFF02262A),
      hero: const [Color(0xFF08293F), Color(0xFF0A4C59), Color(0xFF115848)],
    ),
    const [Color(0xFF7A3FB0), Color(0xFFD1432F), Color(0xFF2F7D32)],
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
      : _until(seed, base.bg, base.look.painted ? 7 : 5, darker: true);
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
  return tab >= 1 && tab <= p.tabs.length ? _accented(c, p.tabs[tab - 1]) : c;
}

final _themes = <(Brightness, String, bool, int, bool), ThemeData>{};

/// Tema aplikasi. Disimpan per pilihan: menyusunnya mahal, dan objek yang sama
/// membuat Flutter tidak menggambar ulang seluruh layar (selama animasi ganti
/// tema 300 ms) setiap ada catatan yang berubah.
///
/// [dock]: untuk navigasi. Tema dengan [Look.nightDock] memakai warna malam di
/// sana walau aplikasinya terang.
ThemeData buildTheme(
  Brightness b, {
  String palette = 'emerald',
  bool amoled = false,
  int tab = 0,
  bool dock = false,
}) => _themes[(b, palette, amoled, tab, dock)] ??= _buildTheme(
  b,
  palette,
  amoled,
  tab,
  dock,
);

ThemeData _buildTheme(
  Brightness b,
  String palette,
  bool amoled,
  int tab,
  bool dock,
) {
  var ac = colorsFor(palette, b, amoled: amoled, tab: tab);
  if (dock && ac.look.nightDock && !ac.dark) {
    final night = colorsFor(palette, Brightness.dark, tab: tab);
    ac = ac.look.painted
        // Menu dari kertas toska dengan pilihan berwarna emas.
        ? night.copyWith(
            surface: const Color(0xFF1B4C58),
            line: const Color(0xFF3C7480),
            mute: const Color(0xFFD5E3E1),
            brand: colorsFor(palette, Brightness.dark).brand,
            onBrand: colorsFor(palette, Brightness.dark).onBrand,
          )
        : night.copyWith(
            surface: Color.lerp(ac.hero[0], Colors.black, .25),
            line: night.brandSoft,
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
