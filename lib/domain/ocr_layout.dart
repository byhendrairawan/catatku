/// Menyusun potongan tulisan hasil baca foto menjadi baris seperti di
/// kertasnya, juga bila fotonya miring, berperspektif, atau kertasnya
/// melengkung.
library;

import 'dart:math';

typedef OcrPoint = ({double x, double y});

/// Satu potongan tulisan. [left] dan [right] adalah tengah sisi kiri dan
/// kanannya menurut arah baca, [height] tinggi hurufnya.
class OcrPiece {
  const OcrPiece(this.text, this.left, this.right, this.height);

  /// Dari empat sudut: kiri atas, kanan atas, kanan bawah, kiri bawah.
  factory OcrPiece.corners(String text, List<OcrPoint> c) {
    OcrPoint mid(OcrPoint a, OcrPoint b) =>
        (x: (a.x + b.x) / 2, y: (a.y + b.y) / 2);
    double far(OcrPoint a, OcrPoint b) =>
        sqrt(pow(a.x - b.x, 2) + pow(a.y - b.y, 2));
    return OcrPiece(
      text,
      mid(c[0], c[3]),
      mid(c[1], c[2]),
      (far(c[0], c[3]) + far(c[1], c[2])) / 2,
    );
  }

  final String text;
  final OcrPoint left, right;
  final double height;
}

/// Potongan yang sudah diluruskan menurut arah baca seluruh foto.
class _Flat {
  _Flat(this.text, this.x0, this.y0, this.x1, this.y1, this.h);
  final String text;
  final double x0, y0, x1, y1, h;
  double get w => x1 - x0;

  /// Kemiringan potongan pendek tidak bisa dipercaya.
  bool get steady => w > h * 2.5;
}

String layoutText(List<OcrPiece> pieces) {
  final ps = [
    for (final p in pieces)
      if (p.text.trim().isNotEmpty && p.height > 0) p,
  ];
  if (ps.isEmpty) return '';
  // Arah baca: rata-rata arah semua potongan, yang panjang lebih menentukan.
  var dx = 0.0, dy = 0.0;
  for (final p in ps) {
    dx += p.right.x - p.left.x;
    dy += p.right.y - p.left.y;
  }
  final len = sqrt(dx * dx + dy * dy);
  final cosA = len == 0 ? 1.0 : dx / len, sinA = len == 0 ? 0.0 : dy / len;
  OcrPoint turn(OcrPoint p) =>
      (x: p.x * cosA + p.y * sinA, y: p.y * cosA - p.x * sinA);
  final flat = <_Flat>[];
  for (final p in ps) {
    final a = turn(p.left), b = turn(p.right);
    flat.add(_Flat(p.text.trim(), a.x, a.y, b.x, b.y, p.height));
  }
  flat.sort((a, b) => a.x0.compareTo(b.x0));

  final hs = [for (final f in flat) f.h]..sort();
  final typical = hs[hs.length ~/ 2];
  // Kemiringan baris dikira-kira dari potongan yang cukup panjang, lalu diukur
  // ulang dari ujung ke ujung baris yang sudah tersusun, yang jauh lebih teliti.
  var tilt = _Tilt([
    for (final f in flat)
      if (f.steady) (f.y0, (f.y1 - f.y0) / f.w, f.w),
  ], typical);
  var rows = _bestRows(flat, tilt, typical);
  for (var i = 0; i < 2; i++) {
    tilt = _Tilt([
      for (final r in rows)
        if (r.last.x1 - r.first.x0 > typical * 4)
          (
            (r.first.y0 + r.last.y1) / 2,
            (r.last.y1 - r.first.y0) / (r.last.x1 - r.first.x0),
            r.last.x1 - r.first.x0,
          ),
    ], typical);
    final again = _rows(flat, tilt.at);
    // Kertas yang terlipat atau melengkung tidak punya satu kemiringan.
    if (again.length > rows.length) break;
    rows = again;
  }

  // Urutan dari atas ke bawah diukur di garis tegak yang sama.
  final mid =
      (flat.map((f) => f.x0).reduce(min) + flat.map((f) => f.x1).reduce(max)) /
      2;
  double at(List<_Flat> row) {
    var near = row.first;
    for (final f in row) {
      if (((f.x0 + f.x1) / 2 - mid).abs() <
          ((near.x0 + near.x1) / 2 - mid).abs()) {
        near = f;
      }
    }
    final x = (near.x0 + near.x1) / 2, y = (near.y0 + near.y1) / 2;
    return y + tilt.at(y) * (mid - x);
  }

  final order = [for (final r in rows) (at(r), r)]
    ..sort((a, b) => a.$1.compareTo(b.$1));
  return [
    for (final (_, r) in order)
      [
        for (var i = 0; i < r.length; i++) ...[
          if (i > 0) _space(r[i - 1], r[i]),
          r[i].text,
        ],
      ].join(),
  ].join('\n');
}

