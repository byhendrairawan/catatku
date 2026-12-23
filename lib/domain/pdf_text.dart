/// Membaca teks beserta letaknya dari PDF, seluruhnya di perangkat dan tanpa
/// pustaka native, supaya mutasi rekening bisa diimpor di semua platform.
///
/// Yang didukung: PDF biasa maupun terkompresi, kunci RC4/AES (kata sandi
/// e-statement), fon sederhana dan CID. Hasil pindaian (gambar) tidak berisi
/// teks, jadi hasilnya kosong.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart' show ZLibDecoder;
import 'package:crypto/crypto.dart' as hash;

/// PDF terkunci. [wrong] = kata sandi sudah diberikan tetapi salah.
class PdfLocked implements Exception {
  const PdfLocked({this.wrong = false});
  final bool wrong;
}

/// Berkas rusak, bukan PDF, atau memakai kunci yang tidak dikenal.
class PdfUnreadable implements Exception {
  const PdfUnreadable(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Satu kata di halaman. [y] dihitung dari atas halaman.
class PdfWord {
  const PdfWord(this.text, this.x0, this.x1, this.y, this.size);
  final String text;
  final double x0, x1, y, size;
}

/// Kata-kata di tiap halaman, dari atas ke bawah lalu kiri ke kanan.
List<List<PdfWord>> readPdfWords(Uint8List bytes, {String password = ''}) {
  try {
    return _Pdf(bytes, password).pages();
  } on Exception {
    rethrow;
    // Isi berkas yang rusak bisa berupa apa saja di tempat yang tidak terduga.
    // ignore: avoid_catching_errors
  } on Error {
    throw const PdfUnreadable(
      'PDF ini rusak atau tidak lengkap. Coba unduh ulang dari bank.',
    );
  }
}

// ---------------------------------------------------------------- objek

class _Name {
  const _Name(this.v);
  final String v;
}

class _Ref {
  const _Ref(this.n);
  final int n;
}

class _Op {
  const _Op(this.v);
  final String v;
}

class _Stream {
  _Stream(this.dict, this.raw);
  final Map<String, Object?> dict;
  Uint8List raw;
}

class _End {
  const _End();
}

const _end = _End();

bool _space(int c) =>
    c == 32 || c == 10 || c == 13 || c == 9 || c == 12 || c == 0;
bool _delim(int c) =>
    c == 0x28 ||
    c == 0x29 ||
    c == 0x3c ||
    c == 0x3e ||
    c == 0x5b ||
    c == 0x5d ||
    c == 0x7b ||
    c == 0x7d ||
    c == 0x2f ||
    c == 0x25;
bool _digit(int c) => c >= 0x30 && c <= 0x39;
int _hex(int c) => c >= 0x30 && c <= 0x39
    ? c - 0x30
    : c >= 0x41 && c <= 0x46
    ? c - 0x37
    : c >= 0x61 && c <= 0x66
    ? c - 0x57
    : -1;

/// Pemecah sintaks PDF, dipakai untuk berkas maupun isi halaman.
class _Lexer {
  _Lexer(this.b, [this.p = 0]);
  final Uint8List b;
  int p;

  void skip() {
    while (p < b.length) {
      if (_space(b[p])) {
        p++;
      } else if (b[p] == 0x25) {
        while (p < b.length && b[p] != 10 && b[p] != 13) {
          p++;
        }
      } else {
        return;
      }
    }
  }

  /// Objek berikutnya; [_end] bila habis atau bertemu penutup.
  Object? next({bool refs = true}) {
    skip();
    if (p >= b.length) return _end;
    final c = b[p];
    if (c == 0x2f) return _name();
    if (c == 0x28) return _literal();
    if (c == 0x3c) {
      if (p + 1 < b.length && b[p + 1] == 0x3c) {
        p += 2;
        return _dict(refs);
      }
      return _hexString();
    }
    if (c == 0x5b) {
      p++;
      final out = <Object?>[];
      while (true) {
        skip();
        if (p >= b.length) return out;
        if (b[p] == 0x5d) {
          p++;
          return out;
        }
        final at = p;
        final v = next(refs: refs);
        if (p == at) p++;
        if (v is! _End) out.add(v);
      }
    }
    if (_delim(c)) {
      p++;
      return const _Op('');
    }
    final from = p;
    while (p < b.length && !_space(b[p]) && !_delim(b[p])) {
      p++;
    }
    final t = String.fromCharCodes(b, from, p);
    if (_digit(c) || c == 0x2b || c == 0x2d || c == 0x2e) {
      final v = num.tryParse(t) ?? _sloppy(t);
      if (v != null) {
        if (refs && v is int && _digit(c)) {
          final r = _refTail();
          if (r) return _Ref(v);
        }
        return v;
      }
    }
    return switch (t) {
      'true' => true,
      'false' => false,
      'null' => null,
      _ => _Op(t),
    };
  }

  /// Angka cacat yang tetap dibaca pembaca PDF lain: "12.", "--5", "1.2-3".
  static num? _sloppy(String t) {
    final m = RegExp(r'^[+-]*(\d*\.?\d*)').firstMatch(t);
    final body = m?[1] ?? '';
    if (body.isEmpty || body == '.') return null;
    final v = double.tryParse(body.endsWith('.') ? '${body}0' : body);
    return v == null ? null : (t.startsWith('-') ? -v : v);
  }

  /// Sisa " 0 R" setelah nomor objek.
  bool _refTail() {
    var q = p;
    while (q < b.length && _space(b[q])) {
      q++;
    }
    final d = q;
    while (q < b.length && _digit(b[q])) {
      q++;
    }
    if (q == d || q - d > 5) return false;
    final s = q;
    while (q < b.length && _space(b[q])) {
      q++;
    }
    if (q == s || q >= b.length || b[q] != 0x52) return false;
    if (q + 1 < b.length && !_space(b[q + 1]) && !_delim(b[q + 1])) {
      return false;
    }
    p = q + 1;
    return true;
  }

  _Name _name() {
    p++;
    final out = <int>[];
    while (p < b.length && !_space(b[p]) && !_delim(b[p])) {
      if (b[p] == 0x23 &&
          p + 2 < b.length &&
          _hex(b[p + 1]) >= 0 &&
          _hex(b[p + 2]) >= 0) {
        out.add(_hex(b[p + 1]) * 16 + _hex(b[p + 2]));
        p += 3;
      } else {
        out.add(b[p++]);
      }
    }
    return _Name(String.fromCharCodes(out));
  }

  Uint8List _literal() {
    p++;
    final out = BytesBuilder();
    var depth = 1;
    while (p < b.length) {
      final c = b[p++];
      if (c == 0x5c) {
        if (p >= b.length) break;
        final e = b[p++];
        if (e >= 0x30 && e <= 0x37) {
          var v = e - 0x30;
          for (
            var i = 0;
            i < 2 && p < b.length && b[p] >= 0x30 && b[p] <= 0x37;
            i++
          ) {
            v = v * 8 + b[p++] - 0x30;
          }
          out.addByte(v & 0xff);
        } else if (e == 13) {
          if (p < b.length && b[p] == 10) p++;
        } else if (e != 10) {
          out.addByte(switch (e) {
            0x6e => 10,
            0x72 => 13,
            0x74 => 9,
            0x62 => 8,
            0x66 => 12,
            _ => e,
          });
        }
        continue;
      }
      if (c == 0x28) depth++;
      if (c == 0x29 && --depth == 0) break;
      out.addByte(c);
    }
    return out.takeBytes();
  }

  Uint8List _hexString() {
    p++;
    final out = BytesBuilder();
    var hi = -1;
    while (p < b.length && b[p] != 0x3e) {
      final h = _hex(b[p++]);
      if (h < 0) continue;
      if (hi < 0) {
        hi = h;
      } else {
        out.addByte(hi * 16 + h);
        hi = -1;
      }
    }
    p++;
    if (hi >= 0) out.addByte(hi * 16);
    return out.takeBytes();
  }

  Map<String, Object?> _dict(bool refs) {
    final out = <String, Object?>{};
    while (true) {
      skip();
      if (p >= b.length) return out;
      if (b[p] == 0x3e) {
        p += p + 1 < b.length && b[p + 1] == 0x3e ? 2 : 1;
        return out;
      }
      if (b[p] != 0x2f) {
        final at = p;
        next(refs: refs);
        if (p == at) p++;
        continue;
      }
      final k = _name().v;
      skip();
      if (p < b.length && b[p] == 0x3e && b[p - 1] != 0x3c) {
        out[k] = null;
        continue;
      }
      out[k] = next(refs: refs);
    }
  }
}

// ---------------------------------------------------------------- berkas

class _Pdf {
  _Pdf(this.b, String password) {
    if (_find('%PDF', 0) < 0) {
      throw const PdfUnreadable('Berkas ini bukan PDF.');
    }
    _scan();
    final enc = val(_trailer['Encrypt']);
    if (enc is Map<String, Object?>) {
      final id = val(_trailer['ID']);
      final first = id is List && id.isNotEmpty ? val(id.first) : null;
      _crypt = _Crypt.open(
        {for (final e in enc.entries) e.key: val(e.value)},
        first is Uint8List ? first : Uint8List(0),
        password,
        val,
      );
    }
    _unpack();
  }

  final Uint8List b;
  final _objects = <int, Object?>{};
  final _pos = <int, int>{};
  final _trailer = <String, Object?>{};
  final _opened = <_Stream, Uint8List>{};
  final _owner = <_Stream, (int, int)>{};
  _Crypt? _crypt;

  int _find(String s, int from) {
    final n = s.length;
    final first = s.codeUnitAt(0);
    outer:
    for (var i = from; i + n <= b.length; i++) {
      if (b[i] != first) continue;
      for (var k = 1; k < n; k++) {
        if (b[i + k] != s.codeUnitAt(k)) continue outer;
      }
      return i;
    }
    return -1;
  }

  /// Daftar objek dibaca langsung dari isi berkas, bukan dari tabel xref:
  /// lebih tahan terhadap berkas yang tabelnya rusak atau ditambah belakangan.
  void _scan() {
    // Letak semua "n g obj", untuk /Length yang menunjuk objek lain.
    final starts = <int, int>{};
    var i = 0;
    while ((i = _find('obj', i)) >= 0) {
      final h = _header(i);
      if (h != null) starts[h.$1] = i + 3;
      i += 3;
    }
    i = 0;
    while (i < b.length) {
      final o = _find('obj', i);
      final t = _find('trailer', i);
      if (t >= 0 && (o < 0 || t < o)) {
        final d = _Lexer(b, t + 7).next();
        if (d is Map<String, Object?>) _addTrailer(d);
        i = t + 7;
        continue;
      }
      if (o < 0) break;
      final h = _header(o);
      if (h == null) {
        i = o + 3;
        continue;
      }
      final lx = _Lexer(b, o + 3);
      Object? v = lx.next();
      i = lx.p;
      if (v is Map<String, Object?>) {
        lx.skip();
        if (_at(lx.p, 'stream')) {
          var s = lx.p + 6;
          if (s < b.length && b[s] == 13) s++;
          if (s < b.length && b[s] == 10) s++;
          var len = v['Length'];
          if (len is _Ref) {
            final at = starts[len.n];
            len = at == null ? null : _Lexer(b, at).next(refs: false);
          }
          var e = -1;
          if (len is int && len >= 0 && s + len <= b.length) {
            final after = _Lexer(b, s + len)..skip();
            if (_at(after.p, 'endstream')) e = s + len;
          }
          if (e < 0) {
            e = _find('endstream', s);
            if (e < 0) e = b.length;
          }
          final st = _Stream(v, Uint8List.sublistView(b, s, e));
          _owner[st] = h;
          if (_nameOf(v['Type']) == 'XRef') _addTrailer(v);
          v = st;
          i = e;
        }
      }
      _objects[h.$1] = v;
      _pos[h.$1] = o;
      if (i <= o) i = o + 3;
    }
    if (_objects.isEmpty) {
      throw const PdfUnreadable('Berkas PDF ini rusak atau kosong.');
    }
  }

  bool _at(int p, String s) {
    if (p + s.length > b.length) return false;
    for (var k = 0; k < s.length; k++) {
      if (b[p + k] != s.codeUnitAt(k)) return false;
    }
    return true;
  }

  /// Nomor dan generasi sebelum kata "obj" di [o].
  (int, int)? _header(int o) {
    var p = o - 1;
    int? number() {
      while (p >= 0 && _space(b[p])) {
        p--;
      }
      final to = p + 1;
      while (p >= 0 && _digit(b[p]) && to - p <= 10) {
        p--;
      }
      return to == p + 1 ? null : int.parse(String.fromCharCodes(b, p + 1, to));
    }

    final g = number();
    if (g == null || p < 0 || !_space(b[p])) return null;
    final n = number();
    return n == null ? null : (n, g);
  }

  void _addTrailer(Map<String, Object?> d) {
    for (final k in const ['Root', 'Encrypt', 'ID']) {
      if (d[k] != null) _trailer[k] = d[k];
    }
  }

  /// Mengeluarkan objek yang dipadatkan di dalam ObjStm.
  void _unpack() {
    final packs = [
      for (final e in _objects.entries)
        if (e.value case final _Stream s
            when _nameOf(s.dict['Type']) == 'ObjStm')
          (_pos[e.key]!, s),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    for (final (at, s) in packs) {
      final data = open(s);
      final n = val(s.dict['N']), first = val(s.dict['First']);
      if (n is! int || first is! int) continue;
      final head = _Lexer(data);
      for (var k = 0; k < n; k++) {
        final id = head.next(refs: false), off = head.next(refs: false);
        if (id is! int || off is! int) break;
        if ((_pos[id] ?? -1) > at || first + off >= data.length) continue;
        _objects[id] = _Lexer(data, first + off).next();
        _pos[id] = at;
      }
    }
  }

  Object? val(Object? v) {
    for (var k = 0; v is _Ref && k < 20; k++) {
      v = _objects[v.n];
    }
    return v is _Ref ? null : v;
  }

  static String? _nameOf(Object? v) => v is _Name ? v.v : null;

  Map<String, Object?> dict(Object? v) {
    v = val(v);
    return v is Map<String, Object?>
        ? v
        : (v is _Stream ? v.dict : const <String, Object?>{});
  }

  /// Isi stream setelah dibuka kuncinya dan didekompresi.
  Uint8List open(_Stream s) => _opened.putIfAbsent(s, () {
    var data = s.raw;
    final c = _crypt, own = _owner[s];
    if (c != null && own != null && _nameOf(s.dict['Type']) != 'XRef') {
      data = c.decrypt(data, own.$1, own.$2);
    }
    final f = val(s.dict['Filter']);
    final p = val(s.dict['DecodeParms']);
    final filters = f is List ? f.map(val).toList() : [?f];
    for (var i = 0; i < filters.length; i++) {
      final parms = dict(p is List ? (i < p.length ? p[i] : null) : p);
      try {
        data = switch (_nameOf(filters[i])) {
          'FlateDecode' || 'Fl' => _predict(
            Uint8List.fromList(const ZLibDecoder().decodeBytes(data)),
            parms,
          ),
          'LZWDecode' || 'LZW' => _predict(_lzw(data, parms), parms),
          'ASCII85Decode' || 'A85' => _ascii85(data),
          'ASCIIHexDecode' || 'AHx' => _Lexer(
            Uint8List.fromList([0x3c, ...data, 0x3e]),
          )._hexString(),
          _ => Uint8List(0), // gambar
        };
      } catch (_) {
        return Uint8List(0);
      }
    }
    return data;
  });

  Uint8List _predict(Uint8List d, Map<String, Object?> parms) {
    final kind = val(parms['Predictor']);
    if (kind is! int || kind < 10) return d;
    int n(String k, int def) => switch (val(parms[k])) {
      final int v => v,
      _ => def,
    };
    final bpp = math.max(1, n('Colors', 1) * n('BitsPerComponent', 8) ~/ 8);
    final w =
        (n('Columns', 1) * n('Colors', 1) * n('BitsPerComponent', 8) + 7) ~/ 8;
    final rows = d.length ~/ (w + 1);
    final out = Uint8List(rows * w);
    for (var r = 0; r < rows; r++) {
      final t = d[r * (w + 1)];
      for (var x = 0; x < w; x++) {
        final o = r * w + x;
        final a = x >= bpp ? out[o - bpp] : 0;
        final u = r > 0 ? out[o - w] : 0;
        final c = x >= bpp && r > 0 ? out[o - w - bpp] : 0;
        final add = switch (t) {
          1 => a,
          2 => u,
          3 => (a + u) >> 1,
          4 => () {
            final q = a + u - c;
            final pa = (q - a).abs(), pb = (q - u).abs(), pc = (q - c).abs();
            return pa <= pb && pa <= pc ? a : (pb <= pc ? u : c);
          }(),
          _ => 0,
        };
        out[o] = (d[r * (w + 1) + 1 + x] + add) & 0xff;
      }
    }
    return out;
  }

  Uint8List _lzw(Uint8List d, Map<String, Object?> parms) {
    final early = val(parms['EarlyChange']) == 0 ? 0 : 1;
    final out = BytesBuilder();
    var table = <List<int>>[];
    void reset() => table = [
      for (var i = 0; i < 256; i++) [i],
      const [],
      const [],
    ];
    reset();
    var bits = 9, acc = 0, have = 0;
    List<int>? prev;
    for (final x in d) {
      acc = ((acc << 8) | x) & 0xffffff;
      have += 8;
      if (have < bits) continue;
      have -= bits;
      final code = (acc >> have) & ((1 << bits) - 1);
      if (code == 256) {
        reset();
        bits = 9;
        prev = null;
        continue;
      }
      if (code == 257) break;
      final p = prev;
      if (p == null) {
        prev = table[code];
      } else {
        final cur = code < table.length ? table[code] : [...p, p.first];
        table.add([...p, cur.first]);
        prev = cur;
      }
      out.add(prev);
      final n = table.length + early;
      bits = n >= 2048 ? 12 : (n >= 1024 ? 11 : (n >= 512 ? 10 : 9));
    }
    return out.takeBytes();
  }

  static Uint8List _ascii85(Uint8List d) {
    final out = BytesBuilder();
    final g = <int>[];
    void flush() {
      if (g.length < 2) return;
      final n = g.length;
      while (g.length < 5) {
        g.add(84);
      }
      final v = g.fold(0, (a, x) => a * 85 + x);
      for (var k = 0; k < n - 1; k++) {
        out.addByte((v ~/ const [16777216, 65536, 256, 1][k]) & 0xff);
      }
      g.clear();
    }

    for (final c in d) {
      if (c == 0x7e) break;
      if (c == 0x7a && g.isEmpty) {
        out.add(const [0, 0, 0, 0]);
      } else if (c >= 0x21 && c <= 0x75) {
        g.add(c - 0x21);
        if (g.length == 5) flush();
      }
    }
    flush();
    return out.takeBytes();
  }

  // -------------------------------------------------------------- halaman

  List<List<PdfWord>> pages() {
    final out = <List<PdfWord>>[];
    final seen = <Object>{};
    void walk(Object? node, Map<String, Object?> inherited) {
      final d = val(node);
      if (d is! Map<String, Object?> || !seen.add(d)) return;
      final all = {...inherited};
      for (final k in const ['Resources', 'MediaBox', 'Rotate']) {
        if (d[k] != null) all[k] = d[k];
      }
      final kids = val(d['Kids']);
      if (kids is List) {
        for (final k in kids) {
          walk(k, all);
        }
      } else if (d['Contents'] != null || _nameOf(d['Type']) == 'Page') {
        out.add(_page(d, all));
      }
    }

    walk(dict(_trailer['Root'])['Pages'], const {});
    if (out.isEmpty) {
      // Tanpa daftar halaman: pakai urutan nomor objek.
      for (final k in _objects.keys.toList()..sort()) {
        final d = _objects[k];
        if (d is Map<String, Object?> && _nameOf(d['Type']) == 'Page') {
          walk(d, const {});
        }
      }
    }
    return out;
  }

  List<PdfWord> _page(Map<String, Object?> d, Map<String, Object?> all) {
    final c = val(d['Contents']);
    final data = BytesBuilder();
    for (final s in c is List ? c.map(val) : [c]) {
      if (s is _Stream) data.add([...open(s), 10]);
    }
    final box = [
      for (final x in (val(all['MediaBox']) as List?) ?? const [])
        ((val(x) as num?) ?? 0).toDouble(),
    ];
    final x0 = box.length == 4 ? math.min(box[0], box[2]) : 0.0;
    final y0 = box.length == 4 ? math.min(box[1], box[3]) : 0.0;
    final w = box.length == 4 ? (box[2] - box[0]).abs() : 595.0;
    final h = box.length == 4 ? (box[3] - box[1]).abs() : 842.0;
    final turn = switch (val(all['Rotate'])) {
      final num v => (v.toInt() % 360 + 360) % 360,
      _ => 0,
    };
    // Koordinat hasil: x ke kanan dan y ke bawah, sesuai yang terlihat.
    final m = switch (turn) {
      90 => _M(0, 1, 1, 0, -y0, -x0),
      180 => _M(-1, 0, 0, 1, x0 + w, -y0),
      270 => _M(0, -1, -1, 0, y0 + h, x0 + w),
      _ => _M(1, 0, 0, -1, -x0, y0 + h),
    };
    final run = _Interp(this);
    run.run(data.takeBytes(), dict(all['Resources']), m, 0);
    return _words(run.out);
  }

  final _fonts = <Object, _Font>{};
  _Font font(Object? ref) {
    final d = dict(ref);
    return _fonts.putIfAbsent(d, () => _Font(this, d));
  }
}

/// Menyatukan potongan huruf yang bersebelahan menjadi kata.
List<PdfWord> _words(List<PdfWord> raw) {
  final list = raw.where((w) => w.text.trim().isNotEmpty).toList()
    ..sort((a, b) => a.y.compareTo(b.y));
  final out = <PdfWord>[];
  var i = 0;
  while (i < list.length) {
    // Satu baris: garis dasar berdekatan.
    final line = [list[i]];
    var j = i + 1;
    while (j < list.length &&
        list[j].y - line.first.y <= math.max(1.0, line.first.size * .3)) {
      line.add(list[j++]);
    }
    i = j;
    line.sort((a, b) => a.x0.compareTo(b.x0));
    final y = line.first.y;
    PdfWord? cur;
    for (final w in line) {
      final c = cur;
      if (c == null) {
        cur = w;
      } else if (w.text == c.text && (w.x0 - c.x0).abs() < w.size * .12) {
        continue; // tebal palsu: huruf yang sama dicetak dua kali
      } else if (w.x0 - c.x1 < math.max(w.size, c.size) * .14 && w.x0 >= c.x0) {
        cur = PdfWord(
          c.text + w.text,
          c.x0,
          math.max(c.x1, w.x1),
          y,
          math.max(c.size, w.size),
        );
      } else {
        out.add(c);
        cur = PdfWord(w.text, w.x0, w.x1, y, w.size);
      }
    }
    if (cur != null) out.add(cur);
  }
  return out;
}

// ---------------------------------------------------------------- isi halaman

class _M {
  const _M(this.a, this.b, this.c, this.d, this.e, this.f);
  final double a, b, c, d, e, f;
  static const one = _M(1, 0, 0, 1, 0, 0);

  /// this lalu [m].
  _M then(_M m) => _M(
    a * m.a + b * m.c,
    a * m.b + b * m.d,
    c * m.a + d * m.c,
    c * m.b + d * m.d,
    e * m.a + f * m.c + m.e,
    e * m.b + f * m.d + m.f,
  );
}

class _State {
  _State(this.ctm);
  _M ctm;
  _Font? font;
  double size = 0, tc = 0, tw = 0, tz = 1, tl = 0, rise = 0;
  _State copy() => _State(ctm)
    ..font = font
    ..size = size
    ..tc = tc
    ..tw = tw
    ..tz = tz
    ..tl = tl
    ..rise = rise;
}

class _Interp {
  _Interp(this.pdf);
  final _Pdf pdf;
  final out = <PdfWord>[];

  void run(Uint8List data, Map<String, Object?> res, _M ctm, int depth) {
    if (depth > 8) return;
    final lx = _Lexer(data);
    final stack = <_State>[];
    var s = _State(ctm);
    var tm = _M.one, line = _M.one;
    final args = <Object?>[];
    double n(int i) =>
        i < args.length && args[i] is num ? (args[i]! as num).toDouble() : 0;
    final fonts = pdf.dict(res['Font']), forms = pdf.dict(res['XObject']);

    void move(double x, double y) =>
        tm = line = _M(1, 0, 0, 1, x, y).then(line);

    void show(Uint8List text) {
      final f = s.font;
      if (f == null) return;
      final buf = StringBuffer();
      double? from;
      var to = 0.0, y = 0.0, size = 0.0;
      void flush() {
        final a = from;
        if (a != null && buf.isNotEmpty) {
          out.add(PdfWord('$buf', math.min(a, to), math.max(a, to), y, size));
        }
        buf.clear();
        from = null;
      }

      for (final (code, len) in f.codes(text)) {
        final ch = f.text(code);
        final w =
            (f.width(code) * s.size +
                s.tc +
                (len == 1 && code == 32 ? s.tw : 0)) *
            s.tz;
        final m = _M(
          s.size * s.tz,
          0,
          0,
          s.size,
          0,
          s.rise,
        ).then(tm).then(s.ctm);
        if (ch.trim().isEmpty) {
          flush();
        } else {
          // Tulisan tegak (nomor halaman di tepi) diabaikan.
          if (m.b.abs() > m.a.abs()) {
            tm = _M(1, 0, 0, 1, w, 0).then(tm);
            continue;
          }
          from ??= m.e;
          y = m.f;
          size = m.d.abs();
          to = m.e + f.width(code) * m.a;
          buf.write(ch);
        }
        tm = _M(1, 0, 0, 1, w, 0).then(tm);
      }
      flush();
    }

    while (true) {
      final v = lx.next(refs: false);
      if (v is _End) break;
      if (v is! _Op) {
        args.add(v);
        continue;
      }
      switch (v.v) {
        case 'q':
          stack.add(s.copy());
        case 'Q':
          if (stack.isNotEmpty) s = stack.removeLast();
        case 'cm':
          s.ctm = _M(n(0), n(1), n(2), n(3), n(4), n(5)).then(s.ctm);
        case 'BT':
          tm = line = _M.one;
        case 'Tf':
          if (args.isNotEmpty && args.first is _Name) {
            final ref = fonts[(args.first! as _Name).v];
            s.font = ref == null ? null : pdf.font(ref);
          }
          s.size = n(1);
        case 'Td':
          move(n(0), n(1));
        case 'TD':
          s.tl = -n(1);
          move(n(0), n(1));
        case 'Tm':
          tm = line = _M(n(0), n(1), n(2), n(3), n(4), n(5));
        case 'T*':
          move(0, -s.tl);
        case 'Tc':
          s.tc = n(0);
        case 'Tw':
          s.tw = n(0);
        case 'Tz':
          s.tz = n(0) / 100;
        case 'TL':
          s.tl = n(0);
        case 'Ts':
          s.rise = n(0);
        case 'Tj':
          if (args.lastOrNull case final Uint8List t) show(t);
        case "'":
          move(0, -s.tl);
          if (args.lastOrNull case final Uint8List t) show(t);
        case '"':
          s.tw = n(0);
          s.tc = n(1);
          move(0, -s.tl);
          if (args.lastOrNull case final Uint8List t) show(t);
        case 'TJ':
          for (final x
              in args.lastOrNull is List ? args.last! as List : const []) {
            if (x is Uint8List) {
              show(x);
            } else if (x is num) {
              tm = _M(1, 0, 0, 1, -x / 1000 * s.size * s.tz, 0).then(tm);
            }
          }
        case 'Do':
          final f = args.isNotEmpty && args.first is _Name
              ? pdf.val(forms[(args.first! as _Name).v])
              : null;
          if (f is _Stream &&
              _Pdf._nameOf(pdf.val(f.dict['Subtype'])) == 'Form') {
            final m = pdf.val(f.dict['Matrix']);
            final k = [
              for (final x in m is List ? m : const [1, 0, 0, 1, 0, 0])
                ((pdf.val(x) as num?) ?? 0).toDouble(),
            ];
            run(
              pdf.open(f),
              f.dict['Resources'] == null ? res : pdf.dict(f.dict['Resources']),
              (k.length == 6 ? _M(k[0], k[1], k[2], k[3], k[4], k[5]) : _M.one)
                  .then(s.ctm),
              depth + 1,
            );
          }
        case 'BI':
          // Gambar sebaris: lompat ke "EI" yang diapit spasi.
          var p = lx.p;
          while (p + 3 < data.length &&
              !(_space(data[p]) &&
                  data[p + 1] == 0x45 &&
                  data[p + 2] == 0x49 &&
                  _space(data[p + 3]))) {
            p++;
          }
          lx.p = math.min(p + 3, data.length);
      }
      args.clear();
    }
  }
}

// ---------------------------------------------------------------- fon

class _Font {
  _Font(this.pdf, Map<String, Object?> d) {
    wide = _Pdf._nameOf(pdf.val(d['Subtype'])) == 'Type0';
    final tu = pdf.val(d['ToUnicode']);
    if (tu is _Stream) _cmap(pdf.open(tu));
    if (wide) {
      final kids = pdf.val(d['DescendantFonts']);
      final kid = pdf.dict(kids is List && kids.isNotEmpty ? kids.first : kids);
      final dw = pdf.val(kid['DW']);
      _missing = (dw is num ? dw.toDouble() : 1000) / 1000;
      final w = pdf.val(kid['W']);
      if (w is List) {
        for (var i = 0; i + 1 < w.length;) {
          final a = pdf.val(w[i]), b = pdf.val(w[i + 1]);
          if (a is! num) break;
          if (b is List) {
            for (var k = 0; k < b.length; k++) {
              final v = pdf.val(b[k]);
              if (v is num) _widths[a.toInt() + k] = v / 1000;
            }
            i += 2;
          } else {
            final v = i + 2 < w.length ? pdf.val(w[i + 2]) : null;
            if (b is! num || v is! num) break;
            for (var c = a.toInt(); c <= b && c < 65536; c++) {
              _widths[c] = v / 1000;
            }
            i += 3;
          }
        }
      }
      return;
    }
    // Fon Type3 memakai satuan sendiri untuk lebar huruf.
    final fm = pdf.val(d['FontMatrix']);
    final unit = fm is List && fm.isNotEmpty && pdf.val(fm.first) is num
        ? (pdf.val(fm.first)! as num).toDouble().abs()
        : .001;
    final base = _Pdf._nameOf(pdf.val(d['BaseFont'])) ?? '';
    final first = pdf.val(d['FirstChar']), w = pdf.val(d['Widths']);
    if (first is num && w is List) {
      for (var k = 0; k < w.length; k++) {
        final v = pdf.val(w[k]);
        if (v is num) _widths[first.toInt() + k] = v * unit;
      }
      final mw = pdf.val(pdf.dict(d['FontDescriptor'])['MissingWidth']);
      _missing = mw is num ? mw * unit : 0;
    } else if (base.contains('Courier')) {
      _missing = .6;
    } else {
      _missing = .556;
      for (var k = 0; k < _helvetica.length; k++) {
        _widths[32 + k] = _helvetica[k] / 1000;
      }
    }
    final enc = pdf.val(d['Encoding']);
    if (enc is Map<String, Object?>) {
      final diff = pdf.val(enc['Differences']);
      var at = 0;
      for (final x in diff is List ? diff : const []) {
        final v = pdf.val(x);
        if (v is num) {
          at = v.toInt();
        } else if (v is _Name) {
          final ch = _glyph(v.v);
          if (ch != null) _names[at] = ch;
          at++;
        }
      }
    }
  }

  final _Pdf pdf;
  late final bool wide;
  final _uni = <int, String>{};
  final _names = <int, String>{};
  final _widths = <int, double>{};
  double _missing = 0;

  double width(int code) => _widths[code] ?? _missing;

  Iterable<(int, int)> codes(Uint8List t) sync* {
    if (!wide) {
      for (final c in t) {
        yield (c, 1);
      }
    } else {
      for (var i = 0; i + 1 < t.length; i += 2) {
        yield (t[i] << 8 | t[i + 1], 2);
      }
    }
  }

  String text(int code) {
    final u = _uni[code];
    if (u != null) return u == '\u0000' ? '' : u;
    if (wide) return '';
    return _names[code] ??
        (code < 32
            ? ''
            : code < 128 || code > 159
            ? String.fromCharCode(code)
            : _winAnsi[code] ?? '');
  }

  void _cmap(Uint8List data) {
    final lx = _Lexer(data);
    final args = <Object?>[];
    int code(Object? v) =>
        v is Uint8List ? v.fold(0, (a, x) => a << 8 | x) : -1;
    String str(Uint8List v) {
      if (v.length == 1) return String.fromCharCode(v[0]);
      return String.fromCharCodes([
        for (var i = 0; i + 1 < v.length; i += 2) v[i] << 8 | v[i + 1],
      ]);
    }

    while (true) {
      final v = lx.next(refs: false);
      if (v is _End) break;
      if (v is! _Op) {
        args.add(v);
        continue;
      }
      if (v.v == 'endbfchar') {
        for (var i = 0; i + 1 < args.length; i += 2) {
          if (args[i + 1] case final Uint8List t) _uni[code(args[i])] = str(t);
        }
      } else if (v.v == 'endbfrange') {
        for (var i = 0; i + 2 < args.length; i += 3) {
          final a = code(args[i]), b = code(args[i + 1]), t = args[i + 2];
          if (a < 0 || b - a > 65535) continue;
          for (var c = a; c <= b; c++) {
            // Uint8List juga sebuah List, jadi string diperiksa lebih dulu.
            if (t is List && t is! Uint8List) {
              if (c - a < t.length && t[c - a] is Uint8List) {
                _uni[c] = str(t[c - a] as Uint8List);
              }
            } else if (t is Uint8List && t.isNotEmpty) {
              final u = str(t);
              if (u.isEmpty) continue;
              _uni[c] =
                  u.substring(0, u.length - 1) +
                  String.fromCharCode(
                    (u.codeUnitAt(u.length - 1) + c - a) & 0xffff,
                  );
            }
          }
        }
      }
      args.clear();
    }
  }
}

String? _glyph(String n) {
  if (n.length == 1) return n;
  final dot = n.indexOf('.');
  if (dot > 0) return _glyph(n.substring(0, dot));
  final uni = RegExp(r'^(?:uni|u)([0-9A-Fa-f]{4,6})$').firstMatch(n);
  if (uni != null) {
    final v = int.parse(uni[1]!, radix: 16);
    return v <= 0x10ffff ? String.fromCharCode(v) : null;
  }
  return _glyphNames[n];
}

const _glyphNames = {
  'space': ' ',
  'nbspace': ' ',
  'exclam': '!',
  'quotedbl': '"',
  'numbersign': '#',
  'dollar': r'$',
  'percent': '%',
  'ampersand': '&',
  'quotesingle': "'",
  'quoteright': "'",
  'quoteleft': "'",
  'parenleft': '(',
  'parenright': ')',
  'asterisk': '*',
  'plus': '+',
  'comma': ',',
  'hyphen': '-',
  'minus': '-',
  'endash': '-',
  'emdash': '-',
  'period': '.',
  'slash': '/',
  'zero': '0',
  'one': '1',
  'two': '2',
  'three': '3',
  'four': '4',
  'five': '5',
  'six': '6',
  'seven': '7',
  'eight': '8',
  'nine': '9',
  'colon': ':',
  'semicolon': ';',
  'less': '<',
  'equal': '=',
  'greater': '>',
  'question': '?',
  'at': '@',
  'bracketleft': '[',
  'backslash': r'\',
  'bracketright': ']',
  'asciicircum': '^',
  'underscore': '_',
  'grave': '`',
  'braceleft': '{',
  'bar': '|',
  'braceright': '}',
  'asciitilde': '~',
  'bullet': '•',
  'fi': 'fi',
  'fl': 'fl',
};

const _winAnsi = {
  133: '…',
  145: "'",
  146: "'",
  147: '"',
  148: '"',
  149: '•',
  150: '-',
  151: '-',
};

/// Lebar huruf Helvetica (kode 32 sampai 126), untuk fon baku tanpa daftar
/// lebar.
const _helvetica = [
  278, 278, 355, 556, 556, 889, 667, 191, 333, 333, 389, 584, 278, 333, 278, //
  278, 556, 556, 556, 556, 556, 556, 556, 556, 556, 556, 278, 278, 584, 584,
  584, 556, 1015, 667, 667, 722, 722, 667, 611, 778, 722, 278, 500, 667, 556,
  833, 722, 778, 667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 278,
  278, 278, 469, 556, 333, 556, 556, 500, 556, 556, 278, 556, 556, 222, 222,
  500, 222, 833, 556, 556, 556, 556, 333, 500, 278, 556, 500, 722, 500, 500,
  500, 334, 260, 334, 584,
];

// ---------------------------------------------------------------- kunci

class _Crypt {
  _Crypt(this.key, this.method);
  final Uint8List key;

  /// 'V2' (RC4), 'AESV2', 'AESV3', atau 'None'.
  final String method;

  static const _pad = [
    0x28, 0xBF, 0x4E, 0x5E, 0x4E, 0x75, 0x8A, 0x41, 0x64, 0x00, 0x4E, //
    0x56, 0xFF, 0xFA, 0x01, 0x08, 0x2E, 0x2E, 0x00, 0xB6, 0xD0, 0x68, 0x3E,
    0x80, 0x2F, 0x0C, 0xA9, 0xFE, 0x64, 0x53, 0x69, 0x7A,
  ];

  static _Crypt open(
    Map<String, Object?> d,
    Uint8List id,
    String password,
    Object? Function(Object?) val,
  ) {
    int n(String k, int def) => switch (d[k]) {
      final int v => v,
      _ => def,
    };
    final v = n('V', 0), r = n('R', 2);
    final o = d['O'], u = d['U'];
    if (_Pdf._nameOf(d['Filter']) != 'Standard' ||
        o is! Uint8List ||
        u is! Uint8List ||
        v < 1 ||
        v == 3 ||
        v > 5) {
      throw const PdfUnreadable('Jenis kunci PDF ini belum didukung.');
    }
    var method = 'V2';
    if (v >= 4) {
      final name = _Pdf._nameOf(d['StmF']) ?? 'Identity';
      final cf = val(d['CF']);
      final f = cf is Map<String, Object?> ? val(cf[name]) : null;
      method = name == 'Identity' || f is! Map<String, Object?>
          ? 'None'
          : _Pdf._nameOf(val(f['CFM'])) ?? 'None';
    }
    for (final pw in {'', password}) {
      final key = v == 5
          ? _key5(d, o, u, r, pw)
          : _key4(
              o,
              u,
              id,
              pw,
              r,
              n('P', 0),
              v == 1 ? 5 : (v == 4 ? 16 : n('Length', 40) ~/ 8),
              d['EncryptMetadata'] != false,
            );
      if (key != null) return _Crypt(key, method);
    }
    throw PdfLocked(wrong: password.isNotEmpty);
  }

  static Uint8List _md5(List<int> x) =>
      Uint8List.fromList(hash.md5.convert(x).bytes);

  static Uint8List? _key4(
    Uint8List o,
    Uint8List u,
    Uint8List id,
    String pw,
    int r,
    int p,
    int len,
    bool meta,
  ) {
    List<int> padded(List<int> x) => [...x, ..._pad].sublist(0, 32);
    Uint8List? asUser(List<int> user) {
      var k = _md5([
        ...padded(user),
        ...o.take(32),
        p & 0xff,
        (p >> 8) & 0xff,
        (p >> 16) & 0xff,
        (p >> 24) & 0xff,
        ...id,
        if (r >= 4 && !meta) ...const [0xff, 0xff, 0xff, 0xff],
      ]);
      if (r >= 3) {
        for (var i = 0; i < 50; i++) {
          k = _md5(k.sublist(0, len));
        }
      }
      k = k.sublist(0, len);
      if (r == 2) {
        return _same(_rc4(k, Uint8List.fromList(_pad)), u, 32) ? k : null;
      }
      var x = _rc4(k, _md5([..._pad, ...id]));
      for (var i = 1; i < 20; i++) {
        x = _rc4(Uint8List.fromList([for (final b in k) b ^ i]), x);
      }
      return _same(x, u, 16) ? k : null;
    }

    final raw = [for (final c in pw.codeUnits) c & 0xff];
    final k = asUser(raw);
    if (k != null) return k;
    // Barangkali itu kata sandi pemilik: darinya didapat kata sandi pengguna.
    var ok = _md5(padded(raw));
    if (r >= 3) {
      for (var i = 0; i < 50; i++) {
        ok = _md5(ok.sublist(0, len));
      }
    }
    ok = ok.sublist(0, len);
    var x = Uint8List.fromList(o.take(32).toList());
    for (var i = r == 2 ? 0 : 19; i >= 0; i--) {
      x = _rc4(Uint8List.fromList([for (final b in ok) b ^ i]), x);
    }
    return asUser(x);
  }

  static Uint8List? _key5(
    Map<String, Object?> d,
    Uint8List o,
    Uint8List u,
    int r,
    String pw,
  ) {
    final oe = d['OE'], ue = d['UE'];
    if (oe is! Uint8List ||
        ue is! Uint8List ||
        o.length < 48 ||
        u.length < 48 ||
        oe.length < 32 ||
        ue.length < 32) {
      return null;
    }
    var p = utf8.encode(pw);
    if (p.length > 127) p = p.sublist(0, 127);
    Uint8List h(List<int> salt, List<int> extra) => r < 6
        ? Uint8List.fromList(
            hash.sha256.convert([...p, ...salt, ...extra]).bytes,
          )
        : _hash6(p, salt, extra);
    final owner = u.sublist(0, 48);
    final (inter, wrapped) = _same(h(u.sublist(32, 40), const []), u, 32)
        ? (h(u.sublist(40, 48), const []), ue)
        : _same(h(o.sublist(32, 40), owner), o, 32)
        ? (h(o.sublist(40, 48), owner), oe)
        : (null, ue);
    if (inter == null) return null;
    return _Aes(inter)
        .cbcDecrypt(Uint8List.fromList(wrapped.sublist(0, 32)), Uint8List(16));
  }

  /// Hash bertahap PDF 2.0 (ISO 32000-2, algoritme 2.B).
  static Uint8List _hash6(List<int> pw, List<int> salt, List<int> extra) {
    var k = hash.sha256.convert([...pw, ...salt, ...extra]).bytes;
    for (var i = 0; ; i++) {
      final one = [...pw, ...k, ...extra];
      final k1 = Uint8List(one.length * 64);
      for (var j = 0; j < 64; j++) {
        k1.setAll(j * one.length, one);
      }
      final e = _Aes(Uint8List.fromList(k.sublist(0, 16)))
          .cbcEncrypt(k1, Uint8List.fromList(k.sublist(16, 32)));
      final mod = e.take(16).fold(0, (a, x) => a + x) % 3;
      k = [hash.sha256, hash.sha384, hash.sha512][mod].convert(e).bytes;
      if (i >= 63 && e.last <= i - 31) break;
    }
    return Uint8List.fromList(k.sublist(0, 32));
  }

  static bool _same(Uint8List a, Uint8List b, int n) {
    if (a.length < n || b.length < n) return false;
    for (var i = 0; i < n; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Uint8List decrypt(Uint8List data, int n, int g) {
    if (method == 'None') return data;
    if (method == 'AESV3') return _aes(key, data);
    final k = _md5([
      ...key,
      n & 0xff,
      (n >> 8) & 0xff,
      (n >> 16) & 0xff,
      g & 0xff,
      (g >> 8) & 0xff,
      if (method == 'AESV2') ...const [0x73, 0x41, 0x6c, 0x54],
    ]).sublist(0, math.min(16, key.length + 5));
    return method == 'AESV2' ? _aes(k, data) : _rc4(k, data);
  }

  static Uint8List _aes(Uint8List k, Uint8List d) {
    final n = (d.length - 16) & ~15;
    if (n <= 0) return Uint8List(0);
    final x = _Aes(k).cbcDecrypt(
      Uint8List.sublistView(d, 16, 16 + n),
      Uint8List.sublistView(d, 0, 16),
    );
    final pad = x.last;
    return pad >= 1 && pad <= 16 ? x.sublist(0, x.length - pad) : x;
  }

  static Uint8List _rc4(Uint8List k, Uint8List d) {
    final s = List.generate(256, (i) => i);
    for (var i = 0, j = 0; i < 256; i++) {
      j = (j + s[i] + k[i % k.length]) & 0xff;
      final t = s[i];
      s[i] = s[j];
      s[j] = t;
    }
    final out = Uint8List(d.length);
    for (var n = 0, i = 0, j = 0; n < d.length; n++) {
      i = (i + 1) & 0xff;
      j = (j + s[i]) & 0xff;
      final t = s[i];
      s[i] = s[j];
      s[j] = t;
      out[n] = d[n] ^ s[(s[i] + s[j]) & 0xff];
    }
    return out;
  }
}

/// AES-CBC tanpa padding. Hanya untuk membuka PDF milik pengguna, bukan untuk
/// melindungi data aplikasi (itu memakai paket cryptography).
class _Aes {
  _Aes(Uint8List key) {
    final nk = key.length ~/ 4;
    rounds = nk + 6;
    w = Uint8List(16 * (rounds + 1))..setAll(0, key);
    var rcon = 1;
    for (var i = nk; i < 4 * (rounds + 1); i++) {
      var a = w[4 * i - 4],
          b = w[4 * i - 3],
          c = w[4 * i - 2],
          d = w[4 * i - 1];
      if (i % nk == 0) {
        final t = a;
        a = _s[b] ^ rcon;
        b = _s[c];
        c = _s[d];
        d = _s[t];
        rcon = _x2(rcon);
      } else if (nk > 6 && i % nk == 4) {
        a = _s[a];
        b = _s[b];
        c = _s[c];
        d = _s[d];
      }
      final q = 4 * (i - nk);
      w[4 * i] = w[q] ^ a;
      w[4 * i + 1] = w[q + 1] ^ b;
      w[4 * i + 2] = w[q + 2] ^ c;
      w[4 * i + 3] = w[q + 3] ^ d;
    }
  }

  late final int rounds;
  late final Uint8List w;

  static int _x2(int a) => ((a << 1) ^ (a & 0x80 != 0 ? 0x1b : 0)) & 0xff;
  static int _mul(int a, int b) {
    var r = 0;
    while (b > 0) {
      if (b & 1 != 0) r ^= a;
      a = _x2(a);
      b >>= 1;
    }
    return r;
  }

  static final Uint8List _s = () {
    final s = Uint8List(256);
    var p = 1, q = 1;
    do {
      p = p ^ _x2(p);
      q ^= (q << 1) & 0xff;
      q ^= (q << 2) & 0xff;
      q ^= (q << 4) & 0xff;
      if (q & 0x80 != 0) q ^= 0x09;
      int rot(int n) => ((q << n) | (q >> (8 - n))) & 0xff;
      s[p] = q ^ rot(1) ^ rot(2) ^ rot(3) ^ rot(4) ^ 0x63;
    } while (p != 1);
    s[0] = 0x63;
    return s;
  }();
  static final Uint8List _inv = () {
    final t = Uint8List(256);
    for (var i = 0; i < 256; i++) {
      t[_s[i]] = i;
    }
    return t;
  }();
  static Uint8List _table(int k) =>
      Uint8List.fromList([for (var i = 0; i < 256; i++) _mul(i, k)]);
  static final _m2 = _table(2),
      _m3 = _table(3),
      _m9 = _table(9),
      _m11 = _table(11),
      _m13 = _table(13),
      _m14 = _table(14);

  void _add(Uint8List s, int r) {
    for (var i = 0; i < 16; i++) {
      s[i] ^= w[16 * r + i];
    }
  }

  final _t = Uint8List(16);

  void _encrypt(Uint8List s) {
    _add(s, 0);
    for (var r = 1; r <= rounds; r++) {
      for (var i = 0; i < 16; i++) {
        _t[i] = _s[s[(i + 4 * (i % 4)) % 16]];
      }
      for (var c = 0; c < 16; c += 4) {
        final a = _t[c], b = _t[c + 1], d = _t[c + 2], e = _t[c + 3];
        if (r == rounds) {
          s[c] = a;
          s[c + 1] = b;
          s[c + 2] = d;
          s[c + 3] = e;
        } else {
          s[c] = _m2[a] ^ _m3[b] ^ d ^ e;
          s[c + 1] = a ^ _m2[b] ^ _m3[d] ^ e;
          s[c + 2] = a ^ b ^ _m2[d] ^ _m3[e];
          s[c + 3] = _m3[a] ^ b ^ d ^ _m2[e];
        }
      }
      _add(s, r);
    }
  }

  void _decrypt(Uint8List s) {
    _add(s, rounds);
    for (var r = rounds - 1; r >= 0; r--) {
      for (var i = 0; i < 16; i++) {
        _t[(i + 4 * (i % 4)) % 16] = _inv[s[i]];
      }
      s.setAll(0, _t);
      _add(s, r);
      if (r == 0) break;
      for (var c = 0; c < 16; c += 4) {
        final a = s[c], b = s[c + 1], d = s[c + 2], e = s[c + 3];
        s[c] = _m14[a] ^ _m11[b] ^ _m13[d] ^ _m9[e];
        s[c + 1] = _m9[a] ^ _m14[b] ^ _m11[d] ^ _m13[e];
        s[c + 2] = _m13[a] ^ _m9[b] ^ _m14[d] ^ _m11[e];
        s[c + 3] = _m11[a] ^ _m13[b] ^ _m9[d] ^ _m14[e];
      }
    }
  }

  Uint8List cbcEncrypt(Uint8List d, Uint8List iv) {
    final out = Uint8List(d.length);
    final s = Uint8List.fromList(iv);
    for (var p = 0; p + 16 <= d.length; p += 16) {
      for (var i = 0; i < 16; i++) {
        s[i] ^= d[p + i];
      }
      _encrypt(s);
      out.setAll(p, s);
    }
    return out;
  }

  Uint8List cbcDecrypt(Uint8List d, Uint8List iv) {
    final out = Uint8List(d.length);
    final s = Uint8List(16);
    for (var p = 0; p + 16 <= d.length; p += 16) {
      s.setRange(0, 16, d, p);
      _decrypt(s);
      for (var i = 0; i < 16; i++) {
        out[p + i] = s[i] ^ (p == 0 ? iv[i] : d[p - 16 + i]);
      }
    }
    return out;
  }
}
