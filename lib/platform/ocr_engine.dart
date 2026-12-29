/// Pembaca tulisan di foto untuk Windows dan Linux: model PaddleOCR yang
/// dijalankan ONNX Runtime di komputer ini, tanpa internet (lihat native/ocr).
///
/// Dua langkah: mencari letak tulisan ([textBoxes]), lalu membaca tiap
/// potongannya ([_Reader.read]).
library;

import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

import '../domain/ocr_layout.dart';

/// Letak berkas mesinnya: pustaka dan folder modelnya.
typedef OcrFiles = ({String library, String models});

/// Di folder aplikasi [dir], null bila mesinnya tidak ikut terpasang.
OcrFiles? ocrIn(String dir) {
  final f = (
    library: Platform.isWindows
        ? p.join(dir, 'catatku_ocr.dll')
        : p.join(dir, 'lib', 'libcatatku_ocr.so'),
    models: p.join(dir, 'data', 'ocr'),
  );
  return File(f.library).existsSync() && Directory(f.models).existsSync()
      ? f
      : null;
}

/// Mesin di aplikasi yang sedang berjalan.
OcrFiles? installedOcr() => ocrIn(p.dirname(Platform.resolvedExecutable));

/// Membaca gambar RGBA [w] × [h]. Dikerjakan di isolate lain supaya layar
/// tidak macet; memorinya langsung dilepas setelah selesai.
Future<List<OcrPiece>> readPixels(
  Uint8List rgba,
  int w,
  int h,
  OcrFiles files,
) {
  final data = TransferableTypedData.fromList([rgba]);
  return Isolate.run(() {
    final img = _Pixels(data.materialize().asUint8List(), w, h);
    final reader = _Reader(files);
    try {
      return reader.readAll(img);
    } finally {
      reader.close();
    }
  });
}

final class _Model extends Opaque {}

typedef _OpenC = Pointer<_Model> Function(Pointer<Uint8>, Int64, Int32);
typedef _OpenD = Pointer<_Model> Function(Pointer<Uint8>, int, int);
typedef _RunC = Pointer<Float> Function(
  Pointer<_Model>,
  Pointer<Float>,
  Int64,
  Int64,
  Pointer<Int64>,
);
typedef _RunD = Pointer<Float> Function(
  Pointer<_Model>,
  Pointer<Float>,
  int,
  int,
  Pointer<Int64>,
);

class _Pixels {
  _Pixels(this.rgba, this.w, this.h);
  final Uint8List rgba;
  final int w, h;

  /// Warna di titik pecahan, saluran [c] (0 merah, 1 hijau, 2 biru).
  double at(double x, double y, int c) {
    x = x.clamp(0.0, w - 1.0);
    y = y.clamp(0.0, h - 1.0);
    final x0 = x.floor(), y0 = y.floor();
    final x1 = min(x0 + 1, w - 1), y1 = min(y0 + 1, h - 1);
    final fx = x - x0, fy = y - y0;
    final a = rgba[(y0 * w + x0) * 4 + c], b = rgba[(y0 * w + x1) * 4 + c];
    final d = rgba[(y1 * w + x0) * 4 + c], e = rgba[(y1 * w + x1) * 4 + c];
    return (a * (1 - fx) + b * fx) * (1 - fy) + (d * (1 - fx) + e * fx) * fy;
  }
}

/// Kotak tulisan yang boleh miring: titik tengah, arah tulisan (radian),
/// panjang, dan tingginya.
class TextBox {
  const TextBox(this.cx, this.cy, this.angle, this.w, this.h);
  final double cx, cy, angle, w, h;

  TextBox get flipped => TextBox(cx, cy, angle + pi, w, h);

  OcrPoint point(double along, double across) => (
    x: cx + cos(angle) * along - sin(angle) * across,
    y: cy + sin(angle) * along + cos(angle) * across,
  );
}

