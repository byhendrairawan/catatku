import 'dart:convert';

import 'package:catatku/data/inbox_crypto.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/bot_summary.dart';
import 'package:catatku/domain/telegram_inbox.dart';
import 'package:flutter_test/flutter_test.dart';

import '../layar/assistant_test.dart' show seeded;

// Vektor uji yang sama dengan supabase/functions/telegram-bot/bot_test.ts.
const vault = 'AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8=';
const pub = '6wTEbJJS0EGEZLg2UhvtJpVRhjhV6cOVCSyRiqu6dEg=';
// Dienkripsi oleh bot (Deno, WebCrypto) untuk kunci publik di atas.
const denoBlob =
    'AV/Sp4h0EsRmbCdcw0qViP4e0X0FjsmmyOeiVGNMhBwevRRJgbdzZuMwrO64w9OV4FZ7WovPyNMcDaCJEkXtHGp9Js0+lB4yAxlxZ7h91elLQCyl0YbloVF8Ir1upvmZVqMhgSy3Oj73Z8axLmS8IQLKgsa4LbgT+H0kP2w=';

void main() {
  group('kunci kotak masuk', () {
    test('diturunkan tetap dari kunci brankas', () async {
      final k = await InboxKey.fromVaultKey(vault);
      expect(k.publicKey, pub);
      final other = await InboxKey.fromVaultKey(
        base64Encode(List.filled(32, 9)),
      );
      expect(other.publicKey, isNot(pub));
    });

    test('membuka kiriman yang dienkripsi bot (Deno)', () async {
      final k = await InboxKey.fromVaultKey(vault);
      final j = jsonDecode(await k.open(denoBlob));
      expect(j['text'], 'makan 25rb');
      expect(j['at'], '2026-12-08T05:00:00.000Z');
    });

    test('kunci lain atau data rusak ditolak', () async {
      final other = await InboxKey.fromVaultKey(
        base64Encode(List.filled(32, 9)),
      );
      await expectLater(other.open(denoBlob), throwsA(anything));
      final bad = base64Decode(denoBlob)..[60] ^= 1;
      final k = await InboxKey.fromVaultKey(vault);
      await expectLater(k.open(base64Encode(bad)), throwsA(anything));
      await expectLater(k.open('AAAA'), throwsFormatException);
    });

    test('seal lalu open', () async {
      final k = await InboxKey.fromVaultKey(vault);
      final b = await InboxKey.seal('halo', k.publicKey);
      expect(await k.open(b), 'halo');
    });
  });

  group('kiriman menjadi transaksi', () {
    late Repository r;
    setUp(() async => r = await seeded());

    test('teks: beberapa transaksi, id tetap, kategori pengguna', () {
      final j = {
        't': 'text',
        'text': 'kopi 18rb, gaji 8jt',
        'at': '2026-12-08T05:00:00.000Z',
      };
      final a = txnsFromText(r, 'inbox-1', j);
      expect(a.map((t) => t.amount), [18000, 8000000]);
      expect(a.map((t) => t.categoryId), ['coffee', 'gaji']);
      expect(a.map((t) => t.kind), [TxKind.expense, TxKind.income]);
      expect(a.first.accountId, 'cash');
      expect(a.first.bookId, 'b');
      expect(a.first.extra['via'], viaTelegram);
      expect(a.first.occurredAt, DateTime.utc(2026, 12, 8, 5).toLocal());
      // Perangkat lain memproses kiriman yang sama: id sama, tidak dobel.
      expect(
        txnsFromText(r, 'inbox-1', j).map((t) => t.id),
        a.map((t) => t.id),
      );
      expect(a[0].id, isNot(a[1].id));
      expect(txnsFromText(r, 'inbox-2', j).first.id, isNot(a.first.id));
    });

    test('struk: keterangan, hasil bot, OCR, atau perlu diisi', () {
      PendingReceipt p(Map<String, dynamic> j) =>
          pendingFrom('s1', {'at': '2026-12-08T05:00:00.000Z', ...j});
      final cap = txnFromReceipt(r, p({'caption': 'kopi 45rb'}))!;
      expect([cap.amount, cap.categoryId, cap.memo], [45000, 'coffee', 'kopi']);

      final ai = txnFromReceipt(
        r,
        p({'merchant': 'Kopi Kenangan', 'date': '2026-12-07'}),
        total: 32000,
        attachment: '/struk/a.jpg',
      )!;
      expect(
        [ai.amount, ai.memo, ai.categoryId],
        [32000, 'Kopi Kenangan', 'coffee'],
      );
      expect(ai.occurredAt.day, 7);
      expect(ai.attachment, '/struk/a.jpg');
      expect(ai.id, inboxTxnId('s1', 0));

      final ocr = txnFromReceipt(
        r,
        p({}),
        ocrText: 'INDOMARET\nSABUN 10.000\nTOTAL 25.500\nTUNAI 30.000',
      )!;
      expect(ocr.amount, 25500);

      expect(txnFromReceipt(r, p({'caption': 'struk tadi'})), isNull);
    });
  });

  group('ringkasan untuk bot', () {
    test('berisi angka total tanpa catatan transaksi', () async {
      final r = await seeded();
      await r.upsertAll([
        Budget(
          id: 'bud',
          name: 'Kopi',
          limit: 100000,
          items: [BudgetItem('coffee', 100000)],
        ),
        RecurringRule(
          id: 'net',
          bookId: 'b',
          kind: TxKind.expense,
          amount: 54000,
          categoryId: 'other',
          memo: 'Netflix',
          frequency: Frequency.month,
          nextDate: DateTime(2026, 12, 16),
        ),
      ]);
      final s = buildBotSummary(r, DateTime(2026, 12, 15, 12));
      final text = jsonEncode(s);
      expect(text, isNot(contains('pin atm')));
      expect(text, isNot(contains('nasi padang')));
      expect(s['today'], '2026-12-15');
      expect(
        s['total'],
        8000000 - 50000 - 1500000 - 18000 - 22000 - 30000 - 100000,
      );
      expect((s['days'] as List).first, {
        'd': '2026-12-15',
        'out': 22000,
        'in': 0,
        'top': [
          ['Kopi', 22000],
        ],
      });
      expect((s['days'] as List).length, 8);
      final m = s['month'] as Map;
      expect(
        [m['label'], m['out'], m['in']],
        ['Desember 2026', 1590000, 8000000],
      );
      final b = (s['budgets'] as List).single as Map;
      expect([b['n'], b['cap'], b['spent']], ['Kopi', 100000, 40000]);
      final bill = (s['bills'] as List).first as Map;
      expect(
        [bill['n'], bill['amt'], bill['d']],
        ['Netflix', 54000, '2026-12-16'],
      );
      expect(utf8.encode(text).length, lessThan(65536));
    });
  });
}
