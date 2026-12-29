// Perbaikan hasil perburuan bug v1.60.
import 'dart:convert';

import 'package:catatku/core/format.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/txn_links.dart';
import 'package:catatku/domain/bot_summary.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/quick_entry.dart';
import 'package:catatku/domain/csv_text.dart';
import 'package:catatku/domain/arisan.dart';
import 'package:catatku/domain/forecast.dart';
import 'package:catatku/domain/month.dart';
import 'package:catatku/domain/recap.dart';
import 'package:catatku/main.dart';
import 'package:catatku/platform/ai.dart';
import 'package:catatku/ui/sheets/csv_export.dart';
import 'package:catatku/ui/sheets/game.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:catatku/domain/game.dart';
import 'package:catatku/domain/vehicle.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  r.settings.onboarded = true;
  await r.removeSamples();
  return r;
}

Txn _out(String id, int amount, DateTime at, {String? cat}) => Txn(
  id: id,
  bookId: 'main',
  kind: TxKind.expense,
  amount: amount,
  occurredAt: at,
  categoryId: cat,
);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));
  final now = DateTime(2026, 12, 10, 12);

  group('angka', () {
    test('jumlah barang yang sangat kecil tidak menyisakan koma', () {
      expect(fmtQty(1.001), '1');
      expect(fmtQty(0.004), '0');
      expect(fmtQty(10.5), '10,5');
      expect(fmtQty(2.25), '2,25');
    });

    test('kalkulator tidak gagal untuk angka raksasa', () {
      expect(evalExpression('999999999999×999999999999'), 999999999999999);
      expect(evalExpression('10+5'), 15);
    });

    test('jumlah yang menempel dengan tanda DB', () {
      expect(parseLooseAmount('25000DB'), -25000);
      expect(parseLooseAmount('25.000 DB'), -25000);
      expect(parseLooseAmount('25000CR'), 25000);
    });
  });

  test('gaji dan THR untuk orang lain adalah pengeluaran', () {
    for (final s in ['gaji art 1,5jt', 'thr keponakan 100rb']) {
      expect(parseQuick(s, const [])?.kind, TxKind.expense, reason: s);
    }
    expect(parseQuick('gaji 5jt', const [])?.kind, TxKind.income);
    expect(parseQuick('thr 5jt', const [])?.kind, TxKind.income);
  });

  test('catatan bertanggal nanti tidak menaikkan rata-rata harian', () {
    final i = monthInsight(
      [
        _out('a', 100000, DateTime(2026, 12, 2)),
        _out('b', 3000000, DateTime(2026, 12, 28)),
      ],
      periodRange(PeriodType.month, 0, now),
      periodRange(PeriodType.month, -1, now),
      now,
    );
    expect(i.spentToDate, 100000);
    expect(i.dailyAvg, 10000);
    expect(i.projected, 310000 + 3000000);
  });

  test('semua cicilan yang menunggak disisihkan', () async {
    final r = await _repo();
    final range = periodRange(PeriodType.month, 0, now);
    final before = reservedUntil(r, range, now);
    await r.upsert(
      Debt(
          id: 'd',
          person: 'Bank',
          amount: 1200000,
          kind: DebtKind.owe,
          startDate: DateTime(2026, 9, 15),
        )
        ..tenor = 12
        ..installment = 100000,
    );
    final d = r.debts.single;
    final n = [
      for (var k = 1; k <= 12; k++)
        if (!dayOf(installmentDate(d, k)).isAfter(range.end)) k,
    ].length;
    expect(n, greaterThan(1));
    expect(reservedUntil(r, range, now) - before, 100000 * n);
  });

  test('iuran arisan masuk sisa bulan, perkiraan saldo, dan bot', () async {
    final r = await _repo();
    final range = periodRange(PeriodType.month, 0, now);
    final before = reservedUntil(r, range, now);
    await r.upsert(
      Arisan(
        id: 'a',
        name: 'RT',
        amount: 50000,
        members: ['Aku', 'B', 'C'],
        startDate: DateTime(2026, 12, 20),
      ),
    );
    expect(reservedUntil(r, range, now) - before, 50000);
    final f = forecastBalance(
      accounts: r.accounts,
      txns: r.allTxns,
      rules: const [],
      debts: const [],
      now: now,
      categoryName: (_) => '',
      arisans: arisanUnpaid(r, now, DateTime(2027, 1, 9)),
    );
    expect(f.events.map((e) => e.amount), [-50000]);
    expect(jsonEncode(buildBotSummary(r, now)), contains('Arisan RT'));
  });

  test('kilas balik membandingkan sampai tanggal yang sama', () async {
    final r = await _repo();
    await r.upsertAll([
      _out('a', 100, DateTime(2025, 12, 10, 20)),
      _out('b', 900, DateTime(2025, 12, 11)),
      _out('c', 200, DateTime(2026, 5, 1)),
    ]);
    expect(yearRecap(r, 2026, now).prevSpent, 100);
    expect(yearRecap(r, 2026, DateTime(2027, 1, 5)).prevSpent, 1000);
  });

  test('pembayaran utang yang diganti jenisnya tidak terhitung lagi', () async {
    final r = await _repo();
    await r.upsert(
      Debt(
        id: 'd',
        person: 'Budi',
        amount: 300000,
        kind: DebtKind.owe,
        paid: 100000,
      ),
    );
    final before = _out('p', 100000, now)..extra['debt_id'] = 'd';
    final t = _out('p', 100000, now)..extra['debt_id'] = 'd';
    t.kind = TxKind.income;
    await r.upsert(t);
    await syncReimburseAfterEdit(r, t, before: before);
    expect(r.debts.single.paid, 0);
    expect(debtIdOf(r.byId(tTxns, 'p')! as Txn), isNull);
  });

  test('tagihan rutin dari buku yang dihapus tetap terlihat', () async {
    final r = await _repo();
    await r.upsert(
      RecurringRule(
        id: 'rr',
        bookId: 'hilang',
        kind: TxKind.expense,
        amount: 5000,
        accountId: 'hilang',
        frequency: Frequency.month,
        nextDate: DateTime.now().subtract(const Duration(days: 1)),
      ),
    );
    r.runRecurring();
    final t = r.allTxns.singleWhere((t) => t.amount == 5000);
    expect(t.bookId, r.defaultBookId);
    expect(t.accountId, isNull);
  });

  test('ekspor CSV memuat kategori terbesar dari transaksi terbagi', () async {
    final r = await _repo();
    final c = r.rootsOf(TxKind.expense).take(2).toList();
    await r.upsert(
      _out('s', 30000, now)
        ..splits = [TxSplit(c[0].id, 10000), TxSplit(c[1].id, 20000)],
    );
    expect(exportCsv(r).split('\n').last, contains(c[1].name));
  });

  test('jawaban Claude yang terpotong diberitahukan', () async {
    final r = await _repo();
    r.settings
      ..aiProvider = AiProvider.claude
      ..aiKey = 'k';
    for (final why in ['max_tokens', 'schema_enforcement_failed']) {
      final ai = AiClient(
        r,
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'stop_reason': why,
              'content': [
                {'type': 'text', 'text': '{"reply":"Hal'},
              ],
            }),
            200,
          ),
        ),
      );
      await expectLater(ai.ask([], 'halo'), throwsA(isA<AiException>()));
    }
  });

  testWidgets('judul tantangan tetap memuat nominal saat disembunyikan', (
    t,
  ) async {
    final r = (await t.runAsync(_repo))!;
    r.settings.hideAmounts = true;
    t.view.physicalSize = const Size(420, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(CatatkuApp(repo: r));
    await t.pump(const Duration(seconds: 1));
    final tp = challengeTemplates.firstWhere(
      (x) => x.kind == ChallengeKind.save,
    );
    showPanel<void>(
      t.element(find.byType(Shell)),
      (_) => ChallengeSetup(tp),
    ).ignore();
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 250));
    }
    await t.runAsync(() async {
      await t.tap(find.text('Mulai tantangan'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await t.pump(const Duration(seconds: 1));
    expect(r.challenges.single.title, contains('100.000'));
    expect(r.challenges.single.title, isNot(contains('•')));
    await t.pump(const Duration(seconds: 6));
  });
}
