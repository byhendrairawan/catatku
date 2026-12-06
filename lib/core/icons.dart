import 'package:material_ui/material_ui.dart';

import 'ph.dart';

/// Ikon vektor duotone dari set SVG Phosphor (lisensi MIT), dikemas sebagai
/// font vektor kecil (hanya ikon yang dipakai) supaya ringan dan tajam di semua layar.
/// Kunci teks disimpan di database supaya data lama tetap terbaca.
const appIcons = <String, Duo>{
  // makan & belanja
  'food': PhD.forkKnife,
  'pizza': PhD.pizza,
  'noodle': PhD.bowlFood,
  'burger': PhD.hamburger,
  'coffee': PhD.coffee,
  'cook': PhD.cookingPot,
  'cart': PhD.shoppingCart,
  'store': PhD.storefront,
  // transport
  'bus': PhD.bus,
  'car': PhD.car,
  'motor': PhD.motorcycle,
  'train': PhD.train,
  'taxi': PhD.taxi,
  'fuel': PhD.gasPump,
  'plane': PhD.airplaneTilt,
  // rumah & tagihan
  'home': PhD.houseLine,
  'receipt': PhD.receipt,
  'bolt': PhD.lightning,
  'water': PhD.drop,
  'wifi': PhD.wifiHigh,
  'phone': PhD.deviceMobile,
  'tv': PhD.television,
  'tools': PhD.wrench,
  // gaya hidup
  'film': PhD.filmStrip,
  'popcorn': PhD.popcorn,
  'music': PhD.musicNotes,
  'game': PhD.gameController,
  'health': PhD.heartbeat,
  'pill': PhD.pill,
  'aid': PhD.firstAid,
  'shirt': PhD.tShirt,
  'cosmetic': PhD.sparkle,
  'cut': PhD.scissors,
  'edu': PhD.graduationCap,
  'baby': PhD.baby,
  'paw': PhD.pawPrint,
  'gym': PhD.barbell,
  'gift': PhD.gift,
  'plant': PhD.plant,
  'shield': PhD.shieldCheck,
  'umbrella': PhD.umbrella,
  'dots': PhD.dotsThreeOutline,
  // pemasukan & keuangan
  'brief': PhD.briefcase,
  'coins': PhD.coins,
  'trend': PhD.trendUp,
  'wallet': PhD.wallet,
  'piggy': PhD.piggyBank,
  'cash': PhD.money,
  'card': PhD.creditCard,
  'bank': PhD.bank,
  'handcoins': PhD.handCoins,
  'handshake': PhD.handshake,
  'rocket': PhD.rocket,
  'medal': PhD.medal,
  'crown': PhD.crown,
  'flag': PhD.flag,
  // navigasi & utilitas
  'book': PhD.notebook,
  'books': PhD.books,
  'repeat': PhD.repeat,
  'tag': PhD.tag,
  'star': PhD.star,
  'target': PhD.target,
  'swap': PhD.arrowsLeftRight,
  'cal': PhD.calendarBlank,
  'calcheck': PhD.calendarCheck,
  'user': PhD.user,
  'layers': PhD.stack,
  'chart': PhD.chartLineUp,
  'pie': PhD.chartPieSlice,
  'bar': PhD.chartBar,
  'bulb': PhD.lightbulb,
  'gear': PhD.gear,
  'grid': PhD.squaresFour,
  'bell': PhD.bell,
  'lock': PhD.lock,
  'eye': PhD.eyeSlash,
  'sun': PhD.sun,
  'vibrate': PhD.vibrate,
  'csv': PhD.fileCsv,
  'export': PhD.export,
  'restore': PhD.clockCounterClockwise,
  'bookmark': PhD.bookmarkSimple,
  'list': PhD.listBullets,
};

Duo iconOf(String key) => appIcons[key] ?? PhD.dotsThreeOutline;

/// Menggambar ikon duotone: lapisan isi transparan di belakang garis.
class DuoIcon extends StatelessWidget {
  const DuoIcon(
    this.icon, {
    super.key,
    this.size = 24,
    this.color,
    this.secondaryOpacity = .28,
    this.secondaryColor,
  });
  final Duo icon;
  final double size;
  final Color? color;
  final Color? secondaryColor;
  final double secondaryOpacity;
  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color ?? const Color(0xFF000000);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            icon.secondary,
            size: size,
            color: (secondaryColor ?? c).withValues(alpha: secondaryOpacity),
          ),
          Icon(icon.primary, size: size, color: c),
        ],
      ),
    );
  }
}

const categoryIconKeys = [
  'food',
  'burger',
  'pizza',
  'noodle',
  'coffee',
  'cook',
  'cart',
  'store',
  'bus',
  'car',
  'motor',
  'train',
  'taxi',
  'fuel',
  'plane',
  'home',
  'receipt',
  'bolt',
  'water',
  'wifi',
  'phone',
  'tv',
  'tools',
  'film',
  'popcorn',
  'music',
  'game',
  'health',
  'pill',
  'aid',
  'shirt',
  'cosmetic',
  'cut',
  'edu',
  'baby',
  'paw',
  'gym',
  'gift',
  'plant',
  'shield',
  'umbrella',
  'brief',
  'coins',
  'trend',
  'wallet',
  'piggy',
  'handcoins',
  'rocket',
  'dots',
];
const bookIconKeys = [
  'book',
  'books',
  'home',
  'plane',
  'brief',
  'baby',
  'car',
  'gift',
  'piggy',
  'edu',
  'paw',
  'rocket',
];
const accountIconKeys = [
  'wallet',
  'cash',
  'card',
  'bank',
  'piggy',
  'coins',
  'trend',
  'phone',
  'home',
  'car',
  'shield',
];
const goalIconKeys = [
  'target',
  'flag',
  'plane',
  'home',
  'car',
  'motor',
  'edu',
  'baby',
  'phone',
  'gift',
  'shield',
  'umbrella',
  'rocket',
  'medal',
  'crown',
  'piggy',
];
