/// Gaji yang dibayar bertahap. Yang sudah masuk selalu dihitung dari pemasukan
/// yang tertaut, bukan disimpan, jadi tidak pernah berbeda dari Riwayat.
library;

import 'package:uuid/uuid.dart';

import '../data/models.dart';
import '../data/repository.dart';
import 'forecast.dart' show ForecastEvent;

/// Satu cicilan rencana dan berapa yang sudah menutupinya.
class SalaryStep {
  const SalaryStep(this.n, this.amount, this.date, this.paid);

  /// Urutan, mulai dari 1.
  final int n;
  final int amount;
  final DateTime? date;
  final int paid;
  int get left => amount - paid;
  bool get done => left <= 0;
}

/// Keadaan satu [Salary]: yang sudah dibayar, sisanya, dan rencananya.
class SalaryState {
  const SalaryState(this.salary, this.paid, this.steps);
  final Salary salary;

  /// Uang yang sudah masuk. Bisa melebihi gajinya bila dibayar lebih.
  final int paid;
  final List<SalaryStep> steps;

  int get left => paid >= salary.amount ? 0 : salary.amount - paid;
  int get over => paid > salary.amount ? paid - salary.amount : 0;
  bool get done => left == 0;
  double get ratio =>
      salary.amount <= 0 ? 0 : (paid / salary.amount).clamp(0.0, 1.0);

  /// Persen untuk ditampilkan: 100 hanya bila benar-benar lunas.
  int get percent => done ? 100 : (ratio * 100).floor();

  /// Cicilan berikutnya yang belum lunas.
  SalaryStep? get next => done ? null : steps.where((s) => !s.done).firstOrNull;

  /// Sisa yang tidak masuk rencana cicilan mana pun.
  int get unplanned {
    final open = steps.fold<int>(0, (a, s) => a + (s.done ? 0 : s.left));
    return left > open ? left - open : 0;
  }
}

/// Uang masuk menutup cicilan dari yang paling awal, jadi pembayaran yang
/// tidak pas dengan rencananya tetap terhitung benar.
SalaryState salaryState(Salary s, Iterable<Txn> payments) {
  final paid = payments.fold<int>(0, (a, t) => a + t.amount);
  var rest = paid;
  final steps = <SalaryStep>[];
  for (final (i, p) in s.parts.indexed) {
    final use = rest < p.amount ? rest : p.amount;
    rest -= use;
    steps.add(SalaryStep(i + 1, p.amount, p.date, use));
  }
  return SalaryState(s, paid, steps);
}

SalaryState salaryStateOf(Repository r, Salary s) =>
    salaryState(s, r.salaryPayments(s.id));

/// Gaji yang sebagiannya dibayar oleh [t], bila masih ada.
Salary? salaryOf(Repository r, Txn t) {
  if (t.kind != TxKind.income || t.salaryId == null) return null;
  final s = r.byId(tSalaries, t.salaryId!);
  return s is Salary && !s.deleted ? s : null;
}

/// Jumlah semua cicilan rencana.
int plannedSum(Iterable<SalaryPart> parts) =>
    parts.fold(0, (a, p) => a + p.amount);

