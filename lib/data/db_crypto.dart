import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:sembast/sembast.dart';

import 'fast_gcm.dart';

/// Tanda format berkas database terenkripsi Celengin.
const dbCodecSignature = 'catatku-aes256gcm-v1';

/// Kunci acak 256-bit (base64) untuk database di perangkat.
String newDbKey() {
  final r = Random.secure();
  return base64Encode(List<int>.generate(32, (_) => r.nextInt(256)));
}

/// Codec sembast yang mengenkripsi setiap baris dengan AES-256-GCM.
/// Setiap baris punya nonce acak sendiri; tag GCM memastikan berkas yang
/// diubah atau kunci yang salah langsung ketahuan (bukan data rusak diam-diam).
SembastCodec dbCodec(String keyB64) => SembastCodec(
  signature: dbCodecSignature,
  codec: _AesCodec(FastGcm(base64Decode(keyB64))),
);

class _AesCodec extends Codec<Object?, String> {
  _AesCodec(FastGcm aes) : encoder = _Enc(aes), decoder = _Dec(aes);
  @override
  final Converter<Object?, String> encoder;
  @override
  final Converter<String, Object?> decoder;
}

final _json = json.fuse(utf8);

class _Enc extends Converter<Object?, String> {
  _Enc(this.aes);
  final FastGcm aes;
  static final _random = Random.secure();
  @override
  String convert(Object? input) {
    final nonce = Uint8List(FastGcm.nonceLength);
    for (var i = 0; i < nonce.length; i++) {
      nonce[i] = _random.nextInt(256);
    }
    return base64Encode(aes.encrypt(_json.encode(input), nonce));
  }
}

class _Dec extends Converter<String, Object?> {
  _Dec(this.aes);
  final FastGcm aes;
  @override
  Object? convert(String input) {
    final plain = aes.decrypt(base64Decode(input));
    if (plain == null) throw SecretBoxAuthenticationError();
    return _json.decode(plain);
  }
}
