/// Jenis akun dan pilihan cepat bank/e-wallet populer di Indonesia.
/// Nama dan warna; logo (bila ada) dipetakan lewat [bankMarks].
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
  AccountKind('emoney', 'E-money', 'card'),
  AccountKind('investment', 'Investasi', 'invest'),
  AccountKind('credit', 'Kartu kredit', 'credit', liability: true),
  AccountKind('paylater', 'Paylater', 'paylater', liability: true),
  AccountKind('other', 'Lainnya', 'wallet'),
];

AccountKind kindOf(String key) => accountKinds.firstWhere(
  (k) => k.key == key,
  orElse: () => accountKinds.last,
);

/// Saldo di aplikasi (e-wallet) atau di kartu tempel (e-money). Keduanya diisi
/// dari dompet lain, jadi isi saldonya transfer, bukan belanja.
bool isPrepaid(String kind) => kind == 'ewallet' || kind == 'emoney';

/// Nama kolom nomor untuk jenis dompet [kind], null bila jenis itu tidak punya
/// nomor. Kartu kredit cukup empat angka terakhir: nomor lengkapnya bisa
/// dipakai orang lain untuk belanja.
({String label, String hint, int max})? numberFieldOf(String kind) =>
    switch (kind) {
      'bank' => (label: 'Nomor rekening', hint: 'Contoh: 1234567890', max: 30),
      'ewallet' => (
        label: 'Nomor akun e-wallet',
        hint: 'Biasanya nomor HP, contoh: 0812xxxx',
        max: 30,
      ),
      'emoney' => (
        label: 'Nomor kartu e-money',
        hint: '16 angka di kartunya',
        max: 30,
      ),
      'investment' => (label: 'Nomor akun', hint: 'Contoh: nomor SID', max: 30),
      'credit' => (
        label: '4 angka terakhir kartu',
        hint: 'Contoh: 7890',
        max: 4,
      ),
      'other' => (label: 'Nomor akun', hint: 'Boleh kosong', max: 30),
      _ => null,
    };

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
  ('Superbank', 'bank', 0xFF0B3A33),
  ('BTN', 'bank', 0xFF0057B8),
  ('Jenius', 'bank', 0xFF00A1E0),
  ('Allo Bank', 'bank', 0xFFE8A400),
  ('Bank Neo', 'bank', 0xFFF7B500),
  ('OCBC', 'bank', 0xFFD71920),
  ('Danamon', 'bank', 0xFFF39200),
  ('Maybank', 'bank', 0xFFC99700),
  ('GoPay', 'ewallet', 0xFF00AED6),
  ('OVO', 'ewallet', 0xFF4C3494),
  ('DANA', 'ewallet', 0xFF118EEA),
  ('ShopeePay', 'ewallet', 0xFFEE4D2D),
  ('LinkAja', 'ewallet', 0xFFE82529),
  ('Flip', 'ewallet', 0xFFFD6542),
  ('Mandiri e-money', 'emoney', 0xFF2B2E83),
  ('Flazz', 'emoney', 0xFF0066B3),
  ('Brizzi', 'emoney', 0xFF24408E),
  ('TapCash', 'emoney', 0xFFE8681C),
  ('JakCard', 'emoney', 0xFF3A3A3F),
  ('Kartu Multi Trip', 'emoney', 0xFFE31E24),
  ('Kartu kredit', 'credit', 0xFF343A40),
  ('GoPayLater', 'paylater', 0xFF00AED6),
  ('SPayLater', 'paylater', 0xFFEE4D2D),
  ('Kredivo', 'paylater', 0xFFF26522),
  ('Akulaku', 'paylater', 0xFFE4002B),
  ('Ajaib', 'investment', 0xFF1F6FEB),
  ('Stockbit', 'investment', 0xFF00A66C),
  ('Bibit', 'investment', 0xFF2BA84A),
  ('Bareksa', 'investment', 0xFF5B8C1F),
  ('IPOT', 'investment', 0xFFD9480F),
  ('Pluang', 'investment', 0xFF3B5BDB),
  ('Pintu', 'investment', 0xFF0B7AC7),
  ('Indodax', 'investment', 0xFF1864AB),
  ('Tokocrypto', 'investment', 0xFF0F8B8D),
  ('Pegadaian', 'investment', 0xFF2B8A3E),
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

/// Lencana bank/e-wallet: singkatan teks (cadangan) dan berkas logo di
/// assets/banks/ bila ada. Logo milik pemegang merek masing-masing; koleksi
/// dari paket idn-finlogos (CC BY-NC 4.0), hanya untuk pemakaian pribadi
/// non-komersial. Lihat docs/logo-bank.md.
class BankMark {
  const BankMark(this.key, this.text, {this.logo, this.aliases = const []});

  /// Nama preset di [accountPresets] (sumber warna khas).
  final String key;

  /// Singkatan untuk lencana teks bila logo tidak ada.
  final String text;

  /// Nama berkas di assets/banks/ tanpa ekstensi.
  final String? logo;

  /// Ejaan lain yang sering diketik, mis. "Sea Bank", "Mandiri Livin".
  final List<String> aliases;

  String? get asset => logo == null ? null : 'assets/banks/$logo.webp';

