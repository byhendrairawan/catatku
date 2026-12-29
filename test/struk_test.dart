import 'dart:math';

import 'package:catatku/domain/ocr_layout.dart';
import 'package:catatku/domain/receipt.dart';
import 'package:catatku/platform/ocr_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 12, 29, 20);

/// Baris struk di kertas lurus: label di kiri, nominal jauh di kanan.
const _rows = [
  ('INDOMIE GORENG', '15.500'),
  ('SUSU UHT', '19.900'),
  ('SABUN', '9.000'),
  ('AQUA', '3.500'),
  ('TOTAL', '47.900'),
  ('TUNAI', '50.000'),
  ('KEMBALI', '2.100'),
];

/// Potongan seperti keluaran pembaca foto, setelah tiap titiknya digeser [f].
List<OcrPiece> _pieces(OcrPoint Function(double x, double y) f) => [
  for (final (i, (a, b)) in _rows.indexed) ...[
    OcrPiece.corners(b, [
      f(600, i * 30.0),
      f(600 + b.length * 14, i * 30.0),
      f(600 + b.length * 14, i * 30.0 + 20),
      f(600, i * 30.0 + 20),
    ]),
    OcrPiece.corners(a, [
      f(0, i * 30.0),
      f(a.length * 14, i * 30.0),
      f(a.length * 14, i * 30.0 + 20),
      f(0, i * 30.0 + 20),
    ]),
  ],
];

