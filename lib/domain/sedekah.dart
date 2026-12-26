/// Hitung sedekah dari pemasukan: berapa yang ingin disisihkan menurut persen
/// pilihan sendiri, dan berapa yang sudah diberikan bulan ini.
///
/// Sedekah sukarela dan tidak punya persen wajib, jadi terpisah dari zakat
/// (lihat extras.dart) yang punya nisab dan kadar tetap.
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart';

/// Persen yang ditawarkan, dalam per sepuluh ribu (250 = 2,5%).
const sedekahRates = [250, 500, 1000];

/// Sedekah dari [income] dengan [rate] per sepuluh ribu.
int sedekahOf(int income, int rate) =>
    income <= 0 || rate <= 0 ? 0 : (income * rate / 10000).round();

final _give = RegExp(r'sedekah|sedeqah|shadaqah|infa[kq]|wakaf');

/// Apakah pengeluaran ini sedekah: kategorinya atau catatannya menyebut
/// sedekah, infak, atau wakaf. Zakat tidak ikut, walau dicatat di kategori
/// utama "Zakat & sedekah".
bool isSedekah(Repository r, Txn t) {
  if (t.kind != TxKind.expense || !t.personal) return false;
  final memo = t.memo.toLowerCase();
  if (memo.contains('zakat')) return false;
  final cat = r.category(t.categoryId)?.name.toLowerCase() ?? '';
  if (_give.hasMatch(cat)) return true;
  return !cat.contains('zakat') && _give.hasMatch(memo);
}

/// Pemasukan dan sedekah pribadi pada bulan keuangan yang memuat [now].
({int income, int given}) sedekahMonth(Repository r, DateTime now) {
  final x = periodRange(
    PeriodType.month,
    0,
    now,
    monthStart: r.settings.monthStart,
  );
  final biz = {for (final b in r.books.where((b) => b.business)) b.id};
  var income = 0, given = 0;
  for (final t in r.allBetween(x.start, x.end)) {
    if (!t.personal || biz.contains(t.bookId)) continue;
    if (t.kind == TxKind.income) income += t.amount;
    if (isSedekah(r, t)) given += t.amount;
  }
  return (income: income, given: given);
}
