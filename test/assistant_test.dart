import 'dart:convert';
import 'dart:io';

import 'package:catatku/core/format.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/assistant.dart';
import 'package:catatku/main.dart';
import 'package:catatku/platform/ai.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

final now = DateTime(2026, 12, 15, 12);

Future<Repository> seeded() async {
  final r = Repository(null);
  await r.upsertAll([
    Book(id: 'b', name: 'Pribadi'),
    Account(id: 'cash', name: 'Tunai'),
    Category(id: 'food', name: 'Makanan'),
    Category(id: 'coffee', name: 'Kopi'),
    Category(id: 'trans', name: 'Transportasi'),
    Category(id: 'other', name: 'Lainnya'),
    Category(id: 'gaji', name: 'Gaji', kind: TxKind.income),
  ]);
  var n = 0;
  Txn tx(TxKind k, int a, String cat, DateTime at, [String memo = '']) => Txn(
    id: 't${n++}',
    bookId: 'b',
    kind: k,
    amount: a,
    categoryId: cat,
    accountId: 'cash',
    occurredAt: at,
    memo: memo,
  );
  await r.upsertAll([
    tx(TxKind.income, 8000000, 'gaji', DateTime(2026, 12, 1)),
    tx(TxKind.expense, 50000, 'food', DateTime(2026, 12, 2), 'nasi padang'),
    tx(
      TxKind.expense,
      1500000,
      'trans',
      DateTime(2026, 12, 10),
      'servis motor',
    ),
    tx(TxKind.expense, 18000, 'coffee', DateTime(2026, 12, 14)),
    tx(TxKind.expense, 22000, 'coffee', DateTime(2026, 12, 15)),
    tx(TxKind.expense, 30000, 'coffee', DateTime(2026, 11, 3)),
    tx(TxKind.expense, 100000, 'food', DateTime(2026, 11, 5), 'pin atm 1234'),
  ]);
  return r;
}