void main() {
  group('susunan baris', () {
    final want = [for (final (a, b) in _rows) '$a  $b'].join('\n');
    for (final deg in [0, 3, -8, 15, 90, 180, -90]) {
      test('foto miring $deg derajat', () {
        final a = deg * pi / 180;
        final text = layoutText(
          _pieces(
            (x, y) => (
              x: x * cos(a) - y * sin(a) + 900,
              y: x * sin(a) + y * cos(a) + 900,
            ),
          ),
        );
        expect(text, want);
      });
    }

    test('foto dari samping: miringnya berbeda di atas dan di bawah', () {
      final text = layoutText(
        _pieces((x, y) => (x: x, y: y + x * (.12 - y * .0006))),
      );
      expect(text, want);
    });

    test('kosong dan potongan tak berarti', () {
      expect(layoutText([]), '');
      expect(
        layoutText([const OcrPiece(' ', (x: 0, y: 0), (x: 1, y: 0), 5)]),
        '',
      );
      expect(
        layoutText([const OcrPiece('A', (x: 3, y: 3), (x: 3, y: 3), 5)]),
        'A',
      );
    });
  });

  group('kotak tulisan', () {
    Float32List map(int w, int h, bool Function(int x, int y) on) =>
        Float32List.fromList([
          for (var y = 0; y < h; y++)
            for (var x = 0; x < w; x++) on(x, y) ? .9 : 0.0,
        ]);

    test('kotak lurus, bintik dibuang', () {
      final b = textBoxes(
        map(
          100,
          60,
          (x, y) => x >= 20 && x < 80 && y >= 20 && y < 30 || x == 3 && y == 3,
        ),
        100,
        60,
      );
      expect(b.length, 1);
      expect(b.single.cx, closeTo(49.5, .1));
      expect(b.single.cy, closeTo(24.5, .1));
      expect(b.single.angle, closeTo(0, .01));
      expect(b.single.w, closeTo(60 + 2 * 60 * 10 * 1.6 / 140, .1));
    });

    test('kotak miring', () {
      const a = 20 * pi / 180;
      final b = textBoxes(
        map(200, 200, (x, y) {
          final u = (x - 100) * cos(a) + (y - 100) * sin(a);
          final v = (y - 100) * cos(a) - (x - 100) * sin(a);
          return u.abs() < 60 && v.abs() < 7;
        }),
        200,
        200,
      );
      expect(b.single.angle, closeTo(a, .03));
    });

    test('ukuran pencarian kelipatan 32 dan tidak berlebihan', () {
      for (final (w, h) in [(3000, 4000), (700, 600), (900, 6000), (10, 10)]) {
        final s = searchSize(w, h);
        expect(s.w % 32, 0);
        expect(s.h % 32, 0);
        expect(max(s.w, s.h), lessThanOrEqualTo(3200));
      }
    });
  });

  group('total', () {
    int? total(String t) => parseReceipt(t, now: _now).total;

    for (final (name, text, want) in [
      ('huruf O sebagai nol', 'TOKO\nTOTAL 94.9OO', 94900),
      ('spasi di tengah nominal', 'TOKO\nTOTAL 304 ,326', 304326),
      ('T0TAL', 'TOKO\nRoti 5.000\nT0TAL 12.000\nTUNAI 50.000', 12000),
      ('TOTAI', 'TOKO\nRoti 5.000\nTOTAI 12.000\nTUNAI 50.000', 12000),
      ('Rp menempel', 'TOKO\nTotal Harga Rp.200,000\nCASH 200,000', 200000),
      ('sen di belakang', 'TOKO\nTotal: Rp 338.415,00', 338415),
      ('koma strip', 'TOKO\nTotal Rp 36.000,-', 36000),
      (
        'dibulatkan',
        'TOTAL BELANJA 160.657\nPEMBULATAN -57\nTOTAL BAYAR 160.600',
        160600,
      ),
      (
        'total tidak terbaca, dihitung dari kembalian',
        'TOKO\nBeras 65.000\nTelur 28.000\nTUNAI 100.000\nKEMBALI 7.000',
        93000,
      ),
      (
        'total salah baca, dibetulkan oleh kembalian',
        'TOKO\nHARGA JUAL 94.900\nTOTAL 34.900\nTUNAI 100.000\nKEMBALI 5.100',
        94900,
      ),
      (
        'nomor telepon dan transaksi bukan total',
        'TOKO JAYA\nTelp 08123456\nNo Trans 1129331\nBeras 65.000',
        65000,
      ),
      ('hanya baris bayar', 'WARUNG\nBayar 25.000', 25000),
      ('persen bukan uang', 'TOKO\nTotal 5000%\nTotal 55.000', 55000),
      ('tidak ada angka', 'Terima kasih\nSelamat datang', null),
      ('nominal di baris berikutnya', 'TOKO\nGRAND TOTAL\nRp 39,600', 39600),
      (
        'bukti QRIS',
        'Pembayaran Berhasil\nTotal Pembayaran\nRp18.000\nWarung Bu Tini',
        18000,
      ),
    ]) {
      test(name, () => expect(total(text), want));
    }
  });

  group('tanggal', () {
    DateTime? date(String t) => parseReceipt(t, now: _now).date;
    final want = DateTime(2026, 12, 28);
    for (final s in [
      '28.12.26-10:15',
      'Tgl.28-12-2026 19:42:11 V.2026.12.1',
      'Waktu:28/12/202607:21:09',
      '2026/12/28 10:15',
      '26/12/28 10:15',
      '28 Des 2026',
      '28 Desember 2026 20:10',
      '28-Dec-26',
      'Dec 28, 2026',
      '28 / 12 / 2026',
      'V 2.1.23\n28/12/26 10:15',
      'Promo sampai 29/12/2026\n28/12/2026',
      '28/12/2026\nBerlaku s/d 31/12/2027',
    ]) {
      test(s.replaceAll('\n', ' | '), () => expect(date('TOKO\n$s'), want));
    }
    test('bukan tanggal', () {
      expect(date('NPWP 01.337.994.6-092.000\nSMS 0811.1500.280'), isNull);
      expect(date('Berlaku sampai 31/12/2027'), isNull);
    });
  });

  group('toko', () {
    String shop(String t) => parseReceipt(t, now: _now).merchant;
    test('logo gambar dikenali dari nama perusahaannya', () {
      expect(
        shop('PT INDOMARCO PRISMATAMA\nJL. ANCOL\nTOTAL 5.000'),
        'Indomaret',
      );
      expect(shop('JL. X\nPT.SUMBER ALFARIA TRIJAYA TBK'), 'Alfamart');
    });
    test('sapaan, alamat, dan tanggal dilewati', () {
      expect(
        shop('Selamat Datang\n28/12/2026\nJl. Mawar 5\nWARUNG BU TINI'),
        'WARUNG BU TINI',
      );
    });
    test('nol di tengah huruf', () {
      expect(shop('== AP0TEK SEHAT ==\nTotal 5.000'), 'APOTEK SEHAT');
    });
  });

  test('barang: satuan, jumlah di belakang, dan baris SPBU', () {
    final x = parseReceiptItems(
      'APOTEK\nPARACETAMOL 500MG\n2 STRIP X 6.500  13.000\n'
      'Croissant X2  Rp52.000\nVITAMIN C\n1 BTL × 8.500  8.500\nTotal 73.500',
      total: 73500,
    );
    expect(
      [for (final i in x) (i.name, i.qty, i.price)],
      [
        ('PARACETAMOL 500MG', 2.0, 13000),
        ('Croissant', 2.0, 52000),
        ('VITAMIN C', 1.0, 8500),
      ],
    );
    expect(
      parseReceiptItems(
        'Harga/Liter : Rp. 12,750\nVolume : (L) 15.690\nTotal Harga 200,000',
      ),
      isEmpty,
    );
  });
}
