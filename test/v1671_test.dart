// Perbaikan hasil audit fungsi v1.67.1.
import 'package:catatku/core/format.dart';
import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/assistant.dart';
import 'package:catatku/domain/bot_summary.dart';
import 'package:catatku/domain/profiles.dart';
import 'package:catatku/domain/receipt.dart';
import 'package:catatku/domain/reminders.dart';
import 'package:catatku/domain/vehicle.dart';
import 'package:catatku/platform/ai.dart';
import 'package:catatku/platform/sync.dart';
import 'package:catatku/platform/telegram.dart';
import 'package:catatku/ui/sheets/asset_sheets.dart';
import 'package:catatku/ui/sheets/assistant_sheet.dart';
import 'package:catatku/ui/sheets/telegram_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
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

Debt _loan({int amount = 1000000, int tenor = 10, int pay = 100000}) =>
    Debt(
        id: 'd',
        person: 'Bank',
        amount: amount,
        kind: DebtKind.owe,
        startDate: DateTime(2026, 10, 15),
      )
      ..tenor = tenor
      ..installment = pay;

Finder _field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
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

class _FakeTelegram extends TelegramService {
  _FakeTelegram(super.repo, super.sync);
  @override
  bool get ready => true;
  @override
  Future<TelegramLink?> refresh() async => link;
  @override
  Future<InboxResult> processInbox([_]) async => InboxResult();
  void show(List<PendingReceipt> p) {
    pending = p;
    notifyListeners();
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('cicilan', () {
    test('cicilan terakhir hanya sebesar sisanya', () {
      final left = installmentsLeft(_loan(amount: 250000, tenor: 3)).toList();
      expect([for (final x in left) x.pay], [100000, 100000, 50000]);
      expect([for (final x in left) x.n], [1, 2, 3]);
    });

    test('yang terlewat tidak menghentikan pengingat berikutnya', () {
      final d = _loan();
      final now = DateTime(2026, 12, 27, 12);
      final next = installmentsLeft(d)
          .firstWhere((x) => x.date.difference(now).inDays >= 1);
      expect(next.n, greaterThan(1));
      final p = planReminders(
        settings: Settings()..remindBills = true,
        rules: const [],
        debts: [d],
        cards: const [],
        money: (v) => 'Rp$v',
        now: now,
      );
      expect(p.single.title, 'Besok bayar cicilan Bank');
      expect(p.single.body, 'Cicilan ke-${next.n} dari 10: Rp100000.');
      expect(dayOf(p.single.at), next.date.subtract(const Duration(days: 1)));
    });

    test('yang terlewat tidak menghilangkan cicilan dari bot', () async {
      final r = await _repo();
      final now = DateTime(2026, 12, 27, 12);
      await r.upsert(_loan());
      final bills = [
        for (final b in buildBotSummary(r, now)['bills'] as List)
          if ('${b['id']}'.startsWith('cicil:')) b,
      ];
      expect(bills, isNotEmpty);
      expect(bills.first['amt'], 100000);
      expect(bills.first['d'].compareTo('2026-12-27'), greaterThanOrEqualTo(0));
    });
  });

  test('asisten membandingkan pengeluaran sampai hari ini saja', () async {
    final r = await _repo();
    Txn out(String id, int v, DateTime at) => Txn(
      id: id,
      bookId: 'main',
      kind: TxKind.expense,
      amount: v,
      occurredAt: at,
    );
    await r.upsertAll([
      out('a', 100000, DateTime(2026, 11, 5)),
      out('b', 50000, DateTime(2026, 12, 5)),
      out('c', 900000, DateTime(2026, 12, 28)),
    ]);
    final s = Assistant(
      r,
      now: DateTime(2026, 12, 10, 12),
    ).answer('pengeluaran bulan ini?').text;
    expect(s, contains('950.000'));
    expect(s, contains('Sampai hari ini Rp 50.000'));
    expect(s, contains('turun 50%'));
  });

  test('profil awal tidak memakai buku yang sudah diarsipkan', () async {
    final r = await _repo();
    await r.upsert(Book(id: 'lama', name: 'Lama')..archived = true);
    r.settings.selectedBookId = 'lama';
    final p = starterProfiles.firstWhere((p) => p.key == 'student');
    await applyStarter(r, p, p.items, now: DateTime(2026, 12, 6));
    expect(r.recurring, isNotEmpty);
    expect(r.recurring.where((x) => x.bookId == 'lama'), isEmpty);
  });

  test('nama panjang tidak memotong emoji', () {
    expect(clipText('abc', 3), 'abc');
    expect(clipText('abcd', 3), 'abc');
    expect(clipText('ab😀', 3), 'ab');
    expect(clipText('a😀b', 3), 'a😀');
    final m = parseReceipt('${'A' * 39}😀 JAYA\nTotal 55.000').merchant;
    expect(m, 'A' * 39);
  });

  testWidgets('menyimpan barang lama tidak mengubah hitungannya', (t) async {
    final r = Repository(null);
    OwnedAsset make(String id, AssetTrend trend) => OwnedAsset(
      id: id,
      name: id,
      cost: 1000000,
      boughtAt: DateTime(2026),
      trend: trend,
      lifeMonths: 15,
    );
    for (final trend in [AssetTrend.straight, AssetTrend.rising]) {
      final a = make(trend.name, trend);
      await r.upsert(a);
      await _pump(
        t,
        r,
        Builder(
          builder: (c) => TextButton(
            onPressed: () => openAssetEditor(c, existing: a),
            child: const Text('buka'),
          ),
        ),
      );
      await t.tap(find.text('buka'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Simpan'));
      await t.pumpAndSettle();
      await t.tap(find.text('Simpan'));
      await t.pumpAndSettle();
      final saved = r.assets.firstWhere((x) => x.id == trend.name);
      expect(saved.lifeMonths, 15);
      if (trend == AssetTrend.rising) expect(saved.growth, 0);
      await t.pump(const Duration(seconds: 5));
    }
  });

  testWidgets('total struk Telegram tidak pindah ke struk berikutnya', (
    t,
  ) async {
    final r = Repository(null);
    PendingReceipt p(String id) =>
        PendingReceipt(inboxId: id, at: DateTime(2026, 12, 8), caption: id);
    final tg = _FakeTelegram(r, SyncService(r))
      ..link = TelegramLink({'tg_name': '@contoh', 'inbox_pubkey': 'x'})
      ..pending = [p('satu'), p('dua')];
    TelegramService.instance = tg;
    await _pump(t, r, const Column(children: [TelegramSheet()]));
    final total = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'Total, mis. 125rb',
    );
    await t.enterText(total.first, '77000');
    tg.show([p('dua')]);
    await t.pump();
    expect(t.widget<TextField>(total).controller!.text, isEmpty);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('kunci AI tidak terbawa ke penyedia lain', (t) async {
    final r = Repository(null);
    r.settings
      ..aiProvider = AiProvider.gemini
      ..aiKey = 'kunci-gemini';
    await _pump(t, r, const Column(children: [AiSettingsSheet()]));
    String key() => t.widget<TextField>(_field('Kunci API')).controller!.text;
    expect(key(), 'kunci-gemini');
    await t.tap(find.text('Anthropic Claude'));
    await t.pump();
    expect(key(), isEmpty);
    await t.tap(find.text('Google Gemini'));
    await t.pump();
    expect(key(), 'kunci-gemini');
  });
}
