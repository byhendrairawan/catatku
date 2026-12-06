/// Jenis akun dan pilihan cepat bank/e-wallet populer di Indonesia.
/// Hanya nama dan warna; tidak memakai logo merek.
library;

class AccountKind {
  const AccountKind(this.key, this.label, this.icon, {this.liability = false});
  final String key, label, icon;
  final bool liability;
}

const accountKinds = [
  AccountKind('cash', 'Tunai', 'cash'),
  AccountKind('bank', 'Bank', 'bank'),
  AccountKind('ewallet', 'E-wallet', 'ewallet'),
  AccountKind('investment', 'Investasi', 'invest'),
  AccountKind('credit', 'Kartu kredit', 'credit', liability: true),
  AccountKind('paylater', 'Paylater', 'paylater', liability: true),
  AccountKind('other', 'Lainnya', 'wallet'),
];

AccountKind kindOf(String key) => accountKinds.firstWhere(
  (k) => k.key == key,
  orElse: () => accountKinds.last,
);

/// (nama, jenis, warna)
const accountPresets = <(String, String, int)>[
  ('BCA', 'bank', 0xFF0060AF),
  ('BRI', 'bank', 0xFF00529C),
  ('Mandiri', 'bank', 0xFF003D79),
  ('BNI', 'bank', 0xFFF15A23),
  ('BSI', 'bank', 0xFF00A39D),
  ('CIMB Niaga', 'bank', 0xFF7E1416),
  ('Bank Jago', 'bank', 0xFFF5A623),
  ('SeaBank', 'bank', 0xFFEE4D2D),
  ('blu', 'bank', 0xFF1BA9E1),
  ('Permata', 'bank', 0xFF00984A),
  ('GoPay', 'ewallet', 0xFF00AED6),
  ('OVO', 'ewallet', 0xFF4C3494),
  ('DANA', 'ewallet', 0xFF118EEA),
  ('ShopeePay', 'ewallet', 0xFFEE4D2D),
  ('LinkAja', 'ewallet', 0xFFE82529),
  ('Kartu kredit', 'credit', 0xFF343A40),
  ('GoPayLater', 'paylater', 0xFF00AED6),
  ('SPayLater', 'paylater', 0xFFEE4D2D),
  ('Kredivo', 'paylater', 0xFFF26522),
  ('Akulaku', 'paylater', 0xFFE4002B),
  ('Emas', 'investment', 0xFFC99A06),
  ('Reksa dana', 'investment', 0xFF0CA678),
  ('Saham', 'investment', 0xFF1C7ED6),
  ('Deposito', 'investment', 0xFF7048E8),
];

/// Mata uang asing yang sering dipakai, dengan simbol.
const currencies = <String, String>{
  'USD': r'$',
  'SGD': r'S$',
  'MYR': 'RM',
  'EUR': '€',
  'JPY': '¥',
  'SAR': 'SR',
  'AUD': r'A$',
  'THB': '฿',
  'KRW': '₩',
  'CNY': '¥',
  'GBP': '£',
};