/// Kotak tulisan dari peta kemungkinan [map] ([w] × [h]) keluaran model.
List<TextBox> textBoxes(Float32List map, int w, int h) {
  const inside = .3, sure = .5, grow = 1.6;
  final seen = Uint8List(w * h);
  final stack = <int>[];
  final out = <TextBox>[];
  for (var s = 0; s < map.length; s++) {
    if (seen[s] != 0 || map[s] <= inside) continue;
    seen[s] = 1;
    stack.add(s);
    var sum = 0.0, count = 0;
    // Tepi kiri dan kanan tiap baris cukup untuk mencari kotak pembungkusnya.
    final lo = <int, int>{}, hi = <int, int>{};
    while (stack.isNotEmpty) {
      final i = stack.removeLast();
      final x = i % w, y = i ~/ w;
      sum += map[i];
      count++;
      if (x < (lo[y] ?? w)) lo[y] = x;
      if (x > (hi[y] ?? -1)) hi[y] = x;
      for (var ny = max(0, y - 1); ny <= min(h - 1, y + 1); ny++) {
        for (var nx = max(0, x - 1); nx <= min(w - 1, x + 1); nx++) {
          final n = ny * w + nx;
          if (seen[n] == 0 && map[n] > inside) {
            seen[n] = 1;
            stack.add(n);
          }
        }
      }
    }
    if (count < 12 || sum / count < sure) continue;
    final b = _around([
      for (final e in lo.entries) ...[
        (x: e.value - .5, y: e.key - .5),
        (x: e.value - .5, y: e.key + .5),
        (x: hi[e.key]! + .5, y: e.key - .5),
        (x: hi[e.key]! + .5, y: e.key + .5),
      ],
    ]);
    if (min(b.w, b.h) < 3) continue;
    // Model menandai inti tulisannya saja; kotaknya dilebarkan lagi.
    final d = b.w * b.h * grow / (2 * (b.w + b.h));
    out.add(TextBox(b.cx, b.cy, b.angle, b.w + 2 * d, b.h + 2 * d));
  }
  return _aligned(out);
}

/// Kotak miring terkecil yang membungkus [pts].
TextBox _around(List<OcrPoint> pts) {
  pts.sort((a, b) => a.x != b.x ? a.x.compareTo(b.x) : a.y.compareTo(b.y));
  double cross(OcrPoint o, OcrPoint a, OcrPoint b) =>
      (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);
  List<OcrPoint> half(Iterable<OcrPoint> it) {
    final r = <OcrPoint>[];
    for (final q in it) {
      while (r.length > 1 && cross(r[r.length - 2], r.last, q) <= 0) {
        r.removeLast();
      }
      r.add(q);
    }
    return r..removeLast();
  }

  final hull = [...half(pts), ...half(pts.reversed)];
  TextBox? best;
  for (var i = 0; i < hull.length; i++) {
    final a = hull[i], b = hull[(i + 1) % hull.length];
    final t = atan2(b.y - a.y, b.x - a.x);
    final c = cos(t), s = sin(t);
    var u0 = double.infinity, u1 = -double.infinity;
    var v0 = double.infinity, v1 = -double.infinity;
    for (final q in hull) {
      final u = q.x * c + q.y * s, v = q.y * c - q.x * s;
      u0 = min(u0, u);
      u1 = max(u1, u);
      v0 = min(v0, v);
      v1 = max(v1, v);
    }
    final w = u1 - u0, h = v1 - v0;
    if (best != null && w * h >= best.w * best.h) continue;
    final u = (u0 + u1) / 2, v = (v0 + v1) / 2;
    best = TextBox(u * c - v * s, u * s + v * c, t, w, h);
  }
  return best!;
}

