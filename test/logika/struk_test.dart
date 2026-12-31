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

    test('nominal yang terbaca dalam dua potongan bertumpuk', () {
      // Hasil ML Kit di Android untuk foto miring 10 derajat.
      OcrPiece piece(String t, List<double> q) => OcrPiece.corners(t, [
        for (var i = 0; i < 8; i += 2) (x: q[i], y: q[i + 1]),
      ]);
      expect(
        layoutText([
          piece('Total', [233, 574, 316, 559, 320, 582, 237, 597]),
          piece('Rp66.0', [670, 503, 746, 489, 750, 513, 674, 527]),
          piece('00', [732, 493, 773, 485, 777, 508, 736, 516]),
          piece('Rp66.000', [659, 541, 774, 518, 778, 541, 663, 564]),
        ]),
        'Total  Rp66.000\nRp66.000',
      );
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

  test('total: nominal rusak dibantu baris nontunai, nol terbaca huruf', () {
    int? total(String s) => parseReceipt('TOKO\n$s').total;
    expect(total('Subtotal 76.000\nTotal Rp66.0\nQRIS Rp66.000'), 66000);
    expect(total('Nasi 40.000\nTotal 36.00e'), 36000);
    expect(total('KUE 22.000\nTEH 32.000\nTOTAL 5 ,000\nCARD 5,000'), 54000);
    expect(total('TOTAL 63.00\nCASH 70.000\nCHANGED 7.000'), 63000);
  });

  // Susunan yang ditemui di foto struk Indonesia sungguhan.
  test('total: subtotal ditambah pajak, "TL", dan jumlah barang di label', () {
    int? total(String s) => parseReceipt('TOKO\n$s').total;
    expect(
      total(
        'SUBTOTAL 1,343,000\nSERVICE CHARGE 80,580\nTax 10% 142,358\n'
        'DU 1,565,938',
      ),
      1565938,
    );
    expect(
      total('SUBTOTAL .8,181\nTAX .818\nTL 8.999\nCASH 10,000\nCG .1,001'),
      8999,
    );
    expect(total('0060 TAS 880100\nTOTAL(2 item) 120,000\nCC 0'), 120000);
    expect(total('NASI 45.000\nTotal item 3'), 45000);
    expect(
      total('Cub Total 15,000\nTotal 16,50\nCash 50,000\nKembal i 33,500'),
      16500,
    );
    expect(total('SUS T8TAL. 194,000\n19,400\nTOTAL 174,600'), 174600);
    expect(
      total('KUE 63.000\nTOTAL 83.000\nCASH 70. 000\nCHANGED 7.000'),
      63000,
    );
    expect(total('A 28.000\nTOTAL 88. 00\nCASH 88. 000\nCHANGED 0'), 88000);
    expect(total('SUBTOTAL 325,600\nTOTAL 377-859'), 377859);
  });
  test('barang: baris jumlah dengan tulisan apa pun bukan barang', () {
    List<(String, int)> items(String s, int total) => [
      for (final i in parseReceiptItems(s, total: total)) (i.name, i.price),
    ];
    expect(items('KOPI 24.000\nSU8TOTAL 24.000\nTOTAL 24.000', 24000), [
      ('KOPI', 24000),
    ]);
    expect(items('ROTI 28.182\nSUBTTL 28.182\nPB-1 10% 2.818', 31000), [
      ('ROTI', 28182),
    ]);
    expect(
      items(
        'JUS 32,000\nSODA 32,000\n**BEVERAGE 64,000\nCUMI 85,000\n'
        'IKAN 129,000\n**FOOD 214,000\nSUBTTL 278,000',
        330264,
      ),
      [('JUS', 32000), ('SODA', 32000), ('CUMI', 85000), ('IKAN', 129000)],
    );
    expect(items('KUE CAK230,000\nNASI 47619.00\nCASH 1', 300000), [
      ('KUE CAK', 230000),
      ('NASI', 47619),
    ]);
    // Harga yang kebetulan sama dengan jumlah dua di atasnya tetap barang.
    expect(items('A1B 3.000\nC2D 5.000\nE3F 8.000\nTOTAL', 16000).length, 3);
    // Barang yang digratiskan.
    expect(items('PESTO 85,500\nPESTO 85,500\nDisc-100% -85,500', 113886), [
      ('PESTO', 85500),
    ]);
  });
  test('tanggal dan harga dengan spasi di tengahnya', () {
    expect(
      parseReceipt(
        '28.12. 26-10:15 2.1.23/ANI',
        now: DateTime(2026, 12, 29),
      ).date,
      DateTime(2026, 12, 28),
    );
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

  test('angka ukuran bukan harga satuan', () {
    final x = parseReceiptItems(
      'AQUA 600 3.000\nTEH BOTOL 350ML 2 x @4.000 8.000\nTotal 11.000',
      total: 11000,
    );
    expect(
      [for (final i in x) (i.name, i.qty, i.price)],
      [('AQUA 600', 1.0, 3000), ('TEH BOTOL 350ML', 2.0, 8000)],
    );
    // Harga satuan bertanda tetap dibaca: 3 × Rp2.500.
    expect(
      parseReceiptItems(
        'ROTI @2.500 7.500\nTotal 7.500',
        total: 7500,
      ).single.qty,
      3.0,
    );
  });
}
