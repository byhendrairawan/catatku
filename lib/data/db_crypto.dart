import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:sembast/sembast.dart';

/// Tanda format berkas database terenkripsi Catatku.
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
  codec: _AesCodec(SecretKeyData(base64Decode(keyB64))),
);

class _AesCodec extends Codec<Object?, String> {
  _AesCodec(SecretKeyData key)
    : encoder = _Enc(key),
      decoder = _Dec(key);
  @override
  final Converter<Object?, String> encoder;
  @override
  final Converter<String, Object?> decoder;
}

final _aes = DartAesGcm.with256bits();

class _Enc extends Converter<Object?, String> {
  _Enc(this.key);
  final SecretKeyData key;
  @override
  String convert(Object? input) {
    final box = _aes.encryptSync(
      utf8.encode(jsonEncode(input)),
      secretKeyData: key,
    );
    return base64Encode(box.concatenation());
  }
}

class _Dec extends Converter<String, Object?> {
  _Dec(this.key);
  final SecretKeyData key;
  @override
  Object? convert(String input) {
    final box = SecretBox.fromConcatenation(
      base64Decode(input),
      nonceLength: _aes.nonceLength,
      macLength: _aes.macAlgorithm.macLength,
      copy: false,
    );
    final plain = _aes.decryptSync(box, secretKeyData: key);
    return jsonDecode(utf8.decode(Uint8List.fromList(plain)));
  }
}
