import 'dart:typed_data';

/// AES-256-GCM untuk baris database (nonce 12 byte, tag 16 byte).
///
/// Hasilnya sama persis dengan `DartAesGcm` dari paket cryptography, tetapi
/// jadwal kunci AES dan tabel GHASH dihitung sekali per kunci, bukan diulang
/// bit demi bit untuk setiap baris. Membuka database berisi ribuan catatan jadi
/// jauh lebih cepat. Hanya untuk aplikasi (bilangan 64-bit), bukan web.
class FastGcm {
  FastGcm(List<int> key) {
    if (key.length != 32) throw ArgumentError('Kunci harus 32 byte');
    _expand(key);
    _block(0, 0, 0, 0);
    var hi = _out[0] << 32 | _out[1], lo = _out[2] << 32 | _out[3];
    // _hi/_lo[b] = b * H, bit paling kiri dari b adalah pangkat terendah.
    for (var i = 128; i > 0; i >>= 1) {
      _hi[i] = hi;
      _lo[i] = lo;
      final carry = lo & 1;
      lo = (lo >>> 1) | (hi << 63);
      hi = (hi >>> 1) ^ (carry * _r);
    }
    for (var i = 2; i < 256; i <<= 1) {
      for (var j = 1; j < i; j++) {
        _hi[i + j] = _hi[i] ^ _hi[j];
        _lo[i + j] = _lo[i] ^ _lo[j];
      }
    }
  }

  static const nonceLength = 12, macLength = 16;
  static const _r = 0xe1 << 56;

  /// Pengurangan untuk 8 bit yang terbuang saat menggeser satu byte.
  static final Int64List _red = () {
    final t = Int64List(256);
    for (var b = 0; b < 256; b++) {
      var hi = 0, lo = b;
      for (var k = 0; k < 8; k++) {
        final carry = lo & 1;
        lo = (lo >>> 1) | (hi << 63);
        hi = (hi >>> 1) ^ (carry * _r);
      }
      t[b] = hi;
    }
    return t;
  }();

  /// Kotak-S AES, dihitung dari definisinya (invers di GF(2^8) + afin).
  static final Uint8List _s = () {
    final s = Uint8List(256);
    var p = 1, q = 1;
    do {
      p = (p ^ (p << 1) ^ ((p & 0x80) != 0 ? 0x11b : 0)) & 0xff;
      q ^= q << 1;
      q ^= q << 2;
      q ^= q << 4;
      q &= 0xff;
      if ((q & 0x80) != 0) q ^= 0x09;
      final x = q | q << 8;
      s[p] = (q ^ x >> 7 ^ x >> 6 ^ x >> 5 ^ x >> 4 ^ 0x63) & 0xff;
    } while (p != 1);
    s[0] = 0x63;
    return s;
  }();

  /// SubBytes + MixColumns untuk satu byte pada tiap posisi kolom.
  static final List<Uint32List> _t = () {
    final t = [for (var k = 0; k < 4; k++) Uint32List(256)];
    for (var i = 0; i < 256; i++) {
      final a = _s[i], b = (a << 1 ^ ((a & 0x80) != 0 ? 0x11b : 0)) & 0xff;
      var w = b << 24 | a << 16 | a << 8 | (a ^ b);
      for (var k = 0; k < 4; k++) {
        t[k][i] = w;
        w = (w >>> 8 | w << 24) & 0xffffffff;
      }
    }
    return t;
  }();

  static const _rounds = 14;
  final _rk = Uint32List(4 * (_rounds + 1));

  /// Hasil [_block] terakhir (4 kata, big-endian).
  final _out = Uint32List(4);

  void _expand(List<int> key) {
    final s = _s, rk = _rk;
    int sub(int w) =>
        s[w >>> 24] << 24 |
        s[w >>> 16 & 0xff] << 16 |
        s[w >>> 8 & 0xff] << 8 |
        s[w & 0xff];
    for (var i = 0; i < 8; i++) {
      rk[i] =
          key[4 * i] << 24 |
          key[4 * i + 1] << 16 |
          key[4 * i + 2] << 8 |
          key[4 * i + 3];
    }
    var rcon = 1;
    for (var i = 8; i < rk.length; i++) {
      var w = rk[i - 1];
      if (i % 8 == 0) {
        w = sub((w << 8 | w >>> 24) & 0xffffffff) ^ rcon << 24;
        rcon <<= 1;
      } else if (i % 8 == 4) {
        w = sub(w);
      }
      rk[i] = rk[i - 8] ^ w;
    }
  }

