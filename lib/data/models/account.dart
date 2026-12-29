import 'entity.dart';

enum AccountType { asset, liability }

enum Cycle { day, week, month, year, custom }

class Account extends Entity {
  Account({
    required super.id,
    required this.name,
    this.icon = 'wallet',
    this.color = 0xFFBFE1F6,
    this.type = AccountType.asset,
    this.initialBalance = 0,
    this.currency = 'IDR',
    this.sort = 0,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  });
  String name;
  String icon;
  int color;
  AccountType type;

  /// Untuk liabilitas, saldo awal bernilai negatif (utang).
  int initialBalance;
  String currency;
  int sort;

  /// Jenis akun: cash, bank, ewallet, emoney, credit, paylater, investment, other.
  String get kind =>
      extra['kind'] as String? ??
      (type == AccountType.liability ? 'credit' : 'cash');
  set kind(String v) => extra['kind'] = v;

  /// Limit kartu kredit/paylater (0 = tidak diatur).
  int get creditLimit => (extra['credit_limit'] as num?)?.toInt() ?? 0;
  set creditLimit(int v) => extra['credit_limit'] = v;

  /// Tanggal cetak tagihan dan jatuh tempo (1..31, 0 = tidak diatur).
  int get statementDay => (extra['statement_day'] as num?)?.toInt() ?? 0;
  set statementDay(int v) => extra['statement_day'] = v;
  int get dueDay => (extra['due_day'] as num?)?.toInt() ?? 0;
  set dueDay(int v) => extra['due_day'] = v;

  /// Nomor rekening, akun e-wallet, atau kartu e-money, tanpa spasi. Kosong =
  /// belum diisi. Disimpan sebagai "Nomor akun" di SPT, supaya cukup diisi
  /// sekali.
  String get number => cleanNumber(taxInfo[_numberKey] ?? '');
  set number(String v) => taxInfo = {...taxInfo, _numberKey: cleanNumber(v)};
  static const _numberKey = 'Nomor akun';

  /// Nomor yang disamarkan, cukup untuk mengenali kartunya: "•••• 7890".
  /// Nomor pendek ditampilkan utuh.
  String get maskedNumber {
    final n = number;
    return n.length <= 4 ? n : '•••• ${n.substring(n.length - 4)}';
  }

  /// Pembagian saldo dompet ini ke kantong (lihat domain/pocket.dart).
  List<Pocket> get pockets => [
    for (final p in (extra['kantong'] as List?) ?? const [])
      if (p is Map) Pocket.fromJson(p),
  ];
  set pockets(List<Pocket> v) => v.isEmpty
      ? extra.remove('kantong')
      : extra['kantong'] = [for (final p in v) p.toJson()];

  /// Biaya beli dan jual di aplikasi investasi ini, dalam persen dari nilai
  /// transaksi (0 = isi sendiri tiap kali).
  double get buyFee => (extra['buy_fee'] as num?)?.toDouble() ?? 0;
  set buyFee(double v) =>
      v <= 0 ? extra.remove('buy_fee') : extra['buy_fee'] = v;
  double get sellFee => (extra['sell_fee'] as num?)?.toDouble() ?? 0;
  set sellFee(double v) =>
      v <= 0 ? extra.remove('sell_fee') : extra['sell_fee'] = v;

  /// Dompet utama: dipilih lebih dulu saat mencatat.
  bool get main => extra['main'] == true;
  set main(bool v) => v ? extra['main'] = true : extra.remove('main');

  static const _k = [
    'name',
    'icon',
    'color',
    'type',
    'initial_balance',
    'currency',
    'sort',
  ];
  @override
  Json fields() => {
    'name': name,
    'icon': icon,
    'color': colorToHex(color),
    'type': type.name,
    'initial_balance': initialBalance,
    'currency': currency,
    'sort': sort,
  };
  factory Account.fromJson(Json j) => Account(
    id: j['id'],
    name: j['name'] ?? '',
    icon: j['icon'] ?? 'wallet',
    color: hexToColor(j['color']),
    type: AccountType.values.byName(j['type'] ?? 'asset'),
    initialBalance: (j['initial_balance'] as num?)?.toInt() ?? 0,
    currency: j['currency'] ?? 'IDR',
    sort: j['sort'] ?? 0,
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}

/// Satu kantong di dalam dompet.
class Pocket {
  const Pocket({
    required this.id,
    required this.name,
    this.icon = 'piggy',
    this.amount = 0,
    this.target = 0,
  });
  final String id, name, icon;

  /// Uang yang dipindahkan ke sini, di luar yang dicatat lewat transaksi.
  final int amount;

  /// Jumlah yang ingin dicapai; 0 = tanpa target.
  final int target;

  Pocket withAmount(int v) =>
      Pocket(id: id, name: name, icon: icon, amount: v, target: target);

  Json toJson() => {
    'id': id,
    'name': name,
    'icon': icon,
    'amount': amount,
    if (target > 0) 'target': target,
  };
  factory Pocket.fromJson(Map j) => Pocket(
    id: '${j['id']}',
    name: '${j['name'] ?? ''}',
    icon: j['icon'] as String? ?? 'piggy',
    amount: (j['amount'] as num?)?.toInt() ?? 0,
    target: (j['target'] as num?)?.toInt() ?? 0,
  );
}