/// Jarak antarkolom ditulis dua spasi. Angka yang bertumpuk adalah satu angka
/// yang terpotong: "Rp66.0" dan "00".
String _space(_Flat a, _Flat b) {
  final gap = b.x0 - a.x1;
  if (gap < 0 &&
      RegExp(r'\d$').hasMatch(a.text) &&
      RegExp(r'^\d').hasMatch(b.text)) {
    return '';
  }
  return gap > b.h * 1.2 ? '  ' : ' ';
}

/// Kemiringan baris di tiap ketinggian: foto berperspektif miringnya berbeda
/// di atas dan di bawah. Contohnya berisi (ketinggian, kemiringan, panjang).
class _Tilt {
  _Tilt(this.samples, this.typical);
  final List<(double, double, double)> samples;
  final double typical;

  /// Garis lurus lewat contoh di sekitar [y], bukan sekadar rata-ratanya:
  /// kemiringannya berubah teratur dari atas ke bawah.
  double at(double y) {
    var k0 = 1e-9, k1 = 0.0, k2 = 0.0, s0 = 0.0, s1 = 0.0;
    for (final (sy, slope, w) in samples) {
      final d = (sy - y) / (typical * 6);
      // Sedikit bobot untuk yang jauh, supaya selalu ada pegangan.
      final k = w * (exp(-d * d) + .001);
      k0 += k;
      k1 += k * d;
      k2 += k * d * d;
      s0 += k * slope;
      s1 += k * slope * d;
    }
    // Contohnya terlalu berdekatan untuk ditarik garis: rata-rata saja.
    k2 += k0 * .05;
    return (s0 * k2 - s1 * k1) / (k0 * k2 - k1 * k1);
  }
}

/// Kemiringan dari potongan pendek bisa meleset: di foto berperspektif, label
/// lalu bertemu nominal baris di atasnya. Beberapa kemiringan di sekitarnya
/// dicoba, dan yang dipilih yang paling banyak mempertemukan potongan, sebab
/// salah satu baris selalu menyisakan label dan nominal yang sendirian.
List<List<_Flat>> _bestRows(List<_Flat> flat, _Tilt tilt, double typical) {
  final ys = [for (final f in flat) f.y0]..sort();
  final mid = (ys.first + ys.last) / 2;
  final half = max(typical, (ys.last - ys.first) / 2);
  List<List<_Flat>>? best;
  var bestCost = double.infinity;
  for (var p = -5; p <= 5; p++) {
    for (var q = -3; q <= 3; q++) {
      double at(double y) => tilt.at(y) + .02 * p + .02 * q * (y - mid) / half;
      final rows = _rows(flat, at);
      var off = 0.0, n = 0;
      for (final r in rows) {
        for (var i = 1; i < r.length; i++, n++) {
          off += _off(r[i - 1], r[i], at);
        }
      }
      final cost =
          rows.length +
          .2 * (p.abs() + q.abs()) +
          (n == 0 ? 0 : off / n / typical);
      if (cost < bestCost) {
        best = rows;
        bestCost = cost;
      }
    }
  }
  return best!;
}

/// Selisih tinggi [f] dari sambungan baris yang berakhir di [t].
double _off(_Flat t, _Flat f, double Function(double y) slope) =>
    (t.y1 + slope(t.y1) * (f.x0 - t.x1) - f.y0).abs();

/// Menyambung potongan dari kiri ke kanan ke baris yang paling segaris.
List<List<_Flat>> _rows(List<_Flat> flat, double Function(double y) slope) {
  final rows = <List<_Flat>>[];
  for (final f in flat) {
    List<_Flat>? best;
    var bestOff = double.infinity;
    for (final row in rows) {
      final t = row.last;
      final gap = f.x0 - t.x1;
      // Nominal yang terbaca dalam dua potongan ujungnya bertumpuk sedikit.
      if (gap < -min(f.h, t.h) || f.x1 <= t.x1) continue;
      final off = _off(t, f, slope);
      // Setengah tinggi huruf; "TOTAL" sering dicetak lebih besar dari
      // nominalnya.
      if (off < .5 * (f.h + t.h) / 2 && off < bestOff) {
        best = row;
        bestOff = off;
      }
    }
    best == null ? rows.add([f]) : best.add(f);
  }
  return rows;
}
