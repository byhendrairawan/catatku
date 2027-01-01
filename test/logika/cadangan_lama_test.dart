// Cadangan dari versi lama harus tetap bisa dipulihkan di versi sekarang.
// Berkasnya dibuat oleh kode rilis v1.41, v1.61, dan v1.89 sendiri dari data
// contoh dan data uji terburuk (test/fixtures/worst_case.dart versi itu).
import 'dart:io';

import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/bot_summary.dart';
import 'package:catatku/domain/data_health.dart';
import 'package:catatku/platform/backup.dart';
import 'package:catatku/platform/xlsx.dart';
import 'package:catatku/ui/sheets/csv_export.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart' hide Finder;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory base;
  setUpAll(() {
    base = Directory.systemTemp.createTempSync('celengin-cadangan');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => base.path,
        );
  });
  tearDownAll(() => base.deleteSync(recursive: true));

  final files =
      Directory('test/fixtures/cadangan').listSync().whereType<File>().toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  test('ada berkas cadangan lama', () => expect(files.length, greaterThan(3)));

  for (final f in files) {
    final name = f.uri.pathSegments.last;
    test('memulihkan $name', () async {
      final r = await Repository.open(
        () => newDatabaseFactoryMemory().openDatabase('t.db'),
      );
      final bytes = f.readAsBytesSync();
      final data = readBackup(bytes);
      final raw = data.json as Map;
      final txns = [
        for (final t in raw['transactions'] as List)
          if ((t as Map)['deleted'] != true) t,
      ];
      expect(txns, isNotEmpty);
      final x = await restoreData(r, data);
      expect(x.bad, 0, reason: 'baris yang ditolak');
      expect(x.rows, greaterThan(0));
      expect(r.allTxns.length, txns.length);

      // Semua hitungan utama jalan tanpa galat.
      for (final a in r.accounts) {
        r.balanceToday(a);
      }
      final now = DateTime.now();
      expect(buildBotSummary(r, now)['v'], botSummaryVersion);
      expect(exportCsv(r).split('\n').length, greaterThan(0));
      expect(buildXlsx(r).length, greaterThan(1000));
      expect(findBroken(r).count, lessThanOrEqualTo(r.allTxns.length));

      // Dicadangkan lagi dengan versi sekarang lalu dipulihkan: isinya sama.
      final again = await Repository.open(
        () => newDatabaseFactoryMemory().openDatabase('u.db'),
      );
      await restoreData(again, readBackup(await exportBytes(r)));
      expect(again.allTxns.length, r.allTxns.length);
      expect(
        [for (final t in again.allTxns) t.amount].fold(0, (a, b) => a + b),
        [for (final t in r.allTxns) t.amount].fold(0, (a, b) => a + b),
      );
      expect(again.accounts.length, r.accounts.length);
      for (final a in r.accounts) {
        expect(again.balanceToday(again.account(a.id)!), r.balanceToday(a));
      }
    });
  }
}