  int get color =>
      accountPresets.firstWhere((p) => p.$1 == key, orElse: () => _fallback).$3;
  static const _fallback = ('', '', 0xFF495057);
}

const bankMarks = <BankMark>[
  BankMark('BCA', 'BCA', logo: 'bca', aliases: ['bank bca', 'm-bca', 'mbca']),
  BankMark('BRI', 'BRI', logo: 'bri', aliases: ['bank bri', 'brimo']),
  BankMark('Mandiri', 'mdr', logo: 'mandiri', aliases: ['livin']),
  BankMark('BNI', 'BNI', logo: 'bni', aliases: ['wondr']),
  BankMark('BSI', 'BSI', logo: 'bsi', aliases: ['bank syariah indonesia']),
  BankMark('CIMB Niaga', 'CIMB', logo: 'cimb', aliases: ['cimb', 'octo']),
  BankMark('Bank Jago', 'Jago', logo: 'jago', aliases: ['jago']),
  BankMark('SeaBank', 'Sea', logo: 'seabank', aliases: ['sea bank']),
  BankMark('Superbank', 'SPB', logo: 'superbank', aliases: ['super bank']),
  BankMark('blu', 'blu', logo: 'blu', aliases: ['blu bca', 'blubca']),
  BankMark('Permata', 'PMT', logo: 'permata', aliases: ['permata bank']),
  BankMark('BTN', 'BTN', logo: 'btn', aliases: ['bank btn']),
  BankMark('Jenius', 'JNS', logo: 'jenius'),
  BankMark('Allo Bank', 'Allo', logo: 'allo', aliases: ['allo', 'allobank']),
  BankMark('Bank Neo', 'Neo', logo: 'neo', aliases: ['neobank', 'neo bank']),
  BankMark('OCBC', 'OCBC', logo: 'ocbc', aliases: ['ocbc nisp']),
  BankMark('Danamon', 'DNM', logo: 'danamon', aliases: ['bank danamon']),
  BankMark('Maybank', 'MAY', logo: 'maybank'),
  BankMark('GoPay', 'Go', logo: 'gopay', aliases: ['go pay']),
  BankMark('OVO', 'OVO', logo: 'ovo'),
  BankMark('DANA', 'DANA', logo: 'dana'),
  BankMark('ShopeePay', 'SPay', logo: 'shopeepay', aliases: ['shopee pay']),
  BankMark('LinkAja', 'LA', logo: 'linkaja', aliases: ['link aja']),
  BankMark('Flip', 'Flip', logo: 'flip'),
  BankMark(
    'Mandiri e-money',
    'eM',
    logo: 'emoney',
    aliases: ['mandiri emoney', 'e-money mandiri', 'emoney mandiri'],
  ),
  BankMark(
    'Flazz',
    'Flazz',
    logo: 'flazz',
    aliases: ['flazz bca', 'bca flazz', 'bank bca flazz'],
  ),
  BankMark(
    'Brizzi',
    'BRZ',
    logo: 'brizzi',
    aliases: ['brizzi bri', 'bri brizzi', 'bank bri brizzi'],
  ),
  BankMark(
    'TapCash',
    'Tap',
    logo: 'tapcash',
    aliases: ['tap cash', 'tapcash bni', 'bni tapcash'],
  ),
  BankMark('JakCard', 'Jak', logo: 'jakcard', aliases: ['jak card']),
  BankMark(
    'Kartu Multi Trip',
    'KMT',
    logo: 'kmt',
    aliases: ['kmt', 'multi trip', 'kartu multitrip'],
  ),
  BankMark('GoPayLater', 'GPL', logo: 'gopaylater', aliases: ['gopay later']),
  BankMark('SPayLater', 'SPL', aliases: ['shopee paylater', 'spaylater']),
  BankMark('Kredivo', 'KRD', logo: 'kredivo'),
  BankMark('Akulaku', 'AKL', logo: 'akulaku'),
];

String _norm(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

/// Bila nama akun cocok dengan bank/e-wallet populer, kembalikan
/// [BankMark]-nya. Ejaan terpanjang dicocokkan dulu supaya "GoPayLater"
/// tidak terbaca sebagai "GoPay". Cocok bila nama sama persis, atau ejaan
/// muncul sebagai kata utuh ("bca tabungan", "Rekening BRI"), atau sama
/// setelah spasi dibuang ("Sea Bank" = "SeaBank").
BankMark? bankMarkOf(String accountName) {
  final n = _norm(accountName);
  if (n.isEmpty) return null;
  final compact = n.replaceAll(' ', '');
  final spellings = <(String, BankMark)>[
    for (final m in bankMarks) ...[
      (_norm(m.key), m),
      for (final a in m.aliases) (_norm(a), m),
    ],
  ]..sort((a, b) => b.$1.length.compareTo(a.$1.length));
  final padded = ' $n ';
  for (final (s, m) in spellings) {
    if (padded.contains(' $s ')) return m;
    final sc = s.replaceAll(' ', '');
    if (compact == sc || compact.startsWith(sc) && sc.length >= 5) {
      // "seabanktabungan" tetap cocok; ejaan pendek ("bri") butuh kata utuh
      // supaya "Abcabc" atau "Brian" tidak ikut cocok.
      return m;
    }
  }
  return null;
}
