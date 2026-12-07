/// Keadaan penyimpanan lokal, untuk ditampilkan di Pengaturan.
class DbStatus {
  DbStatus._();

  /// true bila berkas database di perangkat terenkripsi AES-256.
  static bool encrypted = false;

  /// Alasan bila enkripsi tidak bisa dipakai di perangkat ini.
  static String? problem;

  /// true bila data lama baru saja dipindahkan ke database terenkripsi.
  static bool migrated = false;
}

/// Tempat menyimpan kunci database (Keystore, Keychain, libsecret, DPAPI).
abstract class KeyVault {
  Future<String?> read();
  Future<void> write(String value);
}

/// Database terenkripsi ada, tetapi kuncinya tidak bisa dibaca.
class DbKeyMissing implements Exception {
  DbKeyMissing(this.path, [this.cause]);
  final String path;
  final Object? cause;
  @override
  String toString() => 'Kunci database tidak bisa dibaca ($cause)';
}
