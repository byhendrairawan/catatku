// Fitur v1.68: kebiasaan mencatat, tagihan berubah, transfer rutin, bagikan ke
// Catatku, notifikasi anggaran, dan catat dari notifikasi bank.
import 'dart:io';
import 'dart:typed_data';

import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/bank_notice.dart';
import 'package:catatku/domain/budget_alert.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/habits.dart';
import 'package:catatku/platform/services.dart';
import 'package:catatku/platform/shrink.dart';
import 'package:catatku/ui/sheets/bank_sheet.dart';
import 'package:catatku/ui/sheets/bill_pay.dart';
import 'package:catatku/ui/sheets/txn_editor.dart';
import 'package:catatku/ui/widgets/txn_list.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  r.settings.onboarded = true;
  await r.removeSamples();
  await r.upsertAll([
    Account(id: 'bca', name: 'BCA'),
    Account(id: 'gopay', name: 'GoPay'),
  ]);
  return r;
}

Category _cat(Repository r, String name) =>
    r.allCategories.firstWhere((c) => c.name == name && !c.deleted);

Txn _t(
  Repository r,
  int amount, {
  TxKind kind = TxKind.expense,
  DateTime? at,
  String memo = '',
  String? cat,
  String? wallet,
}) => Txn(
  id: newId(),
  bookId: r.defaultBookId,
  kind: kind,
  amount: amount,
  categoryId: cat,
  accountId: wallet ?? r.accounts.first.id,
  occurredAt: at ?? DateTime.now(),
  memo: memo,
);

Future<void> _pump(WidgetTester t, Repository r, Widget child) async {
  t.view.physicalSize = const Size(420, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    AppScope(
      repo: r,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(body: child),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 300));
}

