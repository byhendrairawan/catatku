import 'package:catatku/data/models.dart';
import 'package:catatku/domain/assistant.dart';
import 'package:catatku/domain/business.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/reminders.dart';
import 'package:catatku/ui/sheets/input_parts.dart' show ThousandsFormatter;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('asisten: "bulan kemarin" berarti bulan lalu, bukan kemarin', () {
    expect(periodOf('pengeluaran bulan kemarin').$1, PeriodType.month);
    expect(periodOf('pengeluaran bulan kemarin').$2, -1);
    expect(periodOf('belanja minggu kemarin').$1, PeriodType.week);
    expect(periodOf('belanja minggu kemarin').$2, -1);
    expect(periodOf('pemasukan tahun kemarin').$1, PeriodType.year);
    expect(periodOf('pemasukan tahun kemarin').$2, -1);
    expect(periodOf('jajan kemarin').$1, PeriodType.day);
    expect(periodOf('jajan kemarin').$2, -1);
  });

  test('nota di atas Rp1,07 miliar tidak terpotong', () {
    final inv = Invoice(
      id: 'i',
      bookId: 'b',
      number: 'INV-1',
      date: DateTime(2026, 12, 1),
      lines: [InvoiceLine(name: 'Rumah', price: 1500000000)],
    );
    expect(inv.total, 1500000000);
    expect(inv.remaining, 1500000000);
  });

  test('mengubah nota pembelian tidak menggeser HPP rata-rata', () {
    final p = Product(id: 'p', bookId: 'b', name: 'Kopi', cost: 500, stock: 10);
    final buy = Invoice(
      id: 'i',
      bookId: 'b',
      kind: InvoiceKind.purchase,
      number: 'BELI-1',
      date: DateTime(2026, 12, 1),
      lines: [InvoiceLine(productId: 'p', name: 'Kopi', qty: 10, price: 1000)],
    );
    applyInvoiceStock(buy, {'p': p});
    expect(p.stock, 20);
    expect(p.cost, 750);
    // Disimpan ulang tanpa perubahan (mis. hanya ganti catatan).
    final again = Invoice.fromJson(buy.toJson());
    applyInvoiceStock(again, {'p': p}, previous: buy);
    expect(p.stock, 20);
    expect(p.cost, 750);
    // Harga diubah: HPP dihitung dari kondisi sebelum pembelian.
    final edited = Invoice.fromJson(buy.toJson())..lines.first.price = 2000;
    applyInvoiceStock(edited, {'p': p}, previous: again);
    expect(p.cost, 1250);
    // Nota dihapus: stok dan HPP kembali.
    final gone = Invoice.fromJson(edited.toJson())..deleted = true;
    applyInvoiceStock(gone, {'p': p}, previous: edited);
    expect(p.stock, 10);
    expect(p.cost, 500);
  });

  test('aturan berulang bertanggal + jam tetap jalan pada harinya', () {
    final r = RecurringRule(
      id: 'r',
      bookId: 'b',
      amount: 1000,
      nextDate: DateTime(2026, 12, 19, 14, 30),
    );
    final out = dueRecurring(r, DateTime(2026, 12, 19, 8));
    expect(out, hasLength(1));
    expect(out.single.occurredAt, DateTime(2026, 12, 19, 8));
  });

  test('cicilan bertenor tidak diingatkan dua kali', () {
    final d =
        Debt(
            id: 'd',
            person: 'Leasing',
            amount: 12000000,
            kind: DebtKind.owe,
            due: DateTime(2027, 1, 15),
          )
          ..tenor = 12
          ..installment = 1000000
          ..payDay = 15
          ..startDate = DateTime(2026, 12, 15);
    final plan = planReminders(
      settings: Settings()..remindBills = true,
      rules: const [],
      debts: [d],
      money: (v) => '$v',
      now: DateTime(2027, 1, 1),
    );
    expect(plan.where((p) => p.key.startsWith('inst:')), hasLength(1));
    expect(plan.where((p) => p.key.startsWith('debt:')), isEmpty);
  });

  test('menempel angka sangat panjang di kolom uang tidak membuat galat', () {
    final f = ThousandsFormatter();
    final v = f.formatEditUpdate(
      TextEditingValue.empty,
      const TextEditingValue(text: '123456789012345678901234567890'),
    );
    expect(v.text, isNotEmpty);
    expect(v.text.replaceAll('.', '').length, lessThanOrEqualTo(15));
  });
}
