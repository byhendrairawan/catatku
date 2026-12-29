import 'package:material_ui/material_ui.dart';

import '../domain/season.dart';
import 'icon_paint.dart' show IconPack;
import 'theme.dart';

/// Bentuk kartu di satu tema.
enum CardStyle {
  /// Kertas berlapis (terang) atau kaca gelap bergaris emas (gelap).
  paper,

  /// Lembar cetak kayu: garis tepi tinta dan bayangan rata yang sedikit
  /// bergeser, seperti cetakan yang tidak pas benar.
  print,

  /// Lembar kain mori: garis tepi soga dan bayangan hangat yang tipis.
  batik,
}

/// Jilid di tepi atas sampul buku.
enum Binding {
  /// Kawat spiral berwarna emas.
  gold,

  /// Jahitan benang buku Jepang (yotsume toji).
  toji,

  /// Pinggiran kain bermotif tumpal dari prada emas.
  tumpal,
}

/// Karakter satu tema selain warnanya: huruf judul, sudut, gaya kartu, jilid
/// buku, lukisan, dan paket ikon. Berlaku di semua tab, juga saat tab punya
/// warna sendiri, supaya tema terasa di seluruh aplikasi.
@immutable
class Look {
  const Look({
    this.font = kFont,
    this.scale = 1,
    required this.card,
    required this.small,
    required this.cover,
    required this.sheet,
    required this.icon,
    required this.style,
    required this.binding,
    required this.pack,
    required this.art,
    required this.pick,
    required this.onPick,
    required this.glint,
    required this.dock,
    required this.plate,
  });

  /// Huruf judul. Teks isi dan semua nominal tetap [kFont], supaya angka sejajar
  /// dan sama mudah dibaca di semua tema.
  final String font;

  /// Pembesar huruf judul, untuk huruf yang tampak lebih kecil dari ukurannya.
  final double scale;

  /// Sudut kartu, tombol dan kotak kecil, serta sampul buku.
  final BorderRadius card, small, cover;

  /// Sudut atas lembar.
  final double sheet;

  /// Sudut kotak ikon, bagian dari ukurannya (.5 = bundar).
  final double icon;
  final CardStyle style;
  final Binding binding;

  /// Gambar dan gaya ikon.
  final IconPack pack;

  /// Awalan berkas lukisan di assets/seni: mode terang, mode gelap.
  final (String, String) art;

  /// Bidang tab yang dibuka dan tombol catat, serta warna di atasnya.
  final Color pick, onPick;

  /// Ikon kecil di atas sampul dan menu.
  final Color glint;

  /// Bidang, garis, dan tulisan navigasi di mode terang.
  final (Color, Color, Color) dock;

  /// Bidang di balik tulisan sampul, sewarna sisi kiri lukisannya: mode
  /// terang, mode gelap.
  final (Color, Color) plate;

  List<BoxShadow> shadow(AppColors c) => switch ((style, c.dark)) {
    (CardStyle.paper, true) => const [
      BoxShadow(color: Color(0x66000000), blurRadius: 14, offset: Offset(0, 6)),
    ],
    (CardStyle.paper, false) => const [
      BoxShadow(color: Color(0x2E432A3A), blurRadius: 14, offset: Offset(0, 7)),
      BoxShadow(color: Color(0x1F432A3A), blurRadius: 3, offset: Offset(0, 2)),
    ],
    (CardStyle.print, true) => const [
      BoxShadow(color: Color(0xFF0D0A08), offset: Offset(2.5, 3)),
    ],
    (CardStyle.print, false) => const [
      BoxShadow(color: Color(0xFFCDB78E), offset: Offset(2.5, 3)),
    ],
    (CardStyle.batik, true) => const [
      BoxShadow(color: Color(0x80000000), blurRadius: 10, offset: Offset(0, 4)),
    ],
    (CardStyle.batik, false) => const [
      BoxShadow(color: Color(0x335A2C12), blurRadius: 9, offset: Offset(0, 4)),
      BoxShadow(color: Color(0x1F5A2C12), blurRadius: 2, offset: Offset(0, 1)),
    ],
  };