/// Menyamakan arah semua kotak dengan arah tulisan terbanyak. Tanpa ini kotak
/// pendek ("1", "x2") bisa dianggap tulisan tegak.
List<TextBox> _aligned(List<TextBox> boxes) {
  if (boxes.isEmpty) return boxes;
  // Sudut dilipat dua supaya 0 dan 180 derajat dihitung searah.
  var sx = 0.0, sy = 0.0;
  for (final b in boxes) {
    final long = b.w >= b.h;
    final a = long ? b.angle : b.angle + pi / 2;
    final k = max(b.w, b.h) - min(b.w, b.h);
    sx += k * cos(2 * a);
    sy += k * sin(2 * a);
  }
  var main = sx == 0 && sy == 0 ? 0.0 : atan2(sy, sx) / 2;
  // Tulisan tegak dibaca dari atas ke bawah dulu; arah sebaliknya dicoba di
  // [_Reader.readAll].
  if (main < -pi / 4) main += pi;
  return [
    for (final b in boxes)
      () {
        final turns = ((main - b.angle) / (pi / 2)).round();
        final a = b.angle + turns * pi / 2;
        return turns.isEven
            ? TextBox(b.cx, b.cy, a, b.w, b.h)
            : TextBox(b.cx, b.cy, a, b.h, b.w);
      }(),
  ];
}

/// Ukuran gambar untuk mencari tulisan: sisi pendek dibuat cukup besar supaya
/// huruf struk panjang tetap terbaca, kelipatan 32 sesuai modelnya.
({int w, int h}) searchSize(int w, int h) {
  final short = min(w, h), long = max(w, h);
  final k = min(960 / short, 3200 / long);
  int fit(int v) => max(32, (v * k / 32).round() * 32);
  return (w: fit(w), h: fit(h));
}

class _Reader {
  _Reader(OcrFiles files) {
    final lib = DynamicLibrary.open(files.library);
    final open = lib.lookupFunction<_OpenC, _OpenD>('catatku_ocr_open');
    _run = lib.lookupFunction<_RunC, _RunD>('catatku_ocr_run');
    _free = lib
        .lookupFunction<
          Void Function(Pointer<Float>),
          void Function(Pointer<Float>)
        >('catatku_ocr_free');
    _close = lib
        .lookupFunction<
          Void Function(Pointer<_Model>),
          void Function(Pointer<_Model>)
        >('catatku_ocr_close');
    _letters = File(p.join(files.models, 'huruf.txt'))
        .readAsStringSync()
        .split('');
    final threads = Platform.numberOfProcessors.clamp(1, 4);
    Pointer<_Model> load(String name) {
      final bytes = File(p.join(files.models, name)).readAsBytesSync();
      final mem = malloc<Uint8>(bytes.length);
      try {
        mem.asTypedList(bytes.length).setAll(0, bytes);
        final m = open(mem, bytes.length, threads);
        if (m == nullptr) throw StateError('Pembaca struk gagal dimuat');
        return m;
      } finally {
        malloc.free(mem);
      }
    }

    _find = load('det.onnx');
    _text = load('rec.onnx');
  }

  late final _RunD _run;
  late final void Function(Pointer<Float>) _free;
  late final void Function(Pointer<_Model>) _close;
  late final List<String> _letters;
  Pointer<_Model> _find = nullptr, _text = nullptr;

  void close() {
    _close(_find);
    _close(_text);
  }

  /// Menjalankan [model]; [fill] mengisi masukannya (saluran, tinggi, lebar).
  (Float32List, List<int>) _infer(
    Pointer<_Model> model,
    int h,
    int w,
    void Function(Float32List) fill,
  ) {
    final input = calloc<Float>(3 * h * w), dims = calloc<Int64>(4);
    try {
      fill(input.asTypedList(3 * h * w));
      final out = _run(model, input, h, w, dims);
      if (out == nullptr) throw StateError('Pembaca struk gagal berjalan');
      final size = [for (var i = 0; i < 4; i++) dims[i]];
      final n = size.where((d) => d > 0).fold(1, (a, b) => a * b);
      final copy = Float32List.fromList(out.asTypedList(n));
      _free(out);
      return (copy, size);
    } finally {
      calloc
        ..free(input)
        ..free(dims);
    }
  }

