import 'package:sembast_web/sembast_web.dart';

import 'db_status.dart';

export 'db_status.dart';

/// Di browser data ada di IndexedDB; kunci tidak bisa disimpan terpisah dari
/// data di sana, jadi enkripsi lokal tidak menambah keamanan dan tidak dipakai.
Future<Database> openAppDatabase(String name) async {
  DbStatus.problem =
      'Versi browser menyimpan data di penyimpanan browser tanpa enkripsi tambahan. Pakai aplikasi HP atau desktop untuk data terenkripsi.';
  return databaseFactoryWeb.openDatabase(name);
}

Future<void> setAsideLockedDatabase(String path) async {}
