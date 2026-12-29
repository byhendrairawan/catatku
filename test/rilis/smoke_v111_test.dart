import 'dart:async';
import 'dart:io';

import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/game.dart';
import 'package:catatku/domain/txn_draft.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/screens/settings_screen.dart';
import 'package:catatku/ui/screens/security.dart';
import 'package:catatku/ui/sheets/game.dart';
import 'package:catatku/ui/sheets/txn_editor.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:catatku/ui/widgets/guard.dart';
import 'package:catatku/ui/widgets/lock_gate.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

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

    await load('Figtree', [
      for (final w in [400, 500, 600, 700]) 'Figtree-$w.ttf',
    ]);
    for (final f in ['Regular', 'Bold', 'Fill']) {
      await load('Phosphor$f', ['Phosphor$f.ttf']);
    }
  });

  for (final size in [const Size(360, 740), const Size(1366, 900)]) {
    testWidgets('tantangan, lencana, PIN, enkripsi $size', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = (await t.runAsync(_repo))!;
      r.settings.onboarded = true;
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, now.day - 3);
      for (final k in ChallengeKind.values) {
        await t.runAsync(
          () => r.upsert(
            Challenge(
              id: newId(),
              kind: k,
              title: 'Tantangan ${k.name} dengan judul yang cukup panjang',
              start: start,
              days: 7,
              amount: 50000,
              target: 3,
              categoryId: k == ChallengeKind.catcap
                  ? r.rootsOf(TxKind.expense).first.id
                  : null,
            ),
          ),
        );
      }
      await t.pumpWidget(CatatkuApp(repo: r));
      await t.pump(const Duration(seconds: 1));
      final shell = t.state<ShellState>(find.byType(Shell));
      shell.go(2);
      await t.pump(const Duration(seconds: 2));
      // Di Rencana keduanya satu baris yang dibuka dengan ketukan.
      await t.scrollUntilVisible(
        find.text('Tantangan & lencana'),
        200,
        scrollable: find.byType(Scrollable).hitTestable().first,
      );
      await t.ensureVisible(find.text('Tantangan & lencana'));
      await t.pump();
      await t.tap(find.text('Tantangan & lencana'));
      await t.pump(const Duration(seconds: 1));
      for (final s in ['Tantangan hemat', 'Pencapaian']) {
        if (find.text(s).evaluate().isEmpty) {
          await t.scrollUntilVisible(
            find.text(s),
            300,
            scrollable: find.byType(Scrollable).hitTestable().first,
          );
        }
        expect(find.text(s), findsOneWidget);
      }
      final ctx = t.element(find.byType(Shell));

      Future<void> panel(Widget w) async {
        unawaited(showPanel(ctx, (_) => w));
        await t.pump(const Duration(seconds: 1));
        Navigator.of(ctx, rootNavigator: true).pop();
        await t.pump(const Duration(seconds: 1));
      }

      await panel(const ChallengePicker());
      for (final tp in challengeTemplates) {
        await panel(ChallengeSetup(tp));
      }
      await panel(ChallengeDetail(r.challenges.first.id));
      await panel(BadgeDetail(badges.first, (0, 7)));
      await panel(const EncryptionInfo());
      r.settings.pin = '1234';
      await panel(const PinCheckSheet(action: 'Ekspor Excel'));

      // Pengaturan dengan PIN aktif menampilkan pilihan keamanan.
      shell.go(4);
      await t.pump(const Duration(seconds: 2));
      // Kartu di bawah baru disusun saat digulir ke sana.
      for (final x in ['Kunci otomatis', 'Hapus semua data di perangkat ini']) {
        await t.dragUntilVisible(
          find.text(x),
          find.descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(ListView),
          ),
          const Offset(0, -300),
        );
        expect(find.text(x), findsOneWidget);
      }

      // Peringatan data rahasia di layar catat.
      unawaited(openTxnEditor(ctx));
      await t.pump(const Duration(seconds: 1));
      await t.enterText(
        find.widgetWithText(TextField, 'Catatan…'),
        'pin atm 123456',
      );
      await t.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('sepertinya berisi PIN'), findsOneWidget);

      // Ditutup sebelum tes selesai: isian yang belum disimpan jadi draf.
      Navigator.of(ctx, rootNavigator: true).pop();
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.pump();
      expect(r.settings.txnDraft?.txn.memo, 'pin atm 123456');
      await t.pump(const Duration(seconds: 6));
    });
  }

  test('pembatas tebakan PIN', () async {
    final r = Repository(null);
    r.settings.pin = '1234';
    final g = PinGuard(r);
    final t0 = DateTime(2026, 12, 7, 10);
    for (var i = 0; i < 4; i++) {
      expect(g.check('0000', t0), isFalse);
      expect(g.remaining(t0), isNull);
    }
    expect(g.check('0000', t0), isFalse);
    expect(g.remaining(t0)!.inSeconds, 30);
    // Selama menunggu, PIN benar pun ditolak.
    expect(g.check('1234', t0.add(const Duration(seconds: 10))), isFalse);
    expect(g.check('1234', t0.add(const Duration(seconds: 31))), isTrue);
    expect(g.fails, 0);
    expect(lockAfterLabel(300), '5 menit');
    expect(idleLockAfter(0, true), const Duration(minutes: 1));
    expect(idleLockAfter(-1, true), isNull);
    expect(idleLockAfter(300, false), isNull);
  });
}