  Color edge(AppColors c) => switch ((style, c.dark)) {
    (CardStyle.paper, true) => const Color(0x73D9A860),
    (CardStyle.paper, false) => const Color(0xCCFFFFFF),
    (CardStyle.print, true) => const Color(0x59E9DCC6),
    (CardStyle.print, false) => const Color(0xA61B2740),
    (CardStyle.batik, true) => const Color(0x80C98A3C),
    (CardStyle.batik, false) => const Color(0xB3B98236),
  };

  /// Huruf judul dengan ukuran dan warna dari [s].
  TextStyle title(TextStyle s) => font == kFont
      ? s
      : s.copyWith(
          fontFamily: font,
          letterSpacing: 0,
          fontSize: s.fontSize! * scale,
        );
}

extension LookX on BuildContext {
  Look get look => c.look;
}

BorderRadius _all(double r) => BorderRadius.all(Radius.circular(r));

final kertasLook = Look(
  card: _all(16),
  small: _all(12),
  cover: _all(20),
  sheet: 26,
  icon: .3,
  style: CardStyle.paper,
  binding: Binding.gold,
  pack: IconPack.kertas,
  art: ('kertas', 'malam'),
  pick: const Color(0xFFF3CE8E),
  onPick: const Color(0xFF1E2A30),
  glint: const Color(0xFFF3CE8E),
  dock: (
    const Color(0xFF1B4C58),
    const Color(0xFF3C7480),
    const Color(0xFFD5E3E1),
  ),
  plate: (const Color(0xFF1D5560), const Color(0xFF0B111C)),
);

final jepangLook = Look(
  font: 'JudulJepang',
  scale: 1.06,
  card: _all(6),
  small: _all(5),
  cover: _all(8),
  sheet: 12,
  icon: .16,
  style: CardStyle.print,
  binding: Binding.toji,
  pack: IconPack.jepang,
  art: ('ukiyo', 'sumi'),
  pick: const Color(0xFFC23A26),
  onPick: const Color(0xFFFFF7E6),
  glint: const Color(0xFFF6E3BC),
  dock: (
    const Color(0xFF17345F),
    const Color(0xFF4A6C97),
    const Color(0xFFD9E1E6),
  ),
  plate: (const Color(0xFF1F4272), const Color(0xFF15110E)),
);

final jawaLook = Look(
  font: 'JudulJawa',
  scale: 1.12,
  card: _all(11),
  small: _all(9),
  cover: _all(14),
  sheet: 20,
  icon: .15,
  style: CardStyle.batik,
  binding: Binding.tumpal,
  pack: IconPack.jawa,
  art: ('sogan', 'kelir'),
  pick: const Color(0xFFE9B44C),
  onPick: const Color(0xFF2B130A),
  glint: const Color(0xFFF6D98F),
  dock: (
    const Color(0xFF4F2611),
    const Color(0xFF9A6630),
    const Color(0xFFF0DDBB),
  ),
  plate: (const Color(0xFF532913), const Color(0xFF160E09)),
);

/// Berkas lukisan untuk warna ini.
extension PaintingX on AppColors {
  /// Sampul kartu utama.
  String get coverArt => _art('sampul');

  /// Sampul untuk [part] hari ini. Mode terang digambar sore, mode gelap
  /// digambar malam, jadi keduanya memakai berkas bawaan. Mode gelap tidak
  /// punya siang supaya tetap teduh di mata.
  String coverArtAt(DayPart part) => switch ((dark, part)) {
    (false, DayPart.dusk) ||
    (true, DayPart.night) ||
    (true, DayPart.day) => coverArt,
    _ => _art('sampul-${part.file}'),
  };

  /// Latar halaman. Latar hitam pekat (AMOLED) tetap hitam.
  String? pageArt({required bool wide}) =>
      bg != const Color(0xFF000000) ? _art(wide ? 'lebar' : 'hp') : null;

  String _art(String part) =>
      'assets/seni/${dark ? look.art.$2 : look.art.$1}-$part.webp';
}
