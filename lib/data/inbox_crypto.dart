import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// Kunci kotak masuk bot Telegram.
///
/// Pasangan kunci X25519 diturunkan dari kunci brankas sinkron (HKDF), jadi
/// semua perangkat yang sudah membuka brankas bisa membaca kotak masuk tanpa
/// bertukar kunci. Server hanya menerima kunci publiknya; bot mengenkripsi
/// setiap pesan dengan kunci sekali pakai (lihat
/// supabase/functions/telegram-bot/lib/seal.ts).
///
/// Format: 0x01 | kunci publik sekali pakai (32) | nonce (12) | sandi + tag (16).
class InboxKey {
  InboxKey._(this._pair, this.publicKey);
  final SimpleKeyPair _pair;

  /// Kunci publik (base64) yang dikirim ke server.
  final String publicKey;

  static final _x = X25519();
  static final _aes = AesGcm.with256bits();
  static final _info = utf8.encode('catatku-inbox-v1');

  /// Menurunkan kunci dari kunci brankas (base64, 32 byte).
  static Future<InboxKey> fromVaultKey(String vaultKeyB64) async {
    final seed = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
      secretKey: SecretKey(base64Decode(vaultKeyB64)),
      nonce: const [],
      info: utf8.encode('catatku-telegram-inbox-key-v1'),
    );
    final pair = await _x.newKeyPairFromSeed(await seed.extractBytes());
    final pub = await pair.extractPublicKey();
    return InboxKey._(pair, base64Encode(pub.bytes));
  }

  static Future<SecretKey> _aesKey(
    SecretKey shared,
    List<int> ephPub,
    List<int> recipient,
  ) => Hkdf(
    hmac: Hmac.sha256(),
    outputLength: 32,
  ).deriveKey(secretKey: shared, nonce: [...ephPub, ...recipient], info: _info);

  /// Membuka satu kiriman dari bot. Melempar bila bukan untuk kunci ini.
  Future<String> open(String blob) async {
    final b = base64Decode(blob);
    if (b.length < 1 + 32 + 12 + 16 || b[0] != 1) {
      throw const FormatException('Format kotak masuk tidak dikenal');
    }
    final eph = b.sublist(1, 33);
    final shared = await _x.sharedSecretKey(
      keyPair: _pair,
      remotePublicKey: SimplePublicKey(eph, type: KeyPairType.x25519),
    );
    final key = await _aesKey(shared, eph, base64Decode(publicKey));
    final box = SecretBox(
      b.sublist(45, b.length - 16),
      nonce: b.sublist(33, 45),
      mac: Mac(b.sublist(b.length - 16)),
    );
    return utf8.decode(await _aes.decrypt(box, secretKey: key));
  }

  /// Mengenkripsi untuk kunci publik [recipientB64] (dipakai di pengujian;
  /// di produksi yang mengenkripsi adalah bot).
  static Future<String> seal(String plain, String recipientB64) async {
    final recipient = base64Decode(recipientB64);
    final eph = await _x.newKeyPair();
    final ephPub = (await eph.extractPublicKey()).bytes;
    final shared = await _x.sharedSecretKey(
      keyPair: eph,
      remotePublicKey: SimplePublicKey(recipient, type: KeyPairType.x25519),
    );
    final key = await _aesKey(shared, ephPub, recipient);
    final box = await _aes.encrypt(utf8.encode(plain), secretKey: key);
    return base64Encode([
      1,
      ...ephPub,
      ...box.nonce,
      ...box.cipherText,
      ...box.mac.bytes,
    ]);
  }
}
