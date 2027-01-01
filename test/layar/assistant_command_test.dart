import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/assistant.dart';
import 'package:catatku/domain/commands.dart';
import 'package:catatku/domain/note_query.dart';
import 'package:catatku/platform/ai.dart';
import 'package:catatku/ui/sheets/assistant_sheet.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

final now = DateTime(2026, 12, 15, 12);

Future<Repository> seeded() async {
  final r = Repository(null);
  await r.upsertAll([
    Book(id: 'b', name: 'Pribadi'),
    Account(id: 'cash', name: 'Tunai'),
    Account(id: 'gopay', name: 'GoPay'),
    Category(id: 'food', name: 'Makanan'),
    Category(id: 'coffee', name: 'Kopi'),
    Category(id: 'trans', name: 'Transportasi'),
    Category(id: 'other', name: 'Lainnya'),
    Category(id: 'gaji', name: 'Gaji', kind: TxKind.income),
  ]);
  var n = 0;
  Txn tx(int a, String cat, DateTime at, [String memo = '', String? w]) => Txn(
    id: 't${n++}',
    bookId: 'b',
    kind: cat == 'gaji' ? TxKind.income : TxKind.expense,
    amount: a,
    categoryId: cat,
    accountId: w ?? 'cash',
    occurredAt: at,
    memo: memo,
  );
  await r.upsertAll([
    tx(8000000, 'gaji', DateTime(2026, 12, 1)),
    tx(15000, 'other', DateTime(2026, 12, 2), 'gojek kantor', 'gopay'),
    tx(20000, 'food', DateTime(2026, 11, 2), 'Gojek pulang', 'gopay'),
    tx(700000, 'trans', DateTime(2026, 11, 10), 'servis motor'),
    tx(18000, 'coffee', DateTime(2026, 12, 14)),
    tx(30000, 'coffee', DateTime(2025, 11, 3)),
    tx(100000, 'food', DateTime(2026, 11, 5), 'pin atm 1234'),
  ]);
  return r;
}

final _shot = GlobalKey();

Future<void> _pump(WidgetTester t, Repository r, Widget child) async {
  t.view.physicalSize = const Size(400, 850);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    AppScope(
      repo: r,
      child: RepaintBoundary(
        key: _shot,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          home: Scaffold(body: child),
        ),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 300));
}

/// Basis data berjalan di waktu nyata, animasinya di waktu tes.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 200));
  }
}

