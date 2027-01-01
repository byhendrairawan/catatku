// Versi 1.97: ringkasan hasil scan struk di layar catat.
import 'package:catatku/core/format.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/domain/receipt.dart';
import 'package:catatku/ui/widgets/scan_summary.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  testWidgets('ringkasan bisa ditutup dan menawarkan foto lanjutan', (t) async {
    var closed = 0, more = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: ScanSummary(
            guess: ReceiptGuess(
              total: 69000,
              merchant: 'Warung Sederhana',
              date: DateTime(2026, 12, 28),
              time: (hour: 19, minute: 45),
              tax: 9000,
              payment: 'Debit BCA',
            ),
            money: Money(Settings()),
            onClose: () => closed++,
            onMore: () => more++,
          ),
        ),
      ),
    );
    expect(find.text('Terbaca dari struk'), findsOneWidget);
    expect(find.text('Warung Sederhana'), findsOneWidget);
    expect(find.text('Debit BCA'), findsOneWidget);
    expect(find.bySemanticsLabel('Waktu: 28 Des 2026 · 19:45'), findsOneWidget);
    await t.tap(find.text('Struk panjang? Foto bagian berikutnya'));
    await t.tap(find.byTooltip('Tutup ringkasan'));
    expect((closed, more), (1, 1));
  });
}