  List<OcrPiece> readAll(_Pixels img) {
    var boxes = _boxes(img);
    if (boxes.isEmpty) return [];
    // Foto terbalik: beberapa tulisan terpanjang dibaca dari dua arah.
    final probe = [...boxes]..sort((a, b) => b.w.compareTo(a.w));
    var up = 0.0, down = 0.0;
    for (final b in probe.take(5)) {
      up += read(img, b).$2;
      down += read(img, b.flipped).$2;
    }
    if (down > up) boxes = [for (final b in boxes) b.flipped];
    final out = <OcrPiece>[];
    for (final b in boxes) {
      final (text, sure) = read(img, b);
      if (sure < .5) continue;
      out.add(
        OcrPiece(
          text,
          b.point(-b.w / 2, 0),
          b.point(b.w / 2, 0),
          // Kotaknya sudah dilebarkan; hurufnya sendiri lebih pendek.
          b.h * .7,
        ),
      );
    }
    return out;
  }

  List<TextBox> _boxes(_Pixels img) {
    const mean = [.485, .456, .406], std = [.229, .224, .225];
    final (w: w, h: h) = searchSize(img.w, img.h);
    final kx = img.w / w, ky = img.h / h;
    final (map, _) = _infer(_find, h, w, (t) {
      _sample(img, w, h, (x, y) => (x: x * kx, y: y * ky), max(kx, ky), (
        c,
        i,
        v,
      ) {
        t[c * w * h + i] = (v / 255 - mean[c]) / std[c];
      });
    });
    return [
      for (final b in textBoxes(map, w, h))
        TextBox(b.cx * kx, b.cy * ky, b.angle, b.w * kx, b.h * ky),
    ];
  }

  /// Tulisan di dalam [b] dan tingkat keyakinannya (0 sampai 1).
  (String, double) read(_Pixels img, TextBox b) {
    const h = 48;
    final used = max(16, (h * b.w / b.h).round()).clamp(16, 3200);
    // Model dilatih dengan lebar paling sedikit 320, sisanya kosong.
    final w = max(320, (used / 8).ceil() * 8);
    final kx = b.w / used, ky = b.h / h;
    final (out, size) = _infer(_text, h, w, (t) {
      _sample(
        img,
        used,
        h,
        (x, y) => b.point(x * kx - b.w / 2, y * ky - b.h / 2),
        max(kx, ky),
        (c, i, v) => t[c * w * h + (i ~/ used) * w + i % used] = v / 127.5 - 1,
      );
    });
    final steps = size[1], kinds = size[2];
    final s = StringBuffer();
    var last = 0, sum = 0.0, n = 0;
    for (var i = 0; i < steps; i++) {
      var k = 0;
      for (var j = 1; j < kinds; j++) {
        if (out[i * kinds + j] > out[i * kinds + k]) k = j;
      }
      if (k != 0 && k != last) {
        s.write(_letters[k - 1]);
        sum += out[i * kinds + k];
        n++;
      }
      last = k;
    }
    return (s.toString().trim(), n == 0 ? 0 : sum / n);
  }

  /// Mengambil [w] × [h] titik dari [img]. Bila diperkecil lebih dari sekali
  /// ([shrink]), beberapa titik dirata-ratakan supaya huruf tipis tidak putus.
  /// Salurannya biru, hijau, merah, sesuai modelnya.
  static void _sample(
    _Pixels img,
    int w,
    int h,
    OcrPoint Function(double x, double y) from,
    double shrink,
    void Function(int channel, int index, double value) put,
  ) {
    final n = shrink.ceil().clamp(1, 4);
    for (var y = 0, i = 0; y < h; y++) {
      for (var x = 0; x < w; x++, i++) {
        var r = 0.0, g = 0.0, b = 0.0;
        for (var a = 0; a < n; a++) {
          for (var c = 0; c < n; c++) {
            final q = from(x + (c + .5) / n, y + (a + .5) / n);
            r += img.at(q.x - .5, q.y - .5, 0);
            g += img.at(q.x - .5, q.y - .5, 1);
            b += img.at(q.x - .5, q.y - .5, 2);
          }
        }
        final k = 1 / (n * n);
        put(0, i, b * k);
        put(1, i, g * k);
        put(2, i, r * k);
      }
    }
  }
}
