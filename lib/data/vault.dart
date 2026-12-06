import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

/// Enkripsi ujung-ke-ujung untuk sinkronisasi: kunci diturunkan dari kata sandi
/// sinkron (PBKDF2-HMAC-SHA256) dan setiap baris dienkripsi AES-256-GCM di
/// perangkat. Server hanya menyimpan teks acak.
class Vault {
  Vault._(this._key);
  final SecretKey _key;
  static final _aes = AesGcm.with256bits();
  static const iterations = 150000;
  static const _check = 'catatku-vault-ok';

  static String newSalt() {
    final r = Random.secure();
    return base64Encode(List.generate(16, (_) => r.nextInt(256)));
  }

  static Future<Vault> derive(
    String passphrase,
    String salt, {
    int rounds = iterations,
  }) async {
    final kdf = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: rounds,
      bits: 256,
    );
    final key = await kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(passphrase)),
      nonce: base64Decode(salt),
    );
    return Vault._(key);
  }

  /// Kunci mentah (disimpan lokal supaya tidak perlu mengetik ulang).
  Future<String> exportKey() async => base64Encode(await _key.extractBytes());

  static Vault fromKey(String b64) => Vault._(SecretKey(base64Decode(b64)));

  Future<String> encrypt(String plain) async {
    final box = await _aes.encrypt(utf8.encode(plain), secretKey: _key);
    return base64Encode(box.concatenation());
  }

  Future<String> decrypt(String blob) async {
    final box = SecretBox.fromConcatenation(
      base64Decode(blob),
      nonceLength: _aes.nonceLength,
      macLength: _aes.macAlgorithm.macLength,
    );
    return utf8.decode(await _aes.decrypt(box, secretKey: _key));
  }

  /// Penanda untuk memeriksa kata sandi di perangkat lain.
  Future<String> checkBlob() => encrypt(_check);

  Future<bool> verify(String blob) async {
    try {
      return await decrypt(blob) == _check;
    } catch (_) {
      return false;
    }
  }
}