  /// Mengenkripsi satu blok AES-256 ke [_out].
  void _block(int a, int b, int c, int d) {
    final rk = _rk, s = _s;
    final t0 = _t[0], t1 = _t[1], t2 = _t[2], t3 = _t[3];
    a ^= rk[0];
    b ^= rk[1];
    c ^= rk[2];
    d ^= rk[3];
    var k = 4;
    for (var r = 1; r < _rounds; r++, k += 4) {
      final e =
          t0[a >>> 24] ^
          t1[b >>> 16 & 0xff] ^
          t2[c >>> 8 & 0xff] ^
          t3[d & 0xff] ^
          rk[k];
      final f =
          t0[b >>> 24] ^
          t1[c >>> 16 & 0xff] ^
          t2[d >>> 8 & 0xff] ^
          t3[a & 0xff] ^
          rk[k + 1];
      final g =
          t0[c >>> 24] ^
          t1[d >>> 16 & 0xff] ^
          t2[a >>> 8 & 0xff] ^
          t3[b & 0xff] ^
          rk[k + 2];
      final h =
          t0[d >>> 24] ^
          t1[a >>> 16 & 0xff] ^
          t2[b >>> 8 & 0xff] ^
          t3[c & 0xff] ^
          rk[k + 3];
      a = e;
      b = f;
      c = g;
      d = h;
    }
    int last(int p, int q, int r, int t, int key) =>
        (s[p >>> 24] << 24 |
            s[q >>> 16 & 0xff] << 16 |
            s[r >>> 8 & 0xff] << 8 |
            s[t & 0xff]) ^
        key;
    _out[0] = last(a, b, c, d, rk[k]);
    _out[1] = last(b, c, d, a, rk[k + 1]);
    _out[2] = last(c, d, a, b, rk[k + 2]);
    _out[3] = last(d, a, b, c, rk[k + 3]);
  }

  final _hi = Int64List(256), _lo = Int64List(256);

  /// Tag GCM untuk [data] di antara [from] dan [to].
  Uint8List _tag(Uint8List nonce, Uint8List data, int from, int to) {
    final th = _hi, tl = _lo, red = _red;
    var yh = 0, yl = 0;
    void mul() {
      var zh = 0, zl = 0;
      for (var k = 0; k < 16; k++) {
        final src = k < 8 ? yl >>> (k * 8) : yh >>> ((k - 8) * 8);
        if (k > 0) {
          final out = zl & 0xff;
          zl = (zl >>> 8) | (zh << 56);
          zh = (zh >>> 8) ^ red[out];
        }
        final b = src & 0xff;
        zh ^= th[b];
        zl ^= tl[b];
      }
      yh = zh;
      yl = zl;
    }

    final view = ByteData.sublistView(data);
    var i = from;
    for (; i + 16 <= to; i += 16) {
      yh ^= view.getUint64(i);
      yl ^= view.getUint64(i + 8);
      mul();
    }
    if (i < to) {
      final last = Uint8List(16)..setRange(0, to - i, data, i);
      final lv = ByteData.sublistView(last);
      yh ^= lv.getUint64(0);
      yl ^= lv.getUint64(8);
      mul();
    }
    yl ^= (to - from) * 8;
    mul();

    final nv = ByteData.sublistView(nonce);
    _block(nv.getUint32(0), nv.getUint32(4), nv.getUint32(8), 1);
    final out = ByteData(16)
      ..setUint64(0, yh ^ (_out[0] << 32 | _out[1]))
      ..setUint64(8, yl ^ (_out[2] << 32 | _out[3]));
    return out.buffer.asUint8List();
  }

  /// CTR mulai dari hitungan 2 (hitungan 1 dipakai untuk tag).
  void _ctr(
    Uint8List nonce,
    Uint8List src,
    int from,
    int to,
    Uint8List dst,
    int at,
  ) {
    final nv = ByteData.sublistView(nonce);
    final a = nv.getUint32(0), b = nv.getUint32(4), c = nv.getUint32(8);
    final sv = ByteData.sublistView(src), dv = ByteData.sublistView(dst);
    var n = 2, i = from, o = at;
    for (; i + 16 <= to; i += 16, o += 16) {
      _block(a, b, c, n++);
      for (var k = 0; k < 4; k++) {
        dv.setUint32(o + 4 * k, sv.getUint32(i + 4 * k) ^ _out[k]);
      }
    }
    if (i < to) {
      _block(a, b, c, n);
      for (var k = 0; i < to; i++, o++, k++) {
        dst[o] = src[i] ^ (_out[k >> 2] >>> (24 - 8 * (k & 3)) & 0xff);
      }
    }
  }

  /// nonce + isi terenkripsi + tag.
  Uint8List encrypt(List<int> clear, List<int> nonce) {
    final n = Uint8List.fromList(nonce);
    assert(n.length == nonceLength);
    final src = clear is Uint8List ? clear : Uint8List.fromList(clear);
    final out = Uint8List(nonceLength + src.length + macLength)
      ..setRange(0, nonceLength, n);
    final end = nonceLength + src.length;
    _ctr(n, src, 0, src.length, out, nonceLength);
    out.setRange(end, end + macLength, _tag(n, out, nonceLength, end));
    return out;
  }

  /// Isi asli dari [box], atau null bila berkas berubah atau kuncinya salah.
  Uint8List? decrypt(Uint8List box) {
    final end = box.length - macLength;
    if (end < nonceLength) return null;
    final n = Uint8List.sublistView(box, 0, nonceLength);
    final tag = _tag(n, box, nonceLength, end);
    var diff = 0;
    for (var k = 0; k < macLength; k++) {
      diff |= tag[k] ^ box[end + k];
    }
    if (diff != 0) return null;
    final out = Uint8List(end - nonceLength);
    _ctr(n, box, nonceLength, end, out, 0);
    return out;
  }
}
