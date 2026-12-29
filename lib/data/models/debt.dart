import 'entity.dart';
import 'goal.dart';

enum DebtKind { owe, lend }

// owe = saya berutang, lend = orang lain berutang ke saya

/// Utang & piutang ke orang lain, dicicil sampai lunas.
class Debt extends Entity {
  Debt({
    required super.id,
    required this.person,
    this.kind = DebtKind.owe,
    required this.amount,
    this.paid = 0,
    this.due,
    this.memo = '',
    DateTime? startDate,
    List<GoalDeposit>? payments,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : startDate = startDate ?? DateTime.now(),
       payments = payments ?? [];
  String person;
  DebtKind kind;
  int amount;
  int paid;
  DateTime? due;
  String memo;
  DateTime startDate;
  List<GoalDeposit> payments;

  int get remaining => (amount - paid).clamp(0, amount);

  /// Cicilan bertenor (kredit motor, HP, KPR): jumlah bulan, nominal per bulan,
  /// tanggal bayar, dan barang yang dikredit. Disimpan di [extra].
  int get tenor => (extra['tenor'] as num?)?.toInt() ?? 0;
  set tenor(int v) => v <= 0 ? extra.remove('tenor') : extra['tenor'] = v;
  int get installment => (extra['installment'] as num?)?.toInt() ?? 0;
  set installment(int v) =>
      v <= 0 ? extra.remove('installment') : extra['installment'] = v;
  int get payDay => (extra['pay_day'] as num?)?.toInt() ?? startDate.day;
  set payDay(int v) => extra['pay_day'] = v.clamp(1, 31);
  bool get isInstallment => tenor > 0 && installment > 0;

  /// Jenis liabilitas (KPR, pinjaman bank, dan lainnya), lihat loanKinds di
  /// domain/asset.dart. Kosong = belum dipilih.
  String get loanKind => extra['loan_kind'] as String? ?? '';
  set loanKind(String v) =>
      v.isEmpty ? extra.remove('loan_kind') : extra['loan_kind'] = v;

  /// Pokok pinjaman cicilan, tanpa bunga. 0 = belum diisi.
  int get principal => (extra['principal'] as num?)?.toInt() ?? 0;
  set principal(int v) =>
      v <= 0 ? extra.remove('principal') : extra['principal'] = v;

  /// Berapa kali cicilan sudah dibayar.
  int get paidCount =>
      isInstallment ? (paid / installment).floor().clamp(0, tenor) : 0;
  bool get settled => paid >= amount && amount > 0;

  static const _k = [
    'person',
    'kind',
    'amount',
    'paid',
    'due',
    'memo',
    'start_date',
    'payments',
  ];
  @override
  Json fields() => {
    'person': person,
    'kind': kind.name,
    'amount': amount,
    'paid': paid,
    'due': due == null ? null : ymd(due!),
    'memo': memo,
    'start_date': ymd(startDate),
    'payments': payments.map((d) => d.toJson()).toList(),
  };
  factory Debt.fromJson(Json j) => Debt(
    id: j['id'],
    person: j['person'] ?? '',
    kind: DebtKind.values.byName(j['kind'] ?? 'owe'),
    amount: (j['amount'] as num?)?.toInt() ?? 0,
    paid: (j['paid'] as num?)?.toInt() ?? 0,
    due: j['due'] == null ? null : parseYmd(j['due']),
    memo: j['memo'] ?? '',
    startDate: j['start_date'] == null ? null : parseYmd(j['start_date']),
    payments: ((j['payments'] as List?) ?? [])
        .map((e) => GoalDeposit.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}
