// Perbaikan hasil audit v1.58.
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/csv_text.dart';
import 'package:catatku/domain/pos.dart';
import 'package:catatku/domain/reminders.dart';
import 'package:catatku/domain/sedekah.dart';
import 'package:catatku/domain/vehicle.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/sheets/invoice_sheets.dart';
import 'package:catatku/ui/sheets/product_editor.dart';
import 'package:catatku/ui/sheets/loan_sheet.dart';
import 'package:catatku/ui/sheets/pos_sheets.dart';
import 'package:catatku/ui/sheets/vehicles.dart';
import 'package:catatku/ui/sheets/zakat_sheet.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:catatku/ui/widgets/fx.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

import '../fixtures/surfaces.dart';

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  r.settings.onboarded = true;
  await r.removeSamples();
  return r;
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

/// Membuka aplikasi lalu satu lembar di atasnya.
Future<Repository> _open(
  WidgetTester t,
  Widget Function(Repository r) sheet, [
  Future<void> Function(Repository r)? fill,
]) async {
  final r = (await t.runAsync(() async {
    final r = await _repo();
    await fill?.call(r);
    return r;
  }))!;
  t.view.physicalSize = const Size(420, 1800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(CatatkuApp(repo: r));
  await _settle(t);
  showPanel<void>(t.element(find.byType(Shell)), (_) => sheet(r)).ignore();
  await _settle(t);
  return r;
}

Finder _field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });
  setUp(() => holdCelebrations++);
  tearDown(() => holdCelebrations--);

  test('km servis tanpa odometer tidak menghasilkan pengingat kosong', () {
    final v = Vehicle(id: 'v', name: 'Vario')..lastServiceKm = 4000;
    expect(vehicleAlerts(v, DateTime(2026, 12, 26)), isEmpty);
    v.odometer = 5000;
    final a = vehicleAlerts(v, DateTime(2026, 12, 26)).single;
    expect(alertText(a), contains('Servis'));
  });

  test('jadwal berulang selalu maju walau jaraknya nol', () {
    final d = DateTime(2026, 1, 5);
    for (final f in Frequency.values) {
      for (final n in [0, -3]) {
        expect(advance(d, f, every: n), advance(d, f), reason: '$f $n');
      }
    }
  });

  test('sedekah dan zakat dihitung per bagian transaksi', () async {
    final r = await _repo();
    String cat(String p) => r.byPath(TxKind.expense, p)!.id;
    final food = r
        .rootsOf(TxKind.expense)
        .firstWhere((c) => !c.name.toLowerCase().contains('zakat'));
    final t =
        Txn(
            id: 't',
            bookId: r.defaultBookId,
            kind: TxKind.expense,
            amount: 100000,
            occurredAt: DateTime.now(),
            memo: 'Belanja',
          )
          ..splits = [
            TxSplit(food.id, 60000),
            TxSplit(cat('Zakat & sedekah/Sedekah'), 30000),
            TxSplit(cat('Zakat & sedekah/Zakat'), 10000),
          ];
    expect(sedekahIn(r, t), 30000);
    expect(incomeZakatIn(r, t), 10000);
    await r.upsert(t);
    final m = sedekahMonth(r, DateTime.now());
    expect((m.given, m.zakat), (30000, 10000));
    // "kemasan" bukan emas.
    t
      ..splits = []
      ..categoryId = cat('Zakat & sedekah/Zakat')
      ..memo = 'zakat dari pendapatan kemasan';
    expect(incomeZakatIn(r, t), 100000);
    t.memo = 'zakat emas';
    expect(incomeZakatIn(r, t), 0);
  });

  test('diskon persen kasir boleh pecahan dan tetap utuh saat ditahan', () {
    final c = Cart(discount: 7.5, percent: true)..addFree('Kopi', 100000);
    expect(c.discountAmount, 7500);
    expect(Cart.fromJson(c.toJson()).total, 92500);
  });

  test('impor ulang tidak menggandakan catatan', () {
    Txn t(String id, int v, {String memo = 'Kopi', bool gone = false}) => Txn(
      id: id,
      bookId: 'b',
      kind: TxKind.expense,
      amount: v,
      accountId: 'a',
      occurredAt: DateTime(2026, 12, 5, 9),
      memo: memo,
    )..deleted = gone;
    final file = [t('1', 100), t('2', 100), t('3', 200), t('4', 300)];
    final have = [t('x', 100, memo: ' kopi'), t('y', 300, gone: true)];
    expect(notRecorded(file, have).map((t) => t.id), ['2', '3', '4']);
    expect(notRecorded(file, const []), hasLength(4));
  });

  test('tanda jadwal pengingat hanya berubah bila isinya berubah', () {
    PlannedReminder p(String body) => PlannedReminder(
      key: 'k',
      at: DateTime(2026, 12, 27, 8),
      title: 'Tagihan',
      body: body,
    );
    const wib = Duration(hours: 7);
    expect(planSignature([p('a')], wib), planSignature([p('a')], wib));
    expect(planSignature([p('a')], wib), isNot(planSignature([p('b')], wib)));
    expect(
      planSignature([p('a')], wib),
      isNot(planSignature([p('a')], const Duration(hours: 8))),
    );
  });

  testWidgets('maskot diam sendiri setelah beberapa goyangan', (t) async {
    await t.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: Mascot()),
      ),
    );
    expect(t.binding.hasScheduledFrame, isTrue);
    await t.pumpAndSettle();
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('zakat harta terhitung selagi harga emas diketik', (t) async {
    await _open(t, (_) => const ZakatSheet());
    await t.enterText(_field('Harga emas per gram'), '1000000');
    await t.pump();
    await t.enterText(
      _field('Harta lain di luar aplikasi (opsional)'),
      '200000000',
    );
    await t.pump();
    expect(find.text('Isi harga emas dulu'), findsNothing);
    expect(find.text('Zakat yang perlu dibayar'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('untung per unit muncul selagi harga diketik', (t) async {
    await _open(
      t,
      (r) => ProductEditor(book: r.books.firstWhere((b) => b.business)),
      (r) => r.upsert(Book(id: 'toko', name: 'Toko')..business = true),
    );
    await t.enterText(_field('Harga jual'), '10000');
    await t.enterText(_field('Harga modal (HPP)'), '6000');
    await t.pump();
    expect(find.textContaining('Untung'), findsOneWidget);
  });

  testWidgets('total nota ikut diskon dan ongkir yang diketik', (t) async {
    await _open(
      t,
      (r) => InvoiceEditor(
        book: r.book('toko')!,
        kind: InvoiceKind.sale,
        existing: Invoice(
          id: 'n',
          bookId: 'toko',
          kind: InvoiceKind.sale,
          number: 'N-1',
          date: DateTime(2026, 12, 1),
          lines: [InvoiceLine(name: 'Kopi', price: 50000)],
        ),
      ),
      (r) => r.upsert(Book(id: 'toko', name: 'Toko')..business = true),
    );
    await t.enterText(_field('Ongkir'), '7000');
    await t.pump();
    expect(find.textContaining('57.000'), findsWidgets);
  });

  testWidgets('diskon 7,5 persen tidak terbaca 75', (t) async {
    final c = Cart(percent: true)..addFree('Kopi', 100000);
    await _open(t, (_) => DiscountSheet(cart: c));
    await t.enterText(_field('Diskon'), '7,5');
    await t.tap(find.text('Pakai'));
    await _settle(t);
    expect(c.discountAmount, 7500);
  });

  testWidgets('lama cicilan hanya menerima bulan bulat', (t) async {
    await _open(t, (_) => const LoanSheet());
    await t.enterText(_field('Lama cicilan'), '1,5');
    await t.pump();
    expect(t.widget<TextField>(_field('Lama cicilan')).controller!.text, '1');
  });
}
