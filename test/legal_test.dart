import 'dart:io';

import 'package:catatku/core/theme.dart';
import 'package:catatku/core/version.dart';
import 'package:catatku/platform/sync_core.dart';
import 'package:catatku/ui/sheets/privacy_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('appVersion sama dengan versi di pubspec.yaml', () {
    final m = RegExp(
      r'^version:\s*([0-9.]+)',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync());
    expect(appVersion, m!.group(1));
  });

  test('dokumen hukum ada dan kebijakan privasi dipaket di aplikasi', () {
    for (final f in [
      'LICENSE',
      'NOTICE.md',
      'PRIVACY.md',
      'SECURITY.md',
      'CONTRIBUTING.md',
    ]) {
      expect(File(f).existsSync(), isTrue, reason: f);
    }
    final pub = File('pubspec.yaml').readAsStringSync();
    expect(pub, contains('- PRIVACY.md'));
    // Setiap folder aset di assets/ tercatat di NOTICE.md.
    final notice = File('NOTICE.md').readAsStringSync();
    for (final d in Directory('assets').listSync().whereType<Directory>()) {
      final name = d.path.split(Platform.pathSeparator).last;
      expect(notice, contains('assets/$name/'), reason: 'assets/$name');
    }
  });

  group('kode pemulihan', () {
    const key = 'q83vEjRWeJq83vEjRWeJq83vEjRWeJq83vEjRWeJq80=';
    test('bolak-balik, spasi dan tanda hubung diabaikan', () {
      final code = formatRecoveryCode(key);
      expect(code.split(' ').length, 11);
      expect(parseRecoveryCode(code), key);
      expect(parseRecoveryCode(code.replaceAll(' ', '-')), key);
    });
    test('kata sandi biasa bukan kode', () {
      expect(parseRecoveryCode('kata-sandi-saya'), isNull);
      expect(parseRecoveryCode(''), isNull);
    });
  });

  testWidgets('kebijakan privasi bisa dirender', (tester) async {
    final md = File('PRIVACY.md').readAsStringSync();
    late List<Widget> blocks;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Builder(
          builder: (context) {
            blocks = markdownBlocks(context, md);
            return ListView(children: blocks);
          },
        ),
      ),
    );
    expect(blocks.length, greaterThan(40));
    expect(
      stripInline('**Tebal** [tautan](https://x.y) `kode`'),
      'Tebal tautan kode',
    );
  });
}
