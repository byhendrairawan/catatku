import 'dart:typed_data';

import 'files.dart' show LocalBackup;

Future<String?> backupDir() async => null;

Future<String?> autoBackup(Uint8List json) async => null;

Future<String?> saveUndoBackup(Uint8List json) async => null;

Future<List<LocalBackup>> listLocalBackups() async => const [];

Future<Uint8List> readLocalBackup(LocalBackup b) async => Uint8List(0);

Future<int> countAutoBackups() async => 0;

Future<void> deleteAutoBackups() async {}