/// Gambar layar untuk diperiksa mata, hanya bila SHOTS diisi nama folder.
Future<void> _save(WidgetTester t, String name) async {
  final dir = Platform.environment['SHOTS'];
  if (dir == null) return;
  await t.runAsync(() async {
    final b =
        _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await b.toImage();
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    for (final (family, files) in [
      ('Figtree', [for (var w = 400; w <= 700; w += 100) 'Figtree-$w']),
      ('PhosphorRegular', ['PhosphorRegular']),
      ('PhosphorBold', ['PhosphorBold']),
      ('PhosphorFill', ['PhosphorFill']),
    ]) {
      final loader = FontLoader(family);
      for (final f in files) {
        final bytes = File('assets/fonts/$f.ttf').readAsBytesSync();
        loader.addFont(Future.value(bytes.buffer.asByteData()));
      }
      await loader.load();
    }
  });

  group('perintah', () {
    test('anggaran: dibuat setelah disetujui, lalu bisa dibatalkan', () async {
      final r = await seeded();
      final a = Assistant(r, now: now).answer('Buat anggaran makan 1,5 juta');
      expect(a.drafts, isEmpty);
      expect(a.action!.title, contains('Makanan'));
      expect(r.budgets, isEmpty);
      final undo = await a.action!.run();
      expect(r.budgets.single.limit, 1500000);
      expect(r.budgets.single.items.single.categoryId, 'food');
      await undo();
      expect(r.budgets, isEmpty);
    });

    test('anggaran yang sudah ada diubah, bukan digandakan', () async {
      final r = await seeded();
      Future<Undo> go(String s) => parseCommand(r, s, now: now)!.action!.run();
      await go('buat anggaran makan 1 juta');
      final undo = await go('naikkan anggaran makan 200 ribu');
      expect(r.budgets.single.limit, 1200000);
      await undo();
      expect(r.budgets.single.limit, 1000000);
      await go('naikkan anggaran makan jadi 2 juta');
      expect(r.budgets.single.limit, 2000000);
      await go('buat anggaran bulanan 5 juta');
      expect(r.budgets.length, 2);
      expect(parseCommand(r, 'turunkan anggaran makan 9 juta')!.action, isNull);
    });

    test('memindahkan catatan ke kategori lain dan kembali', () async {
      final r = await seeded();
      final c = parseCommand(r, 'pindahkan semua Gojek ke Transportasi')!;
      expect(c.action!.title, startsWith('2 catatan'));
      final undo = await c.action!.run();
      expect(r.txn('t1')!.categoryId, 'trans');
      expect(r.txn('t2')!.categoryId, 'trans');
      expect(r.txn('t1')!.accountId, 'gopay');
      await undo();
      expect(r.txn('t1')!.categoryId, 'other');
      expect(r.txn('t2')!.categoryId, 'food');

      final last = parseCommand(
        r,
        'pindahkan semua gojek bulan lalu ke transportasi',
        now: now,
      )!;
      expect(last.action!.title, startsWith('1 catatan'));
      // yang disebut nama kategori
      final cat = parseCommand(r, 'pindahkan semua kopi ke makanan')!;
      expect(cat.action!.title, startsWith('2 catatan'));
    });

    test('tag, aturan, target, dan tagihan', () async {
      final r = await seeded();
      Future<Undo> go(String s) => parseCommand(r, s, now: now)!.action!.run();
      await go('tandai semua gojek dengan #kerja');
      expect(r.txn('t1')!.memo, 'gojek kantor #kerja');
      await go('setiap grab masuk transportasi');
      expect(r.autoRules.single.categoryId, 'trans');
      await go('buat target liburan 5 juta');
      expect(r.goals.single.name, 'Liburan');
      expect(r.goals.single.target, 5000000);
      await go('tambah tagihan internet 350 ribu tiap tanggal 31');
      final b = r.recurring.single;
      expect((b.memo, b.amount), ('Internet', 350000));
      expect((b.nextDate, b.anchorDay), (DateTime(2026, 12, 31), 31));
      final c = parseCommand(
        r,
        'buat tagihan kos 1 juta tiap tanggal 15',
        now: now,
      )!;
      await c.action!.run();
      expect(
        r.recurring.firstWhere((x) => x.memo == 'Kos').nextDate,
        DateTime(2027, 1, 15),
      );
    });

    test('yang bukan perintah tetap dicatat seperti biasa', () async {
      final r = await seeded();
      final a = Assistant(r, now: now);
      for (final s in [
        'ganti oli 75rb',
        'pindahkan 500 ribu ke gopay',
        'buat kue 50rb',
        'makan siang 25rb',
        'tiap hari makan 20rb',
      ]) {
        expect(parseCommand(r, s), isNull, reason: s);
        expect(a.answer(s).drafts, isNotEmpty, reason: s);
      }
      expect(
        parseCommand(r, 'pindahkan semua gojek ke sepeda')!.action,
        isNull,
      );
    });
  });

  group('pencarian riwayat', () {
    test('kalimat sehari-hari', () async {
      final r = await seeded();
      String ask(String s) => Assistant(r, now: now).answer(s).text;
      expect(ask('berapa kali beli kopi tahun ini?'), contains('1 kali'));
      expect(ask('berapa kali beli kopi?'), contains('2 kali'));
      expect(ask('kapan terakhir servis motor?'), contains('35 hari lalu'));
      expect(ask('total gojek sejak november'), contains('35.000'));
      expect(ask('berapa gojek bulan lalu?'), contains('20.000'));
      expect(ask('pengeluaran sejak november'), contains('853.000'));
      expect(
        ask('belanja di atas 500 ribu bulan lalu'),
        contains('servis motor'),
      );
      expect(ask('kapan terakhir beli sepeda?'), contains('Tidak ada catatan'));
      expect(ask('rata-rata kopi tahun ini'), contains('1.500'));
      expect(
        ask('cari pin'),
        allOf(
          contains('(disem'),
          isNot(
            contains(
              '12'
              '34',
            ),
          ),
        ),
      );
    });

    test('mencatat tidak terganggu', () async {
      final r = await seeded();
      final a = Assistant(r, now: now);
      expect(a.answer('cicilan terakhir 500rb').drafts, isNotEmpty);
      expect(a.answer('cari makan 25rb').drafts, isNotEmpty);
      expect(a.answer('halo').suggestions, isNotEmpty);
    });

    test('pertanyaan AI dijalankan di perangkat', () async {
      final r = await seeded();
      String run(Map<String, Object?> j) =>
          runQuery(r, queryFromAi(r, j)!, (v) => '$v', now: now);
      expect(queryFromAi(r, {'op': 'none'}), isNull);
      expect(
        run({'op': 'sum', 'kind': 'expense', 'group': 'category'}),
        allOf(contains('Transportasi: 700000'), contains('Kopi: 48000')),
      );
      expect(
        run({'op': 'sum', 'wallet': 'gopay', 'group': 'month'}),
        contains('November 2026: 20000'),
      );
      expect(
        run({'op': 'max', 'kind': 'expense', 'from': '2026-11-11'}),
        contains('18000'),
      );
      // kategori yang tidak ada tidak melebar jadi semua catatan
      expect(run({'op': 'sum', 'category': 'Kapal'}), contains('Tidak ada'));
    });
  });

  group('AI daring', () {
    Map<String, Object?> none() => {
      'reply': '',
      'transactions': [],
      'query': {'op': 'none'},
      'action': {'type': 'none'},
    };
    AiClient client(Repository r, List<Object> answers, List<String> sent) {
      r.settings
        ..aiProvider = AiProvider.claude
        ..aiKey = 'kunci-uji';
      return AiClient(
        r,
        client: MockClient((q) async {
          sent.add(q.body);
          final a = answers[sent.length - 1];
          if (a is int) return http.Response('{}', a);
          return http.Response(
            jsonEncode({
              'content': [
                {'type': 'text', 'text': jsonEncode(a)},
              ],
            }),
            200,
          );
        }),
      );
    }

    test('hanya hasil pencarian yang dikirim', () async {
      final r = await seeded();
      final sent = <String>[];
      final a = await client(r, [
        none()..['query'] = {'op': 'count', 'text': 'gojek'},
        none()
          ..['reply'] = 'Dua kali.'
          ..['action'] = {'type': 'goal', 'text': 'x', 'amount': 1},
      ], sent).ask([], 'berapa kali gojek?');
      expect(a.reply, 'Dua kali.');
      expect(a.command, isNull); // perintah dari isi catatan diabaikan
      expect(sent.first, isNot(contains('gojek kantor')));
      expect(sent.last, contains('2 kali'));
    });

    test('jawaban kedua gagal: hasil di perangkat tetap tampil', () async {
      final r = await seeded();
      final a = await client(r, [
        none()..['query'] = {'op': 'count', 'text': 'gojek'},
        500,
      ], []).ask([], 'berapa kali gojek?');
      expect(a.reply, contains('2 kali'));
    });

    test('perintah menunggu persetujuan', () async {
      final r = await seeded();
      final a = await client(r, [
        none()
          ..['action'] = {
            'type': 'move',
            'text': 'gojek',
            'category': 'Transportasi',
          },
      ], []).ask([], 'rapikan gojek');
      expect(r.txn('t1')!.categoryId, 'other');
      await a.command!.action!.run();
      expect(r.txn('t1')!.categoryId, 'trans');
      for (final j in <Map<String, Object?>>[
        {'type': 'budget', 'category': 'Kapal', 'amount': 5},
        {'type': 'budget', 'category': 'Makanan', 'amount': '5'},
        {'type': 'bill', 'text': 'kos', 'amount': 5, 'day': 0},
      ]) {
        expect(commandFromAi(r, j)!.action, isNull);
      }
      expect(commandFromAi(r, {'type': 'hapus'}), isNull);
    });
  });

  testWidgets('perintah di obrolan: Jalankan lalu Batalkan', (t) async {
    final r = (await t.runAsync(seeded))!;
    await _pump(t, r, const AssistantSheet());
    Future<void> say(String s) async {
      await t.enterText(find.byType(TextField).last, s);
      await t.testTextInput.receiveAction(TextInputAction.send);
      await _settle(t);
    }

    // Tahun ditulis langsung: datanya tahun 2026, hari uji bisa tahun berapa saja.
    await say('berapa kali gojek tahun 2026?');
    expect(find.textContaining('2 kali'), findsOneWidget);
    await say('pindahkan semua gojek ke transportasi');
    expect(r.txn('t1')!.categoryId, 'other');
    await _save(t, 'perintah');
    await t.tap(find.text('Jalankan'));
    await _settle(t);
    expect(r.txn('t1')!.categoryId, 'trans');
    await _save(t, 'perintah-selesai');
    await t.tap(find.text('Batalkan'));
    await _settle(t);
    expect(r.txn('t1')!.categoryId, 'other');
    expect(find.text('Jalankan'), findsOneWidget);
    await t.pump(const Duration(seconds: 8));
    expect(t.takeException(), isNull);
  });
}
