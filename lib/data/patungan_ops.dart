import '../domain/patungan.dart';
import 'models.dart';
import 'repository.dart';

/// Mencatat patungan yang ditalangi dari [accountId]: bagian sendiri jadi
/// pengeluaran biasa, bagian tiap teman jadi reimburse yang menunggu diganti.
/// Saldo dompet turun sebesar seluruh tagihan, statistik hanya menghitung
/// bagian sendiri.
Future<List<Txn>> savePatungan(
  Repository r,
  Patungan p, {
  required String title,
  required String? accountId,
  required String? categoryId,
  DateTime? at,
}) async {
  final when = at ?? DateTime.now();
  final what = title.trim().isEmpty ? 'Patungan' : title.trim();
  final s = p.shares;
  final out = [
    for (final (i, name) in p.people.indexed)
      if (s[i] > 0)
        Txn(
          id: newId(),
          bookId: r.defaultBookId,
          kind: TxKind.expense,
          amount: s[i],
          categoryId: categoryId,
          accountId: accountId,
          occurredAt: when,
          memo: i == 0 ? what : '$what: bagian $name',
          reimburse: i == 0 ? 0 : 1,
        )..reimburseFrom = i == 0 ? null : name,
  ];
  await r.upsertAll(out);
  return out;
}