/// Basis data berjalan di waktu nyata, animasinya di waktu tes.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  test('dompet dan kategori mengikuti kebiasaan', () async {
    final r = await _repo();
    final food = _cat(r, 'Makanan'), fun = _cat(r, 'Hiburan');
    for (var i = 0; i < 3; i++) {
      await r.upsert(
        _t(r, 20000, cat: fun.id, wallet: 'gopay', memo: 'tuku kopi $i'),
      );
    }
    await r.upsert(_t(r, 50000, cat: food.id, wallet: 'bca', memo: 'warteg'));
    expect(usualAccount(r, TxKind.expense, fun.id), 'gopay');
    expect(usualAccount(r, TxKind.expense, food.id), 'bca');
    // Pilihan sendiri menang atas kata kunci "kopi".
    expect(guessCategory(r, TxKind.expense, 'Kopi Tuku 25rb'), fun.id);
    expect(guessCategory(r, TxKind.expense, 'x'), isNull);
    // Dompet utama dipakai bila belum ada kebiasaan.
    await r.setMainAccount('bca');
    expect(usualAccount(r, TxKind.income, null), 'bca');
    await r.setMainAccount('gopay');
    expect(r.accounts.where((a) => a.main).map((a) => a.id), ['gopay']);
  });

  test('tanggal gajian terlihat dari tiga bulan terakhir', () async {
    final r = await _repo();
    final now = DateTime(2026, 12, 10);
    for (final d in [
      DateTime(2026, 9, 25),
      DateTime(2026, 10, 23),
      DateTime(2026, 11, 25),
    ]) {
      await r.upsert(_t(r, 6000000, kind: TxKind.income, at: d));
    }
    expect(paydayPattern(r, now), 23);
    r.settings.monthStart = 23;
    expect(paydayPattern(r, now), isNull);
  });

  group('tagihan rutin', () {
    final today = dayOf(DateTime.now());

    test('yang jumlahnya berubah menunggu diisi', () async {
      final r = await _repo();
      final x = RecurringRule(
        id: 'pln',
        bookId: r.defaultBookId,
        kind: TxKind.expense,
        amount: 300000,
        nextDate: today,
        memo: 'Listrik',
      )..ask = true;
      await r.upsert(x);
      expect(r.runRecurring(), 0);
      expect(upcomingBills(r.recurring, DateTime.now()), hasLength(1));
      expect(
        await settleBill(r, x, today, amount: 412000, accountId: 'bca'),
        isTrue,
      );
      expect(r.allTxns.single.amount, 412000);
      final next = r.recurring.single;
      expect(next.amount, 412000);
      expect(next.nextDate.isAfter(today), isTrue);
      // Ketukan kedua untuk jadwal yang sama tidak mencatat lagi.
      expect(await settleBill(r, x, today, amount: 1), isFalse);
      expect(r.allTxns, hasLength(1));
    });

    test('transfer rutin memindahkan saldo, bukan belanja', () async {
      final r = await _repo();
      await r.upsert(
        RecurringRule(
          id: 'tab',
          bookId: r.defaultBookId,
          kind: TxKind.transfer,
          amount: 500000,
          accountId: 'bca',
          nextDate: today,
        )..toAccountId = 'gopay',
      );
      expect(r.runRecurring(), 1);
      expect(r.balanceOf(r.account('bca')!), -500000);
      expect(r.balanceOf(r.account('gopay')!), 500000);
      expect(sumKind(r.allTxns, TxKind.expense), 0);
    });
  });

  group('notifikasi anggaran', () {
    test('sekali per batas, dan tidak langsung semua', () async {
      final r = await _repo();
      final told = <String>[];
      Future<void> check() =>
          notifyBudgets(r, show: (k, title, body) async => told.add(title));
      await r.upsert(Budget(id: 'b', name: 'Bulanan', limit: 1000000));
      await r.upsert(Budget(id: 'lama', name: 'Lama', limit: 100));
      await r.upsert(_t(r, 700000));
      await check(); // yang sudah lewat batas hanya dicatat
      expect(told, isEmpty);
      await r.upsert(_t(r, 150000));
      await check();
      await check();
      expect(told, ['Anggaran Bulanan sudah 85%']);
      final last = _t(r, 200000);
      await r.upsert(last);
      await check();
      expect(told.last, 'Anggaran Bulanan terlampaui');
      await r.remove(last);
      await check();
      expect(told, hasLength(2));
    });

    test('bisa dimatikan', () async {
      final r = await _repo();
      r.settings
        ..remindBudget = false
        ..extra['budget_shown'] = <String>[];
      await r.upsert(Budget(id: 'b', name: 'A', limit: 1000));
      await r.upsert(_t(r, 5000));
      expect(budgetAlerts(r, DateTime.now(), (v) => '$v'), hasLength(1));
      var n = 0;
      await notifyBudgets(r, show: (_, _, _) async => n++);
      expect(n, 0);
    });
  });

  group('notifikasi bank', () {
    test('membaca arah, jumlah, dan pihaknya', () {
      void check(String text, TxKind kind, int amount, String memo) {
        final p = parseBankText(text);
        expect(p, isNotNull, reason: text);
        expect((p!.kind, p.amount, p.memo), (kind, amount, memo), reason: text);
      }

      check(
        'Transaksi berhasil\nPembayaran QRIS ke KOPI TUKU sebesar Rp 25.000,00 berhasil.',
        TxKind.expense,
        25000,
        'KOPI TUKU',
      );
      check(
        'Transfer Masuk\nAnda menerima Rp1.500.000 dari BUDI SANTOSO pada 28/12/2026',
        TxKind.income,
        1500000,
        'BUDI SANTOSO',
      );
      check(
        'Transfer Rp 200.000 ke ANI 1234567890 berhasil. Saldo Rp 3.000.000',
        TxKind.expense,
        200000,
        'ANI',
      );
      check(
        'Saldo Anda Rp 900.000. Debit IDR 50,000.00 di INDOMARET',
        TxKind.expense,
        50000,
        'INDOMARET',
      );
      check(
        'Top up berhasil\nSaldo GoPay kamu bertambah Rp100.000',
        TxKind.transfer,
        100000,
        '',
      );
    });

    test('promo, tagihan, dan yang gagal dilewati', () {
      for (final s in [
        'Promo! Bayar pakai QRIS diskon hingga Rp 50.000',
        'Cashback Rp10rb buat pembayaran hari ini',
        'Pembayaran Rp 20.000 ke TOKO gagal',
        'Tagihan kamu Rp 300.000 jatuh tempo besok',
        'Saldo kamu Rp 300.000',
        'Selamat pagi',
      ]) {
        expect(parseBankText(s), isNull, reason: s);
      }
    });

    test('daftar aplikasinya sama dengan layanan Android', () {
      final kt = File(
        'android/app/src/main/kotlin/id/catatku/catatku/BankListener.kt',
      ).readAsStringSync();
      final list = kt.substring(kt.indexOf('setOf('));
      final apps = RegExp('"([^"]+)"')
          .allMatches(list.substring(0, list.indexOf(')')))
          .map((m) => m[1]);
      expect(apps.toSet(), bankApps.keys.toSet());
    });

    test('mati sampai dinyalakan, dan mengenali dompetnya', () async {
      final r = await _repo();
      final raw = (
        app: 'com.bca',
        text: 'Pembayaran ke KOPI TUKU Rp 25.000 berhasil',
        at: DateTime.now(),
      );
      var taken = 0;
      Future<List<({String app, String text, DateTime at})>> take() async {
        taken++;
        return [raw];
      }

      await takeBankNotices(r, take: take);
      expect((taken, r.settings.bankInbox.length), (0, 0));
      r.settings.bankOn = true;
      await takeBankNotices(r, take: take);
      final n = r.settings.bankInbox.single;
      expect(walletOfApp(r, n.app), 'bca');
      expect(alreadyNoted(r, n), isNull);
      await r.upsert(_t(r, 25000));
      expect(alreadyNoted(r, n), isNotNull);
      rememberWallet(r.settings, n.app, 'gopay');
      expect(walletOfApp(r, n.app), 'gopay');
    });

    testWidgets('dicatat setelah disetujui, dan bisa diabaikan', (t) async {
      final r = (await t.runAsync(_repo))!;
      BankNotice n(String id, String memo) => BankNotice(
        id: id,
        app: 'com.bca',
        kind: TxKind.expense,
        amount: 25000,
        at: DateTime.now(),
        memo: memo,
      );
      r.settings
        ..bankOn = true
        ..bankInbox = [n('1', 'KOPI TUKU'), n('2', 'BENSIN')];
      await _pump(t, r, const Column(children: [BankInboxSheet()]));
      expect(t.takeException(), isNull);
      await t.tap(find.text('Catat').first);
      await _settle(t);
      final x = r.allTxns.single;
      expect((x.amount, x.accountId, x.memo), (25000, 'bca', 'KOPI TUKU'));
      await t.tap(find.text('Abaikan').first);
      await _settle(t);
      expect(r.settings.bankInbox, isEmpty);
      expect(r.allTxns, hasLength(1));
      await t.pump(const Duration(seconds: 6));
    });
  });

  testWidgets('teks yang dibagikan mengisi layar catat', (t) async {
    final r = (await t.runAsync(_repo))!;
    late BuildContext c;
    await _pump(
      t,
      r,
      Builder(
        builder: (x) {
          c = x;
          return const SizedBox.expand();
        },
      ),
    );
    openShared(c, (
      image: null,
      text: 'Transfer Rp 75.000 ke WARUNG BU TINI berhasil',
    ));
    await _settle(t);
    final e = t.widget<TxnEditor>(find.byType(TxnEditor));
    expect(e.preset!.amount, 75000);
    expect(find.text('WARUNG BU TINI'), findsOneWidget);
    expect(r.allTxns, isEmpty); // belum tercatat sebelum disimpan
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('baris digeser untuk menghapus, lalu dibatalkan', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final r = (await t.runAsync(_repo))!;
    final x = _t(r, 10000, memo: 'Parkir');
    await t.runAsync(() => r.upsert(x));
    await _pump(
      t,
      r,
      Builder(
        builder: (c) =>
            ListView(children: [TxnList(c.repo.allTxns, key: UniqueKey())]),
      ),
    );
    await t.drag(find.text('Parkir'), const Offset(-380, 0));
    await _settle(t);
    await _settle(t);
    expect(r.txn(x.id)!.deleted, isTrue);
    await _settle(t);
    await t.tap(find.text('Batalkan'));
    await _settle(t);
    expect(r.txn(x.id)!.deleted, isFalse);
    await t.pump(const Duration(seconds: 6));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('foto dikecilkan sampai muat', (t) async {
    final src = img.Image(width: 2400, height: 3000);
    img.fill(src, color: img.ColorRgb8(240, 240, 240));
    final png = Uint8List.fromList(img.encodePng(src));
    final out = await t.runAsync(
      () => shrinkImage(png, width: 1000, height: 1000, maxBytes: 60000),
    );
    final back = img.decodeJpg(out!)!;
    expect((back.width, back.height), (800, 1000));
    expect(
      await t.runAsync(
        () => shrinkImage(png, width: 1000, height: 1000, maxBytes: 10),
      ),
      isNull,
    );
  });
}
