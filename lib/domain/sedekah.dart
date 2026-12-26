/// Hitung sedekah dari pemasukan: berapa yang wajib, berapa yang ingin
/// disisihkan menurut persen pilihan sendiri, dan berapa yang sudah diberikan.
///
/// Yang wajib adalah zakat penghasilan: 2,5% bila mencapai nisab (Fatwa MUI
/// No. 3 Tahun 2003, nisab dari SK Ketua BAZNAS No. 15 Tahun 2026, lihat
/// extras.dart). Sedekah sendiri sukarela, tanpa nisab dan persen wajib.
library;

import '../data/models.dart';
import '../data/repository.dart';
import 'calc.dart';
import 'extras.dart' show zakatIncome;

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

final _otherZakat = RegExp(r'fitrah|\bmaa?l\b|harta|emas|dagang|perniagaan');

/// Apakah pengeluaran ini zakat penghasilan. Zakat fitrah dan zakat harta
/// punya hitungan sendiri, jadi tidak mengurangi yang wajib di sini.
bool isIncomeZakat(Repository r, Txn t) {
  if (t.kind != TxKind.expense || !t.personal) return false;
  final cat = r.category(t.categoryId)?.name.toLowerCase() ?? '';
  final memo = t.memo.toLowerCase();
  if (_otherZakat.hasMatch('$cat $memo')) return false;
  // Kategori utama "Zakat & sedekah" saja belum tentu zakat.
  return memo.contains('zakat') ||
      (cat.contains('zakat') && !_give.hasMatch(cat));
}

/// Catatan pribadi pada bulan keuangan yang memuat [now], serta pemasukan dan
/// zakat penghasilan 12 bulan sampai akhir bulan itu.
class SedekahMonth {
  const SedekahMonth({
    this.income = 0,
    this.given = 0,
    this.zakat = 0,
    this.yearIncome = 0,
    this.yearZakat = 0,
  });
  final int income, given, zakat, yearIncome, yearZakat;
}

SedekahMonth sedekahMonth(Repository r, DateTime now) {
  DateRange at(int i) =>
      periodRange(PeriodType.month, i, now, monthStart: r.settings.monthStart);
  final x = at(0);
  final biz = {for (final b in r.books.where((b) => b.business)) b.id};
  var income = 0, given = 0, zakat = 0, year = 0, paid = 0;
  for (final t in r.allBetween(at(-11).start, x.end)) {
    if (!t.personal || biz.contains(t.bookId)) continue;
    if (t.kind == TxKind.income) year += t.amount;
    final z = isIncomeZakat(r, t);
    if (z) paid += t.amount;
    if (!x.contains(t.occurredAt)) continue;
    if (t.kind == TxKind.income) income += t.amount;
    if (isSedekah(r, t)) given += t.amount;
    if (z) zakat += t.amount;
  }
  return SedekahMonth(
    income: income,
    given: given,
    zakat: zakat,
    yearIncome: year,
    yearZakat: paid,
  );
}

enum Duty {
  /// Sebulan sudah mencapai nisab: wajib zakat penghasilan.
  due,

  /// Sebulan belum, tetapi terkumpul setahun sudah mencapai nisab setahun dan
  /// belum pernah dizakati. Nominalnya perkiraan dari penghasilan kotor.
  yearly,

  /// Belum wajib.
  none,
}

/// Bagian yang wajib dari pemasukan sebulan [income] dengan [nisab] per bulan.
({Duty duty, int amount}) incomeDuty({
  required int income,
  required int nisab,
  int yearIncome = 0,
  int yearZakat = 0,
}) {
  final due = zakatIncome(income, nisab);
  if (due > 0) return (duty: Duty.due, amount: due);
  // Yang sudah berzakat pada bulan ramai dianggap memakai cara bulanan.
  final year = yearZakat > 0 ? 0 : zakatIncome(yearIncome, nisab * 12);
  return (duty: year > 0 ? Duty.yearly : Duty.none, amount: year);
}