/// Bila semua cicilan bertanggal, diurutkan menurut tanggalnya.
List<SalaryPart> sortParts(List<SalaryPart> parts) {
  if (parts.any((p) => p.date == null)) return [...parts];
  // Yang tanggalnya sama tetap pada urutan aslinya.
  final list = parts.indexed.toList()
    ..sort((a, b) {
      final c = a.$2.date!.compareTo(b.$2.date!);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  return [for (final (_, p) in list) p];
}

/// Cicilan gaji bertanggal yang belum masuk.
typedef SalaryDue = ({Salary salary, SalaryStep step, DateTime date});

/// Cicilan yang belum masuk sampai [until], termasuk yang sudah lewat tanggal.
List<SalaryDue> salaryDue(Repository r, DateTime until) => [
  for (final s in r.salaries)
    for (final x in salaryStateOf(r, s).steps)
      if (!x.done && x.date != null && !dayOf(x.date!).isAfter(dayOf(until)))
        (salary: s, step: x, date: dayOf(x.date!)),
]..sort((a, b) => a.date.compareTo(b.date));

/// Uang gaji yang akan datang untuk perkiraan saldo. Yang sudah lewat tanggal
/// tidak dihitung, karena belum jelas kapan dibayar.
List<ForecastEvent> salaryEvents(Repository r, DateTime now, DateTime until) {
  final today = dayOf(now);
  return [
    for (final d in salaryDue(r, until))
      if (!d.date.isBefore(today))
        ForecastEvent(
          // Yang dijanjikan hari ini dianggap masuk besok.
          d.date.isAfter(today)
              ? d.date
              : DateTime(today.year, today.month, today.day + 1),
          '${d.salary.name} (cicilan ke-${d.step.n})',
          d.step.left,
        ),
  ];
}

/// Id tetap, supaya mencatat pembayaran yang sama dari dua perangkat tetap
/// menghasilkan satu catatan.
String _payId(String salaryId, int amount, int n) =>
    const Uuid().v5(Namespace.url.value, 'catatku:gaji:$salaryId:$amount:$n');

/// Mencatat uang gaji sebesar [amount] sebagai pemasukan.
Future<Txn> receiveSalary(
  Repository r,
  Salary s,
  int amount, {
  String? accountId,
  DateTime? at,
}) async {
  if (amount <= 0) throw ArgumentError.value(amount, 'amount');
  final had = r.salaryPayments(s.id);
  var n = 0;
  // Id yang pernah dihapus boleh dipakai lagi, kecuali yang sudah dihapus
  // permanen: penandanya harus tetap ada untuk perangkat lain.
  bool taken(Txn? x) => x != null && (!x.deleted || x.purged);
  while (taken(r.txn(_payId(s.id, amount, n)))) {
    n++;
  }
  final prev = had.firstOrNull;
  final book = prev == null || r.book(prev.bookId)?.deleted != false
      ? r.defaultBookId
      : prev.bookId;
  final t = Txn(
    id: _payId(s.id, amount, n),
    bookId: book,
    kind: TxKind.income,
    amount: amount,
    categoryId:
        (r.liveCategory(prev?.categoryId) ??
                r.byPath(TxKind.income, 'Gaji') ??
                r.fallbackCategory(TxKind.income))
            ?.id,
    accountId: accountId,
    occurredAt: at ?? DateTime.now(),
    memo: '${s.name} (cicilan ke-${had.length + 1})',
  )..salaryId = s.id;
  await r.upsert(t);
  return t;
}

/// Pemasukan biasa dua bulan terakhir yang mungkin cicilan gaji [s], yaitu
/// yang belum tertaut ke mana pun dan tidak melebihi sisanya.
List<Txn> salaryCandidates(Repository r, Salary s, DateTime now) {
  final from = DateTime(now.year, now.month - 2, now.day);
  final left = salaryStateOf(r, s).left;
  return [
    for (final t in r.allTxns)
      if (t.kind == TxKind.income &&
          t.salaryId == null &&
          t.reimburseOf == null &&
          t.invoiceId == null &&
          t.investId == null &&
          t.loanOf == null &&
          t.extra['debt_id'] == null &&
          t.amount <= left &&
          t.occurredAt.isAfter(from))
        t,
  ];
}

/// Menghapus gaji [s]. Uang yang sudah masuk tetap tercatat sebagai pemasukan.
Future<void> removeSalary(Repository r, Salary s) => r.upsertAll([
  for (final t in r.salaryPayments(s.id)) t..salaryId = null,
  r.live(s)..deleted = true,
]);

const _months = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', //
  'Agustus', 'September', 'Oktober', 'November', 'Desember',
];

/// Nama bawaan untuk gaji bulan [d]: "Gaji Desember 2026".
String salaryName(DateTime d) => 'Gaji ${_months[d.month - 1]} ${d.year}';

/// [d] sebulan kemudian. Tanggal 31 menjadi hari terakhir bulan berikutnya.
DateTime _nextMonth(DateTime d) {
  final last = DateTime(d.year, d.month + 2, 0).day;
  return DateTime(d.year, d.month + 1, d.day < last ? d.day : last);
}

/// Salinan [s] untuk bulan berikutnya, belum disimpan.
Salary nextSalary(Salary s, {DateTime? now}) {
  final hit = RegExp(
    // Kata utuh: "Mei" di "Gaji Meilani" bukan nama bulan.
    '\\b(${_months.join('|')})\\b( \\d{4})?',
    caseSensitive: false,
  ).firstMatch(s.name);
  var name = s.name;
  if (hit != null) {
    final i = _months.indexWhere(
      (m) => m.toLowerCase() == hit[1]!.toLowerCase(),
    );
    final year = int.tryParse((hit[2] ?? '').trim());
    final to =
        _months[(i + 1) % 12] +
        (year == null ? '' : ' ${i == 11 ? year + 1 : year}');
    name = s.name.replaceRange(hit.start, hit.end, to);
  }
  return Salary(
    id: newId(),
    name: name,
    payer: s.payer,
    amount: s.amount,
    parts: [
      for (final p in s.parts)
        SalaryPart(p.amount, date: p.date == null ? null : _nextMonth(p.date!)),
    ],
    createdAt: now,
  );
}
