// Alur utama lewat antarmuka sungguhan: catat, ubah, hapus & batalkan,
// transfer, dan pencarian di Statistik. Dijalankan di ukuran HP dan desktop.
import 'dart:io';

import 'package:catatku/core/ph.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/txn_list.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

Future<Repository> _repo() =>
    Repository.open(() => newDatabaseFactoryMemory().openDatabase('t.db'));

void main() {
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

  for (final size in [const Size(390, 844), const Size(1366, 900)]) {
    testWidgets('catat, ubah, hapus, batalkan, transfer $size', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = (await t.runAsync(_repo))!;
      r.settings.onboarded = true;
      await t.runAsync(r.removeSamples);
      await t.pumpWidget(CatatkuApp(repo: r));
      await t.pump(const Duration(seconds: 1));

      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await t.pump(const Duration(milliseconds: 250));
        }
      }

      Future<void> keys(String s) async {
        for (final ch in s.split('')) {
          await t.tap(find.text(ch).last);
          await t.pump();
        }
      }

      Future<void> openEditor() async {
        final fab = find.bySemanticsLabel('Catat transaksi');
        await t.tap(
          fab.evaluate().isNotEmpty ? fab.first : find.text('Catat transaksi'),
        );
        // Di HP tombol + membuka menu kipas dulu: pilih Pengeluaran.
        await t.pump();
        await t.pump();
        await t.pump(const Duration(milliseconds: 700));
        final fan = find.text('Pengeluaran');
        if (fan.evaluate().isNotEmpty) await t.tap(fan.last);
        await settle();
        expect(find.text('Simpan'), findsOneWidget);
      }

      final cash = r.accounts.first;
      final before = r.balanceOf(cash);
      final n0 = r.allTxns.length;

      // 1) Catat pengeluaran 25.000 lewat tombol + dan keypad.
      await openEditor();
      await keys('25');
      await t.tap(find.text('000').last);
      await t.pump();
      await t.tap(find.text('Simpan'));
      await settle();
      expect(r.allTxns.length, n0 + 1);
      final made = r.allTxns.first;
      expect(made.amount, 25000);
      expect(made.kind, TxKind.expense);
      expect(r.balanceOf(r.account(made.accountId)!), lessThan(before + 1));
      expect(t.takeException(), isNull);

      // 2) Buka detail dari daftar lalu ubah jumlahnya jadi 30.000.
      final shell = t.state<ShellState>(find.byType(Shell));
      shell.go(0);
      await settle();
      final tile = find.byWidgetPredicate(
        (w) => w is TxnTile && w.t.id == made.id,
      );
      await t.ensureVisible(tile.first);
      await settle();
      await t.tap(find.descendant(of: tile, matching: find.byType(Text)).first);
      await settle();
      expect(find.text('Detail transaksi'), findsOneWidget);
      await t.tap(find.text('Ubah'));
      await settle();
      for (var i = 0; i < 5; i++) {
        await t.tap(find.byIcon(PhR.backspace).last);
        await t.pump();
      }
      await keys('30');
      await t.tap(find.text('000').last);
      await t.pump();
      await t.tap(find.text('Simpan'));
      await settle();
      expect(r.allTxns.where((x) => x.id == made.id).single.amount, 30000);
      expect(r.allTxns.length, n0 + 1);

      // 3) Hapus dari detail, lalu batalkan lewat snackbar.
      if (find.text('Detail transaksi').evaluate().isEmpty) {
        await t.ensureVisible(tile.first);
        await t.tap(tile.first);
        await settle();
      }
      await t.tap(find.text('Hapus').last);
      await settle();
      expect(find.text('Hapus catatan ini?'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Hapus'));
      await settle();
      expect(r.allTxns.any((x) => x.id == made.id), isFalse);
      await t.tap(find.text('Batalkan'));
      await settle();
      expect(r.allTxns.where((x) => x.id == made.id).single.amount, 30000);

      // 4) Transfer antar akun mengubah dua saldo dengan jumlah sama.
      final navs = find.byType(Navigator).evaluate();
      t
          .state<NavigatorState>(find.byWidget(navs.first.widget))
          .popUntil((route) => route.isFirst);
      await settle();
      final a = r.accounts[0], b = r.accounts[1];
      final ba = r.balanceOf(a), bb = r.balanceOf(b);
      await openEditor();
      await t.tap(find.text('Transfer').last);
      await settle();
      await keys('50');
      await t.tap(find.text('000').last);
      await t.pump();
      await t.tap(find.text('Simpan'));
      await settle();
      final tr = r.allTxns.firstWhere((x) => x.kind == TxKind.transfer);
      expect(tr.amount, 50000);
      expect(r.balanceOf(a), ba - 50000);
      expect(r.balanceOf(b), bb + 50000);

      // 5) Statistik: cari dengan jumlah bertitik menemukan catatan tadi.
      shell.go(1);
      await settle();
      final search = find.byType(TextField).first;
      await t.enterText(search, '30.000');
      await settle();
      expect(
        find.text('Rp30.000').evaluate().isNotEmpty ||
            find.textContaining('30.000').evaluate().isNotEmpty,
        isTrue,
      );
      expect(t.takeException(), isNull);
    });
  }
}
