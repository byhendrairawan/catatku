// Regresi audit keamanan v1.37: kunci PIN, jalur foto, dan alamat luar.
import 'dart:async';

import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/domain/extras.dart' show parseCsv;
import 'package:catatku/domain/calc.dart' show csvEscape;
import 'package:catatku/main.dart';
import 'package:catatku/platform/attach_io.dart';
import 'package:catatku/platform/sync.dart' show isSafeServerUrl;
import 'package:catatku/platform/update_check.dart';
import 'package:catatku/ui/screens/settings_screen.dart' show LockScreen;
import 'package:catatku/ui/widgets/common.dart' show showPanel;
import 'package:catatku/ui/widgets/guard.dart';
import 'package:catatku/ui/widgets/lock_gate.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import 'fixtures/surfaces.dart' show loadAppFonts;

Future<Repository> _repo() async {
  final r = Repository(null);
  await seedDefaults(r);
  r.settings
    ..onboarded = true
    ..pin = '1234';
  return r;
}

Future<void> _pump(WidgetTester t, Repository r) async {
  t.view.physicalSize = const Size(400, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(CatatkuApp(repo: r));
  await t.pump(const Duration(seconds: 1));
}

Future<void> _pin(WidgetTester t, String pin) async {
  for (final d in pin.split('')) {
    await t.tap(
      find.descendant(of: find.byType(LockScreen), matching: find.text(d)),
    );
    await t.pump();
  }
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> _done(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 5));
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  group('Kunci PIN', () {
    testWidgets('lembar yang dibuka saat terkunci tetap di bawah kunci', (
      t,
    ) async {
      await _pump(t, await _repo());
      expect(find.byType(LockScreen), findsOneWidget);
      await _pin(t, '1234');
      expect(find.byType(LockScreen), findsNothing);

      final gate = t.state<LockGateState>(find.byType(LockGate));
      gate.lock();
      await t.pump();
      unawaited(
        showPanel<void>(
          appNavigator.currentContext!,
          (_) => const SizedBox(height: 90, child: Text('isi rahasia')),
        ),
      );
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(LockScreen), findsOneWidget);
      // Tidak digambar, jadi tidak ditemukan kecuali dicari di luar panggung.
      expect(find.text('isi rahasia'), findsNothing);

      await _pin(t, '1234');
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(LockScreen), findsNothing);
      expect(find.text('isi rahasia'), findsOneWidget);
      await _done(t);
    });

    testWidgets('pop dari proses lain dan tombol kembali tidak membuka', (
      t,
    ) async {
      await _pump(t, await _repo());
      await _pin(t, '1234');
      t.state<LockGateState>(find.byType(LockGate)).lock();
      await t.pump();
      await t.binding.handlePopRoute();
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(LockScreen), findsOneWidget);
      appNavigator.currentState!.pop();
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(LockScreen), findsOneWidget);
      await _pin(t, '1234');
      expect(find.byType(LockScreen), findsNothing);
      await _done(t);
    });

    testWidgets('permintaan dari widget menunggu kunci dibuka', (t) async {
      await _pump(t, await _repo());
      var n = 0;
      LockGate.whenUnlocked(() => n++);
      expect(n, 0);
      await _pin(t, '1234');
      expect(n, 1);
      LockGate.whenUnlocked(() => n++);
      expect(n, 2);
      await _done(t);
    });

    testWidgets('ketikan tidak sampai ke isian yang terkunci', (t) async {
      final ctl = TextEditingController();
      addTearDown(ctl.dispose);
      await _pump(t, await _repo());
      await _pin(t, '1234');
      unawaited(
        showPanel<void>(
          appNavigator.currentContext!,
          (_) => TextField(controller: ctl, autofocus: true),
        ),
      );
      await t.pump(const Duration(seconds: 1));
      final field = t.state<EditableTextState>(find.byType(EditableText));
      expect(field.widget.focusNode.hasFocus, isTrue);
      t.state<LockGateState>(find.byType(LockGate)).lock();
      await t.pump();
      await t.pump();
      expect(field.widget.focusNode.hasFocus, isFalse);
      await _pin(t, '1234');
      await t.pump();
      expect(field.widget.focusNode.hasFocus, isTrue);
      await _done(t);
    });

    testWidgets('"Segera" mengunci begitu aplikasi ditinggal', (t) async {
      final r = await _repo();
      r.settings.lockAfter = 0;
      await _pump(t, r);
      await _pin(t, '1234');
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await t.pump();
      expect(find.byType(LockScreen), findsOneWidget);
      await _done(t);
    });

    testWidgets('Android: isi disembunyikan dari aplikasi terakhir', (t) async {
      final calls = <Object?>[];
      const ch = MethodChannel('catatku/privacy');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (c) async {
        calls.add(c.arguments);
        return null;
      });
      addTearDown(
        () =>
            t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null),
      );
      final r = await _repo();
      await _pump(t, r);
      r.settings.pin = '';
      await r.saveSettings();
      expect(calls, [true, false]);
      await _done(t);
    });

    test('memajukan jam perangkat tidak menghapus jeda PIN salah', () async {
      final r = Repository(null);
      r.settings.pin = '1234';
      final asli = PinGuard.elapsed;
      addTearDown(() => PinGuard.elapsed = asli);
      var clock = const Duration(hours: 1);
      PinGuard.elapsed = () => clock;
      final g = PinGuard(r);
      for (var i = 0; i < 5; i++) {
        g.check('0000');
      }
      // Jam dinding melompat jauh ke depan.
      r.settings.extra['pinWait'] = '2001-01-01T00:00:00.000';
      expect(g.remaining(), const Duration(seconds: 30));
      expect(g.check('1234'), isFalse);
      clock += const Duration(seconds: 31);
      expect(g.check('1234'), isTrue);
      // Jam dimundurkan setahun: pemiliknya tidak terkunci setahun.
      r.settings.extra
        ..['pinFails'] = 5
        ..['pinWait'] = '2099-01-01T00:00:00.000';
      expect(g.remaining(), PinGuard.maxWait);
    });
  });

  test('foto struk hanya dari folder Catatku', () {
    bool win(String s) => isReceiptPath(s, context: p.windows);
    bool nix(String s) => isReceiptPath(s, context: p.posix);
    expect(nix('/home/a/.local/share/catatku/struk/x-1.jpg'), isTrue);
    expect(win(r'C:\Users\a\AppData\struk\x-1.jpg'), isTrue);
    for (final s in [
      '/home/a/.ssh/id_rsa',
      '/home/a/struk/../.ssh/id_rsa',
      'struk/x.jpg',
      '//server/struk/x.jpg',
    ]) {
      expect(nix(s), isFalse, reason: s);
    }
    for (final s in [
      r'\\server\struk\x.jpg',
      '//server/struk/x.jpg',
      r'\/server\struk\x.jpg',
      r'\\?\UNC\server\struk\x.jpg',
      r'C:\Windows\win.ini',
    ]) {
      expect(win(s), isFalse, reason: s);
    }
    expect(safeFileId('../../a/b'), '______a_b');
    expect(safeFileId('x' * 200).length, 80);
    final id = newId();
    expect(safeFileId(id), id);
  });

  testWidgets('lampiran rusak atau di luar folder tidak dibuka', (t) async {
    for (final s in ['/etc/hostname', 'data:image/png;base64,@@@']) {
      await t.pumpWidget(MaterialApp(home: receiptImage(s)));
      expect(find.text('Foto tidak ditemukan'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    }
  });

  test('hanya alamat aman yang dipakai', () {
    expect(isSafeServerUrl('https://x.supabase.co'), isTrue);
    expect(isSafeServerUrl('http://localhost:3000'), isTrue);
    for (final s in [
      'http://x.supabase.co',
      'x.supabase.co',
      '',
      'file:///a',
    ]) {
      expect(isSafeServerUrl(s), isFalse, reason: s);
    }
    const ok = '$releasesPage/download/v1.37.0/Catatku.apk';
    expect(safeDownloadUrl(ok), ok);
    expect(safeDownloadUrl('https://contoh.id/x.apk'), releasesPage);
    expect(safeDownloadUrl('${releasesPage}x/y.apk'), releasesPage);
  });

  test('ekspor CSV aman dari rumus dan bisa diimpor lagi', () {
    const memo = '=HYPERLINK("http://x","klik")';
    expect(csvEscape(memo), startsWith('"\'='));
    expect(parseCsv('Catatan,Jumlah\n${csvEscape(memo)},-5000').last, [
      memo,
      '-5000',
    ]);
  });

  test('hapus semua data ikut memutus layanan luar', () async {
    final r = await _repo();
    r.settings.extra.addAll({
      'gd_refresh': 'token',
      'gd_email': 'a@b.c',
      'ai_key': 'kunci',
      'palette': 'ocean',
    });
    await r.wipeLocal();
    final x = r.settings.extra;
    expect(x.keys.where((k) => k.startsWith('gd_') || k == 'ai_key'), isEmpty);
    expect(x['palette'], 'ocean');
    expect(r.settings.pin, '1234');
    expect(r.all(tTxns), isEmpty);
  });
}
