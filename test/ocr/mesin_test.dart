import 'dart:io';

import 'package:catatku/domain/ocr_layout.dart';
import 'package:catatku/domain/receipt.dart';
import 'package:catatku/platform/ocr_engine.dart';
import 'package:catatku/platform/ocr_io.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mesin pembaca struk yang sebenarnya, dengan foto struk buatan yang miring,
/// gelap, kecil, tidur, dan terbalik. Dijalankan CI setelah aplikasinya
/// dibangun; OCR_PAKET adalah folder hasil bangunnya.
void main() {
  final bundle = Platform.environment['OCR_PAKET'];
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (name, total, date, shop, items) in [
    ('indomaret-sulit', 94900, DateTime(2026, 12, 28), 'INDOMARET', 4),
    ('resto-parah', 338415, DateTime(2026, 12, 26), 'SATE KHAS SENAYAN', 4),
    ('superindo-parah', 160600, DateTime(2026, 12, 22), 'SUPER INDO', 4),
    ('kopi-tidur', 66000, DateTime(2026, 12, 23), 'Kopi Kenangan', 2),
    ('alfamart-terbalik', 75400, DateTime(2026, 12, 27), 'ALFAMART', 3),
  ]) {
    test(
      name,
      () async {
        final files = ocrIn(Directory(bundle!).absolute.path);
        expect(files, isNotNull, reason: 'mesin tidak ada di $bundle');
        final text = layoutText(
          await readImageFile('test/fixtures/struk/$name.jpg', files!),
        );
        final g = parseReceipt(text, now: DateTime(2026, 12, 29));
        expect(g.total, total, reason: text);
        expect(g.date, date, reason: text);
        expect(g.merchant, startsWith(shop), reason: text);
        expect(parseReceiptItems(text, total: g.total).length, items);
      },
      skip: bundle == null ? 'OCR_PAKET tidak diisi' : false,
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }
}
