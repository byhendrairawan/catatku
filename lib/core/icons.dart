import 'package:material_ui/material_ui.dart';

/// Kunci ikon (disimpan di database) → ikon Material Rounded.
const appIcons = <String, IconData>{
  'food': Icons.restaurant_rounded,
  'cart': Icons.shopping_cart_rounded,
  'bus': Icons.directions_bus_rounded,
  'home': Icons.home_rounded,
  'receipt': Icons.receipt_long_rounded,
  'bolt': Icons.bolt_rounded,
  'film': Icons.movie_rounded,
  'health': Icons.favorite_rounded,
  'shirt': Icons.checkroom_rounded,
  'edu': Icons.school_rounded,
  'wifi': Icons.wifi_rounded,
  'coffee': Icons.local_cafe_rounded,
  'plane': Icons.flight_rounded,
  'baby': Icons.child_care_rounded,
  'paw': Icons.pets_rounded,
  'gym': Icons.fitness_center_rounded,
  'car': Icons.directions_car_rounded,
  'game': Icons.sports_esports_rounded,
  'gift': Icons.card_giftcard_rounded,
  'dots': Icons.more_horiz_rounded,
  'brief': Icons.work_rounded,
  'coins': Icons.monetization_on_rounded,
  'trend': Icons.trending_up_rounded,
  'wallet': Icons.account_balance_wallet_rounded,
  'piggy': Icons.savings_rounded,
  'cash': Icons.payments_rounded,
  'card': Icons.credit_card_rounded,
  'bank': Icons.account_balance_rounded,
  'phone': Icons.phone_android_rounded,
  'book': Icons.menu_book_rounded,
  'repeat': Icons.repeat_rounded,
  'tag': Icons.sell_rounded,
  'star': Icons.star_rounded,
  'target': Icons.track_changes_rounded,
  'swap': Icons.swap_horiz_rounded,
  'cal': Icons.calendar_month_rounded,
  'user': Icons.person_rounded,
  'layers': Icons.layers_rounded,
};

IconData iconOf(String key) => appIcons[key] ?? Icons.more_horiz_rounded;

const categoryIconKeys = ['food', 'cart', 'bus', 'home', 'receipt', 'bolt', 'film', 'health', 'shirt', 'edu', 'wifi', 'coffee', 'plane', 'baby', 'paw', 'gym', 'car', 'game', 'gift', 'brief', 'coins', 'trend', 'wallet', 'piggy', 'phone', 'dots'];
const bookIconKeys = ['book', 'home', 'plane', 'brief', 'baby', 'car', 'gift', 'piggy', 'edu', 'paw'];
const accountIconKeys = ['wallet', 'cash', 'card', 'bank', 'piggy', 'coins', 'trend', 'phone', 'home', 'car'];
