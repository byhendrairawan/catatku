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
import 'tax_recap.dart' show TaxKind, taxKindOf;
import 'zakat.dart' show zakatIncome;

/// Persen yang ditawarkan, dalam per sepuluh ribu (250 = 2,5%).
const sedekahRates = [250, 500, 1000];

/// Sedekah dari [income] dengan [rate] per sepuluh ribu.
int sedekahOf(int income, int rate) =>
    income <= 0 || rate <= 0 ? 0 : (income * rate / 10000).round();

final _give = RegExp(r'sedekah|sedeqah|shadaqah|infa[kq]|wakaf');

/// Nama kategori pemberian sukarela: juga santunan, donasi, dan kotak amal,
/// seperti subkategori "Santunan yatim & dhuafa" dan "Donasi kemanusiaan".
final _giveName = RegExp('${_give.pattern}|santunan|donasi|kotak amal');

String _name(Repository r, String? id) =>
    r.category(id)?.name.toLowerCase() ?? '';

/// Berapa dari pengeluaran ini yang sedekah: kategorinya atau catatannya
/// menyebut sedekah, infak, atau wakaf. Zakat tidak ikut, walau dicatat di
/// kategori utama "Zakat & sedekah". Transaksi yang dibagi ke beberapa
/// kategori dihitung per bagian.
int sedekahIn(Repository r, Txn t) {
  if (t.kind != TxKind.expense || !t.personal) return 0;
  final memo = t.memo.toLowerCase();
  final parts = t.parts;
  if (parts.length > 1) {
    final sum = parts
        .where((p) => _giveName.hasMatch(_name(r, p.$1)))
        .fold(0, (s, p) => s + p.$2);
    if (sum > 0) return sum;
    if (parts.any((p) => _name(r, p.$1).contains('zakat'))) return 0;
  }
  if (memo.contains('zakat')) return 0;
  final cat = _name(r, parts.first.$1);
  if (_giveName.hasMatch(cat)) return t.amount;
  return !cat.contains('zakat') && _give.hasMatch(memo) ? t.amount : 0;
}

/// Zakat selain zakat penghasilan: punya hitungan sendiri dan tidak
/// mengurangi penghasilan kena pajak.
final otherZakat = RegExp(
  r'fitrah|\bmaa?l\b|\bharta\b|\bemas\b|\bdagang|perniagaan|pertanian|'
  r'\bternak\b',
);

/// Berapa dari pengeluaran ini yang zakat penghasilan. Zakat fitrah dan zakat
/// harta punya hitungan sendiri, jadi tidak mengurangi yang wajib di sini.
int incomeZakatIn(Repository r, Txn t) {
  if (t.kind != TxKind.expense || !t.personal) return 0;
  final memo = t.memo.toLowerCase();
  final parts = t.parts;
  bool zakat(String cat) => cat.contains('zakat') && !_giveName.hasMatch(cat);
  if (parts.length > 1) {
    if (otherZakat.hasMatch(memo)) return 0;
    final sum = parts
        .where((p) {
          final cat = _name(r, p.$1);
          return zakat(cat) && !otherZakat.hasMatch(cat);
        })
        .fold(0, (s, p) => s + p.$2);
    if (sum > 0) return sum;
    // Semua bagiannya punya kategori lain: hanya catatan yang menyebut zakat.
    if (parts.any((p) => _giveName.hasMatch(_name(r, p.$1)))) return 0;
    return memo.contains('zakat') ? t.amount : 0;
  }
  final cat = _name(r, parts.first.$1);
  if (otherZakat.hasMatch('$cat $memo')) return 0;
  // Kategori utama "Zakat & sedekah" saja belum tentu zakat.
  return memo.contains('zakat') || zakat(cat) ? t.amount : 0;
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
    // Uang arisan, hasil jual barang, dan pengembalian dana bukan penghasilan.
    final earned =
        t.kind == TxKind.income && taxKindOf(r, t.categoryId) != TaxKind.none;
    if (earned) year += t.amount;
    final z = incomeZakatIn(r, t);
    paid += z;
    if (!x.contains(t.occurredAt)) continue;
    if (earned) income += t.amount;
    given += sedekahIn(r, t);
    zakat += z;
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
