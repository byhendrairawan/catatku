/// Hitungan dan pencatatan arisan.
library;

import 'dart:math';

import 'package:uuid/uuid.dart';

import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart' show advance;

/// Tanggal kocokan putaran ke-[round] (mulai 0).
DateTime arisanDate(Arisan a, int round) => round <= 0
    ? a.startDate
    : advance(a.startDate, a.frequency, every: a.every * round);

/// Anggota yang belum pernah dapat (indeks di [Arisan.members]).
List<int> arisanPool(Arisan a) => [
  for (var i = 0; i < a.members.length; i++)
    if (!a.winners.contains(i)) i,
];

/// Mengocok satu pemenang dari yang belum dapat. Null bila sudah habis.
int? drawArisan(Arisan a, [Random? random]) {
  final pool = arisanPool(a);
  if (pool.isEmpty) return null;
  return pool[(random ?? Random.secure()).nextInt(pool.length)];
}

/// Id tetap per putaran: menandai dua kali, atau dari dua perangkat,
/// tetap menghasilkan satu catatan.
String arisanPayId(String id, int round) =>
    const Uuid().v5(Namespace.url.value, 'catatku:arisan:$id:$round');
String arisanWinId(String id) =>
    const Uuid().v5(Namespace.url.value, 'catatku:arisan:$id:dapat');

bool _live(Repository r, String id) {
  final t = r.byId(tTxns, id);
  return t != null && !t.deleted;
}

/// Putaran yang iurannya sudah dicatat.
Set<int> arisanPaid(Repository r, Arisan a) => {
  for (var i = 0; i < a.members.length; i++)
    if (_live(r, arisanPayId(a.id, i))) i,
};
bool arisanCashed(Repository r, Arisan a) => _live(r, arisanWinId(a.id));

/// Putaran arisan berikutnya yang iurannya belum dicatat.
typedef ArisanDue = ({Arisan arisan, int round, DateTime date});

/// Satu per arisan, urut tanggal. Putaran yang sudah lewat tidak ikut.
List<ArisanDue> arisanDues(Repository r, DateTime now) {
  final today = dayOf(now);
  final out = <ArisanDue>[];
  for (final a in r.arisans) {
    final paid = arisanPaid(r, a);
    for (var i = 0; i < a.members.length; i++) {
      final d = dayOf(arisanDate(a, i));
      if (d.isBefore(today)) continue;
      if (!paid.contains(i)) out.add((arisan: a, round: i, date: d));
      break;
    }
  }
  return out..sort((a, b) => a.date.compareTo(b.date));
}

/// Semua iuran yang belum dicatat dari [from] sampai [until].
Iterable<ArisanDue> arisanUnpaid(
  Repository r,
  DateTime from,
  DateTime until,
) sync* {
  for (final a in r.arisans) {
    final paid = arisanPaid(r, a);
    for (var i = 0; i < a.members.length; i++) {
      final d = dayOf(arisanDate(a, i));
      if (d.isAfter(until)) break;
      if (d.isBefore(dayOf(from)) || paid.contains(i)) continue;
      yield (arisan: a, round: i, date: d);
    }
  }
}

/// Mencatat iuran putaran [round] sebagai pengeluaran.
Future<void> payArisan(
  Repository r,
  Arisan a,
  int round,
  String accountId, {
  DateTime? at,
}) => r.upsert(
  Txn(
    id: arisanPayId(a.id, round),
    bookId: r.defaultBookId,
    kind: TxKind.expense,
    amount: a.amount,
    categoryId:
        (r.byPath(TxKind.expense, 'Sosial/Arisan') ??
                r.fallbackCategory(TxKind.expense))
            ?.id,
    accountId: accountId,
    occurredAt: at ?? DateTime.now(),
    memo: 'Arisan ${a.name} putaran ${round + 1}',
  ),
);

/// Mencatat uang arisan yang diterima sebagai pemasukan.
Future<void> cashArisan(
  Repository r,
  Arisan a,
  String accountId, {
  DateTime? at,
}) => r.upsert(
  Txn(
    id: arisanWinId(a.id),
    bookId: r.defaultBookId,
    kind: TxKind.income,
    amount: a.pot,
    categoryId:
        (r.byPath(TxKind.income, 'Dapat arisan') ??
                r.fallbackCategory(TxKind.income))
            ?.id,
    accountId: accountId,
    occurredAt: at ?? DateTime.now(),
    memo: 'Dapat arisan ${a.name}',
  ),
);

/// Teks untuk dikirim ke grup.
String arisanText(
  Arisan a,
  String Function(int) money,
  String Function(DateTime) date,
) => [
  'Arisan ${a.name}',
  'Iuran ${money(a.amount)}, dapat ${money(a.pot)}',
  '',
  for (var i = 0; i < a.members.length; i++)
    '${i + 1}. ${date(arisanDate(a, i))}: ${i < a.winners.length ? a.members[a.winners[i]] : 'belum dikocok'}',
].join('\n');