void main() {
  group('asisten offline', () {
    test('pesan transaksi jadi draf, bukan langsung tersimpan', () async {
      final r = await seeded();
      final n = r.allTxns.length;
      final a = Assistant(r, now: now).answer('kopi 18rb, parkir 2rb');
      expect(a.drafts.map((d) => d.amount), [18000, 2000]);
      expect(a.drafts.first.categoryId, 'coffee');
      expect(r.allTxns.length, n);
    });

    test('pertanyaan pengeluaran per kategori dan periode', () async {
      final r = await seeded();
      final a = Assistant(r, now: now);
      expect(
        a.answer('berapa pengeluaran kopi bulan ini?').text,
        contains('40.000'),
      );
      expect(a.answer('pengeluaran kopi bulan lalu?').text, contains('30.000'));
      expect(a.answer('pengeluaran hari ini?').text, contains('22.000'));
      expect(a.answer('pemasukan bulan ini?').text, contains('8.000.000'));
      // pertanyaan berisi angka tetap dijawab, bukan jadi draf
      expect(a.answer('total pengeluaran 2026?').drafts, isEmpty);
    });

    test('kategori terbesar dan saldo', () async {
      final r = await seeded();
      final a = Assistant(r, now: now);
      final top = a.answer('kategori terbesar bulan ini');
      expect(top.text.split('\n')[1], contains('Transportasi'));
      expect(a.answer('saldo saya').text, contains('Tunai'));
    });

    test('insight bulanan dan tips', () async {
      final r = await seeded();
      final a = Assistant(r, now: now);
      final ins = a.monthlyInsights().join('\n');
      expect(ins, contains('1.590.000')); // total belanja Desember
      expect(ins, contains('Transportasi'));
      expect(ins, contains('servis motor'));
      expect(ins, contains('hari tanpa belanja'));
      expect(a.tips(), isNotEmpty);
      expect(a.answer('insight bulan ini').text, startsWith('• '));
    });

    test('ringkasan untuk AI tanpa daftar catatan dan tanpa PIN', () async {
      final r = await seeded();
      final sum = Assistant(r, now: now).summaryForAi();
      expect(sum, contains('servis motor')); // transaksi terbesar
      expect(sum, isNot(contains('nasi padang')));
      // PIN tidak ikut walau catatannya yang terbesar.
      await r.upsert(r.txn('t2')!..memo = 'pin atm 1234');
      final again = Assistant(r, now: now).summaryForAi();
      expect(again, contains('Transaksi terbesar'));
      expect(again, isNot(contains('1234')));
    });

    test('tanpa catatan: insight memberi petunjuk', () async {
      final r = Repository(null);
      expect(
        Assistant(r, now: now).monthlyInsights().single,
        contains('Belum ada'),
      );
    });
  });

  group('AI daring', () {
    test('JSON jawaban diubah jadi draf yang valid', () async {
      final r = await seeded();
      final a = parseAiJson(
        jsonEncode({
          'reply': 'Siap',
          'transactions': [
            {
              'type': 'expense',
              'amount': 25000,
              'category': 'makanan',
              'note': 'bakso',
              'date': '2026-12-14',
            },
            {
              'type': 'income',
              'amount': 8000000,
              'category': 'Gaji',
              'note': '',
              'date': '',
            },
            {
              'type': 'expense',
              'amount': 0,
              'category': '',
              'note': 'nol',
              'date': '',
            },
            {
              'type': 'expense',
              'amount': 5000,
              'category': 'tidak ada',
              'note': 'x',
              'date': '2030-01-01',
            },
          ],
        }),
        r,
        now: now,
      );
      expect(a.reply, 'Siap');
      expect(a.drafts.length, 3);
      expect(a.drafts[0].categoryId, 'food');
      expect(a.drafts[0].date, DateTime(2026, 12, 14, 12));
      expect(a.drafts[1].categoryId, 'gaji');
      expect(a.drafts[2].categoryId, isNull);
      expect(a.drafts[2].date, isNull); // tanggal masa depan diabaikan
      expect(parseAiJson('bukan json', r).reply, 'bukan json');
    });

    test('Claude: header, model bawaan, structured output', () async {
      final r = await seeded();
      r.settings
        ..aiProvider = AiProvider.claude
        ..aiKey = 'kunci-uji';
      late Map<String, dynamic> body;
      late Map<String, String> headers;
      final c = AiClient(
        r,
        client: MockClient((q) async {
          expect(q.url.toString(), 'https://api.anthropic.com/v1/messages');
          headers = q.headers;
          body = jsonDecode(q.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'stop_reason': 'end_turn',
              'content': [
                {
                  'type': 'text',
                  'text': jsonEncode({
                    'reply': 'Dicatat',
                    'transactions': [
                      {
                        'type': 'expense',
                        'amount': 18000,
                        'category': 'Kopi',
                        'note': 'kopi',
                        'date': '',
                      },
                    ],
                  }),
                },
              ],
            }),
            200,
          );
        }),
      );
      final a = await c.ask([
        ChatTurn(false, 'Hai'),
        ChatTurn(true, 'halo'),
        ChatTurn(false, 'ya?'),
      ], 'kopi 18rb');
      expect(headers['x-api-key'], 'kunci-uji');
      expect(headers['anthropic-version'], isNotEmpty);
      expect(body['model'], 'claude-opus-5-5');
      expect(body['output_config']['format']['type'], 'json_schema');
      final msgs = body['messages'] as List;
      expect(msgs.first['role'], 'user'); // sapaan asisten di awal dibuang
      expect(msgs.last['content'], 'kopi 18rb');
      expect(body['system'], contains('Kopi'));
      expect(a.drafts.single.categoryId, 'coffee');
    });

    test('Gemini: skema huruf besar dan galat kuota', () async {
      final r = await seeded();
      r.settings
        ..aiProvider = AiProvider.gemini
        ..aiKey = 'kunci';
      var calls = 0;
      final c = AiClient(
        r,
        client: MockClient((q) async {
          calls++;
          expect(q.url.path, contains('gemini-flash-latest:generateContent'));
          expect(q.headers['x-goog-api-key'], 'kunci');
          final b = jsonDecode(q.body);
          expect(b['generationConfig']['responseSchema']['type'], 'OBJECT');
          expect(
            b['generationConfig']['responseSchema'].toString(),
            isNot(contains('additionalProperties')),
          );
          if (calls == 2) {
            return http.Response(
              jsonEncode({
                'error': {'message': 'quota'},
              }),
              429,
            );
          }
          return http.Response(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {
                        'text': jsonEncode({
                          'reply': 'Belanjamu naik.',
                          'transactions': [],
                        }),
                      },
                    ],
                  },
                },
              ],
            }),
            200,
          );
        }),
      );
      expect((await c.ask([], 'insight?')).reply, 'Belanjamu naik.');
      await expectLater(
        c.ask([], 'lagi'),
        throwsA(
          isA<AiException>().having((e) => e.message, 'm', contains('Kuota')),
        ),
      );
    });
  });

  testWidgets('layar asisten: catat lewat chat lalu simpan', (t) async {
    await t.runAsync(() => initializeDateFormatting('id_ID'));
    await t.runAsync(() async {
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
      for (final f in ['Regular', 'Bold', 'Fill']) {
        await load('Phosphor$f', ['Phosphor$f.ttf']);
      }
    });
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final r = (await t.runAsync(
      () => Repository.open(
        () => newDatabaseFactoryMemory().openDatabase('a.db'),
      ),
    ))!;
    r.settings.onboarded = true;
    await t.pumpWidget(CatatkuApp(repo: r));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Asisten').first);
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    final n = r.allTxns.length;
    await t.enterText(find.byType(TextField).last, 'bakso 20rb dan es teh 5rb');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Simpan semua'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 400));
    await t.ensureVisible(find.text('Simpan semua'));
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.text('Simpan semua'));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(r.allTxns.length, n + 2);
    expect(r.allTxns.map((x) => x.amount), containsAll([20000, 5000]));

    await t.enterText(find.byType(TextField).last, 'pengeluaran hari ini?');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await t.pump(const Duration(milliseconds: 300));
    // Jawabannya total hari ini, termasuk data contoh bertanggal hari ini.
    final now = DateTime.now();
    final total = r.allTxns
        .where(
          (x) =>
              x.kind == TxKind.expense &&
              x.personal &&
              ymd(x.occurredAt) == ymd(now),
        )
        .fold(0, (a, x) => a + x.amount);
    expect(find.textContaining(Money(r.settings).num(total)), findsWidgets);
    expect(t.takeException(), isNull);
  });
}
