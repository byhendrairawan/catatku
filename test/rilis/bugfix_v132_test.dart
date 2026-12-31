// Regresi perburuan bug dan percepatan v1.32.
import 'dart:math';

import 'package:catatku/core/format.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/fast_gcm.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/quick_entry.dart';
import 'package:catatku/domain/csv_text.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/month.dart';
import 'package:catatku/domain/reminders.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/screens/settings_screen.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/fx.dart' show holdCelebrations;
import 'package:catatku/ui/widgets/common.dart';
import 'package:cryptography/dart.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

import '../fixtures/surfaces.dart' show loadAppFonts;

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  await r.removeSamples();
  return r;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });
  setUp(() => holdCelebrations++);
  tearDown(() => holdCelebrations--);

  test('enkripsi cepat sama persis dengan paket cryptography', () async {
    final rnd = Random(7);
    List<int> bytes(int n) => List.generate(n, (_) => rnd.nextInt(256));
    final key = bytes(32);
    final fast = FastGcm(key);
    final ref = DartAesGcm.with256bits();
    for (final n in [0, 1, 15, 16, 17, 255, 510, 4099]) {
      final clear = bytes(n), nonce = bytes(12);
      final box = await ref.encrypt(
        clear,
        secretKey: SecretKey(key),
        nonce: nonce,
      );
      final mine = fast.encrypt(clear, nonce);
      expect(mine, box.concatenation(), reason: 'panjang $n');
      expect(fast.decrypt(mine), clear);
      for (final at in {0, 12, mine.length - 1}) {
        final bad = Uint8List.fromList(mine)..[at] ^= 1;
        expect(fast.decrypt(bad), isNull, reason: 'diubah di $at');
      }
    }
  });

  group('perhitungan', () {
    final now = DateTime(2026, 12, 18, 10);

    test('pengguna baru tidak mendapat sisa anggaran dari bulan kosong', () {
      final b = Budget(id: 'b', name: 'B', limit: 1000000)..rollover = true;
      // Anggaran lama: belum ada tanggal mulai bergulir.
      b.extra.remove('rollover_from');
      Txn t(DateTime at) => Txn(
        id: '$at',
        bookId: 'x',
        kind: TxKind.expense,
        amount: 200000,
        occurredAt: at,
      );
      final cur = t(DateTime(2026, 12, 3)), old = t(DateTime(2026, 11, 3));
      int carry(List<Txn> l) =>
          budgetUsage(b, l, now, since: l.last.occurredAt).carry;
      expect(carry([cur]), 0);
      expect(carry([cur, old]), 800000);
    });

    test('utang yang lewat tempo tetap disisihkan', () async {
      final r = await _repo();
      final range = periodRange(PeriodType.month, 0, now);
      final before = reservedUntil(r, range, now);
      await r.upsert(
        Debt(
          id: 'd',
          person: 'Budi',
          amount: 300000,
          kind: DebtKind.owe,
          due: DateTime(2026, 12, 1),
        ),
      );
      expect(reservedUntil(r, range, now) - before, 300000);
    });

    test('pengingat yang paling dekat tidak terbuang oleh batas jumlah', () {
      final p = planReminders(
        settings: Settings()
          ..remindDaily = true
          ..remindBills = true,
        rules: const [],
        debts: [
          for (var i = 0; i < 80; i++)
            Debt(
              id: 'd$i',
              person: 'P$i',
              amount: 1,
              kind: DebtKind.owe,
              due: DateTime(2026, 12, 25 - (i == 79 ? 5 : 0)),
            ),
        ],
        money: (v) => '$v',
        now: now,
      );
      expect(p.length, lessThanOrEqualTo(maxReminders));
      expect(p.any((x) => x.daily), isTrue);
      expect(p.any((x) => x.key.startsWith('debt:d79:')), isTrue);
    });

    test('saldo semua dompet dihitung benar dalam sekali jalan', () async {
      final r = await _repo();
      final a = r.accounts.first;
      final b = Account(id: 'b', name: 'B', icon: 'bank', color: 0)
        ..initialBalance = 500;
      await r.upsert(b);
      final a0 = r.balanceOf(a);
      Txn t(String id, TxKind k, int v, String from, [String? to]) => Txn(
        id: id,
        bookId: r.defaultBookId,
        kind: k,
        amount: v,
        accountId: from,
        toAccountId: to,
        occurredAt: now,
      );
      await r.upsertAll([
        t('1', TxKind.expense, 100, a.id),
        t('2', TxKind.income, 1000, a.id),
        t('3', TxKind.transfer, 300, a.id, 'b'),
      ]);
      expect(r.balanceOf(a) - a0, 600);
      expect(r.balanceOf(b), 800);
    });
  });

  group('membaca teks', () {
    test('kata pendek tidak menebak kategori dari potongan kata', () async {
      final r = await _repo();
      String? cat(String s) =>
          r.category(parseQuick(s, r.categories)?.categoryId)?.name;
      final coffee = cat('coffee 25rb');
      expect(coffee, isNot(cat('fee 25rb')));
    });

    test('CSV: catatan berbaris banyak tetap satu sel', () {
      expect(parseCsv('a,b\n1,"baris satu\nbaris ""dua"""\n2,x'), [
        ['a', 'b'],
        ['1', 'baris satu\nbaris "dua"'],
        ['2', 'x'],
      ]);
      // Kutip yang tidak ditutup tidak menelan baris sesudahnya.
      expect(parseCsv('a,b\n1,"rusak\n2,x').length, 3);
    });

    test('tanggal mustahil ditolak, nominal desimal tidak dikali 100', () {
      expect(parseLooseDate('31/02/2026'), isNull);
      expect(parseLooseDate('12/25/2026'), DateTime(2026, 12, 25));
      expect(parseLooseDate('05/12/2026'), DateTime(2026, 12, 5));
      // Sen dibulatkan sama seperti catat cepat (v1.93).
      expect(parseLooseAmount('10.000,5'), 10001);
      expect(parseLooseAmount('10,000.50'), 10001);
      expect(parseLooseAmount('10,000.49'), 10000);
      expect(parseLooseAmount('1.250.000'), 1250000);
    });

    test('jumlah barang: titik ribuan dan koma desimal', () {
      expect(parseQty('1.000'), 1000);
      expect(parseQty('1,5'), 1.5);
      expect(parseQty('0.5'), .5);
      expect(parseQty('-2'), -2);
      expect(parseQty(''), 0);
    });
  });

  test('tema yang sama memakai objek yang sama', () {
    expect(
      identical(buildTheme(Brightness.dark), buildTheme(Brightness.dark)),
      isTrue,
    );
  });

  test('ketukan kedua saat masih menyimpan diabaikan', () async {
    var n = 0;
    Future<void> save() async {
      n++;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    final key = Object();
    await Future.wait([once(key, save), once(key, save)]);
    expect(n, 1);
    await once(key, save);
    expect(n, 2);
    // Gagal menyimpan tidak mengunci tombolnya.
    await expectLater(once(key, () => throw StateError('x')), throwsStateError);
    await once(key, save);
    expect(n, 3);
  });

  testWidgets('huruf pintasan tidak aktif saat mengetik', (t) async {
    t.view.physicalSize = const Size(1366, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final r = (await t.runAsync(_repo))!;
    r.settings.onboarded = true;
    await t.pumpWidget(CatatkuApp(repo: r));
    await t.pump(const Duration(seconds: 1));
    final shell = t.state<ShellState>(find.byType(Shell));

    await t.sendKeyEvent(LogicalKeyboardKey.digit5);
    await t.pump(const Duration(seconds: 1));
    expect(shell.tab, 4, reason: 'pintasan tetap bekerja di luar kolom teks');

    await t.tap(
      find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.byType(TextField),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    await t.sendKeyEvent(LogicalKeyboardKey.digit1);
    await t.sendKeyEvent(LogicalKeyboardKey.keyN);
    await t.pump(const Duration(seconds: 1));
    expect(shell.tab, 4);
    expect(find.text('Simpan'), findsNothing);
    await t.pump(const Duration(seconds: 6));
  });
}
