import 'package:material_ui/material_ui.dart';

import '../domain/season.dart';
import 'theme.dart';

/// Bentuk kartu di satu tema.
enum CardStyle {
  /// Bayangan halus.
  soft,

  /// Lembar kertas: garis tepi saja, tanpa bayangan.
  paper,

  /// Garis tegas dan bayangan padat, seperti poster cetak.
  poster,

  /// Bibir tebal di bawah, seperti mainan plastik.
  chunky,

  /// Kertas berlapis (terang) atau kaca gelap bergaris emas (gelap).
  painted,
}

/// Jilid di tepi atas sampul buku.
enum Binding { spiral, stitch, rope, rings, tape, ribbon, coils, gold }

/// Gambar khas tema, dipakai samar di latar halaman dan di sampul.
enum Scene { none, paper, waves, night, sun, petals, bubbles, painting }

/// Karakter satu tema selain warnanya: huruf judul, sudut, gaya kartu, jilid
/// buku, dan gambar latar. Berlaku di semua tab, juga saat tab punya warna
/// sendiri, supaya tema terasa di seluruh aplikasi.
@immutable
class Look {
  const Look({
    this.font = kFont,
    this.scale = 1,
    this.card = const BorderRadius.all(Radius.circular(20)),
    this.small = const BorderRadius.all(Radius.circular(14)),
    this.cover = const BorderRadius.all(Radius.circular(24)),
    this.sheet = 28,
    this.icon = .32,
    this.style = CardStyle.soft,
    this.binding = Binding.spiral,
    this.scene = Scene.none,
    this.sceneTint = const Color(0x00000000),
    this.nightDock = false,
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
  final Scene scene;

  /// Warna gambar di sampul; teks putih harus tetap terbaca di atasnya.
  final Color sceneTint;

  /// Navigasi berwarna malam walau aplikasinya di mode terang.
  final bool nightDock;

  /// Tema berlatar lukisan (assets/seni).
  bool get painted => scene == Scene.painting;

  List<BoxShadow> shadow(AppColors c) => switch (style) {
    CardStyle.soft => c.shadow,
    CardStyle.paper => const [],
    CardStyle.poster => [BoxShadow(color: edge(c), offset: const Offset(3, 3))],
    CardStyle.chunky => [BoxShadow(color: c.line, offset: const Offset(0, 4))],
    CardStyle.painted when c.dark => const [
      BoxShadow(color: Color(0x66000000), blurRadius: 14, offset: Offset(0, 6)),
    ],
    CardStyle.painted => const [
      BoxShadow(color: Color(0x2E432A3A), blurRadius: 14, offset: Offset(0, 7)),
      BoxShadow(color: Color(0x1F432A3A), blurRadius: 3, offset: Offset(0, 2)),
    ],
  };

  Color edge(AppColors c) => switch (style) {
    CardStyle.soft => c.dark ? c.line : c.line.withValues(alpha: .7),
    CardStyle.paper || CardStyle.chunky => c.line,
    CardStyle.painted =>
      c.dark ? const Color(0x73D9A860) : const Color(0xCCFFFFFF),
    CardStyle.poster => Color.lerp(c.line, c.ink, c.dark ? .3 : .75)!,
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

/// Kelopak: dua sudut bulat berseberangan, dua sudut runcing.
BorderRadius _petal(double big, double small) => BorderRadius.only(
  topLeft: Radius.circular(big),
  topRight: Radius.circular(small),
  bottomRight: Radius.circular(big),
  bottomLeft: Radius.circular(small),
);

final lukisanLook = Look(
  card: _all(16),
  small: _all(12),
  cover: _all(20),
  sheet: 26,
  icon: .3,
  style: CardStyle.painted,
  binding: Binding.gold,
  scene: Scene.painting,
  nightDock: true,
);
final kremLook = Look(
  font: 'JudulKrem',
  card: _all(8),
  small: _all(6),
  cover: _all(10),
  sheet: 12,
  icon: .2,
  style: CardStyle.paper,
  binding: Binding.stitch,
  scene: Scene.paper,
  sceneTint: const Color(0x14000000),
);
final lautLook = Look(
  font: 'JudulLaut',
  scale: 1.12,
  card: _all(14),
  small: _all(10),
  cover: _all(18),
  sheet: 22,
  icon: .28,
  binding: Binding.rope,
  scene: Scene.waves,
  sceneTint: const Color(0x2E001A44),
);
final unguLook = Look(
  font: 'JudulUngu',
  card: _all(26),
  small: _all(16),
  cover: _all(28),
  sheet: 34,
  icon: .4,
  binding: Binding.rings,
  scene: Scene.night,
  sceneTint: const Color(0x40FFFFFF),
  nightDock: true,
);
final senjaLook = Look(
  font: 'JudulSenja',
  card: _all(4),
  small: _all(3),
  cover: _all(4),
  sheet: 6,
  icon: .1,
  style: CardStyle.poster,
  binding: Binding.tape,
  scene: Scene.sun,
  sceneTint: const Color(0x33FFB347),
  nightDock: true,
);
final anggrekLook = Look(
  font: 'JudulAnggrek',
  scale: 1.06,
  card: _petal(30, 8),
  small: _petal(16, 5),
  cover: _petal(40, 10),
  sheet: 40,
  icon: .5,
  binding: Binding.ribbon,
  scene: Scene.petals,
  sceneTint: const Color(0x24300030),
);
final toskaLook = Look(
  font: 'JudulToska',
  scale: 1.05,
  card: _all(30),
  small: _all(22),
  cover: _all(34),
  sheet: 38,
  icon: .5,
  style: CardStyle.chunky,
  binding: Binding.coils,
  scene: Scene.bubbles,
  sceneTint: const Color(0x26002A33),
);

/// Berkas lukisan untuk warna ini; null bila temanya tidak memakai lukisan.
extension PaintingX on AppColors {
  /// Sampul kartu utama.
  String? get coverArt => look.painted ? _art('sampul') : null;

  /// Sampul untuk [part] hari ini. Kertas digambar sore, malam digambar malam,
  /// jadi keduanya memakai berkas bawaan. Mode gelap tidak punya siang supaya
  /// tetap teduh di mata.
  String? coverArtAt(DayPart part) => !look.painted
      ? null
      : switch ((dark, part)) {
          (false, DayPart.dusk) ||
          (true, DayPart.night) ||
          (true, DayPart.day) => coverArt,
          _ => _art('sampul-${part.file}'),
        };

  /// Latar halaman. Latar hitam pekat (AMOLED) tetap hitam.
  String? pageArt({required bool wide}) =>
      look.painted && bg != const Color(0xFF000000)
      ? _art(wide ? 'lebar' : 'hp')
      : null;

  String _art(String part) =>
      'assets/seni/${dark ? 'malam' : 'kertas'}-$part.webp';
}
