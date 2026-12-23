import 'dart:async';
import 'dart:io';

import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/errors.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/sheets/home_layout.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

Future<Repository> _repo() =>
    Repository.open(() => newDatabaseFactoryMemory().openDatabase('t.db'));

void main() {
  group('pesan galat yang ramah', () {
    test('koneksi, batas, server, berkas', () {
      expect(
        friendlyError(const SocketException('Failed host lookup: x')),
        contains('koneksi internet'),
      );
      expect(
        friendlyError(TimeoutException('lambat')),
        contains('terlalu lama'),
      );
      expect(
        friendlyError(Exception('HTTP 429 Too Many Requests')),
        contains('Batas pemakaian'),
      );
      expect(
        friendlyError(Exception('statusCode: 503')),
        allOf(contains('Server sedang bermasalah'), contains('503')),
      );
      expect(
        friendlyError(const FormatException('Unexpected character')),
        contains('berkas cadangan'),
      );
      expect(
        friendlyError(Exception('Invalid login credentials')),
        'Email atau kata sandi akun salah.',
      );
    });

    test('galat tak dikenal: ringkas tanpa nama kelas', () {
      final s = friendlyError(StateError('sesuatu rusak\nbaris kedua'));
      expect(s, 'sesuatu rusak');
      expect(friendlyError(Exception('')), 'Terjadi kesalahan. Coba lagi.');
      expect(friendlyError(Exception('x' * 400)).length, lessThan(150));
    });
  });

  group('pengaturan Beranda', () {
    test('urutan tersimpan dilengkapi kartu baru', () {
      final s = Settings();
      expect(s.homeOrder, homeCards.keys.toList());
      s.homeOrder = ['nospend', 'recent', 'tidak-ada'];
      expect(s.homeOrder.take(2), ['nospend', 'recent']);
      expect(s.homeOrder.toSet(), homeCards.keys.toSet());
      s.homeHidden = {'quick'};
      expect(Settings.fromJson(s.toJson()).homeHidden, {'quick'});
    });
  });

  group('tampilan', () {
    setUpAll(() async {
      await initializeDateFormatting('id_ID');
      Future<void> load(String family, List<String> files) async {
        final l = FontLoader(family);
        for (final f in files) {
          final b = File('assets/fonts/$f').readAsBytesSync();
          l.addFont(Future.value(ByteData.sublistView(b)));
        }
        await l.load();
      }

      await load('PlusJakartaSans', [
        for (final w in [400, 500, 600, 700, 800]) 'PlusJakartaSans-$w.ttf',
      ]);
      for (final f in ['Regular', 'Bold', 'Fill', 'Duotone']) {
        await load('Phosphor$f', ['Phosphor$f.ttf']);
      }
    });

    Future<Repository> open(
      WidgetTester t,
      void Function(Settings) setup,
    ) async {
      t.view.physicalSize = const Size(390, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = (await t.runAsync(_repo))!;
      r.settings.extra['onboarded'] = true;
      setup(r.settings);
      await t.pumpWidget(CatatkuApp(repo: r));
      await t.pump(const Duration(seconds: 2));
      return r;
    }

    testWidgets('kartu disembunyikan dan diurutkan', (t) async {
      await open(
        t,
        (s) => s
          ..homeHidden = {'recent'}
          ..homeOrder = ['nospend', 'insight'],
      );
      expect(find.text('Transaksi terbaru'), findsNothing);
      final ns = t.getTopLeft(find.text('Hari tanpa belanja')).dy;
      final ins = t.getTopLeft(find.text('Insight bulan ini')).dy;
      expect(ns, lessThan(ins));
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('Atur Beranda menyimpan pilihan', (t) async {
      final r = await open(t, (_) {});
      // Kartu di bawah layar baru dibangun saat digulir.
      await t.scrollUntilVisible(
        find.text('Atur Beranda'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await t.ensureVisible(find.text('Atur Beranda'));
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.text('Atur Beranda'));
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 2));
      expect(find.byType(HomeLayoutSheet), findsOneWidget);
      final tile = find.widgetWithText(SwitchListTile, 'Anggaran');
      await t.ensureVisible(tile);
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(tile);
      await t.pump(const Duration(milliseconds: 300));
      expect(r.settings.homeHidden, contains('budgets'));
      await t.tap(find.text('Kembalikan seperti semula'));
      await t.pump(const Duration(milliseconds: 300));
      expect(r.settings.homeHidden, isEmpty);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('mode sederhana menyembunyikan fitur lanjutan', (t) async {
      await open(t, (s) => s.simple = true);
      expect(find.text('Asisten'), findsNothing);
      expect(find.text('Tanya asisten'), findsNothing);
      t.state<ShellState>(find.byType(Shell)).go(2);
      await t.pump(const Duration(seconds: 2));
      expect(find.text('Kendaraan'), findsNothing);
      t.state<ShellState>(find.byType(Shell)).go(4);
      await t.pump(const Duration(seconds: 2));
      expect(find.text('Bot Telegram'), findsNothing);
      expect(find.text('Kalkulator zakat'), findsNothing);
      expect(find.text('Mode sederhana'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('petunjuk tombol + untuk pengguna baru', (t) async {
      final r = await open(t, (_) {});
      expect(find.text('Ketuk + untuk mencatat'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('Catat transaksi'));
      await t.pump(const Duration(seconds: 1));
      expect(find.textContaining('tahan tombol +'), findsOneWidget);
      expect(r.settings.extra['fan_opens'], 1);
      expect(find.text('Ketuk + untuk mencatat'), findsNothing);
      await t.pump(const Duration(seconds: 5));
    });
  });
}
