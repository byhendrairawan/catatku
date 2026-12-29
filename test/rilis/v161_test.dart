// Perbaikan hasil perburuan bug v1.61.
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/arisan.dart';
import 'package:catatku/domain/assistant.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/forecast.dart';
import 'package:catatku/domain/game.dart';
import 'package:catatku/domain/schedule.dart';
import 'package:catatku/domain/txn_filter.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/screens/history_screen.dart';
import 'package:catatku/ui/screens/stats_screen.dart';
import 'package:catatku/ui/sheets/game.dart';
import 'package:catatku/ui/sheets/goal_sheets.dart';
import 'package:catatku/ui/sheets/vehicles.dart';
import 'package:catatku/ui/sheets/wish_sheet.dart';
import 'package:catatku/ui/widgets/common.dart';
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

Txn _t(
  String id,
  int amount,
  DateTime at, {
  String? cat,
  TxKind kind = TxKind.expense,
  String book = 'main',
  String? account,
}) => Txn(
  id: id,
  bookId: book,
  kind: kind,
  amount: amount,
  occurredAt: at,
  categoryId: cat,
  accountId: account,
);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));
  final now = DateTime(2026, 12, 10, 12);

  group('arisan mingguan', () {
    Future<(Repository, Arisan)> weekly() async {
      final r = await _repo();
      final a = Arisan(
        id: 'a',
        name: 'Kantor',
        amount: 50000,
        members: ['Aku', 'Ani', 'Budi', 'Cici', 'Dedi'],
        startDate: DateTime(2026, 12, 11),
        frequency: Frequency.week,
      );
      await r.upsert(a);
      return (r, a);
    }

    test('jadwal uang memuat semua putaran sebulan', () async {
      final (r, a) = await weekly();
      List<int> rounds() => [
        for (final x in moneySchedule(r, now).whereType<ArisanPayDue>())
          x.round,
      ];
      expect(rounds(), [0, 1, 2, 3, 4]);
      // Yang terdekat sudah dibayar: putaran berikutnya tetap tampil.
      await payArisan(r, a, 0, r.accounts.first.id, at: now);
      expect(rounds(), [1, 2, 3, 4]);
    });

    test(
      'iuran yang lewat tidak dihitung dua kali di perkiraan saldo',
      () async {
        final (r, a) = await weekly();
        final acc = r.accounts.first.id;
        await r.upsertAll([
          for (var i = 1; i <= 20; i++)
            _t('d$i', 10000, DateTime(2026, 12, 10 - i, 9), account: acc),
        ]);
        for (var i = 0; i < 5; i++) {
          await payArisan(r, a, i, acc, at: DateTime(2026, 12, 9 - i, 9));
        }
        expect(
          typicalDailySpend(r.allTxns, now, {acc}, skip: arisanPayIds(r)),
          10000,
        );
      },
    );
  });

  test('anggaran buku sendiri tidak ditambah anggaran semua buku', () {
    final all = Budget(id: 'a', name: 'Semua', limit: 5000000);
    final own = Budget(id: 'b', bookId: 'b1', name: 'Rumah', limit: 3000000);
    expect(overallMonthlyBudget([all, own], 'b1'), 3000000);
    expect(overallMonthlyBudget([all, own], 'b2'), 5000000);
    expect(overallMonthlyBudget([all, own], null), 5000000);
  });

  group('asisten', () {
    test('nama bulan dan tahun', () {
      (PeriodType, int, String) p(String s, {int start = 1}) =>
          periodOf(s, now: now, monthStart: start);
      expect(p('pengeluaran november?'), (
        PeriodType.month,
        -1,
        'November 2026',
      ));
      expect(p('belanja januari'), (PeriodType.month, -11, 'Januari 2026'));
      expect(p('belanja des 2025').$2, -12);
      expect(p('belanja maret tahun lalu').$2, -21);
      expect(p('agt').$2, -4);
      expect(p('total pengeluaran 2025?'), (PeriodType.year, -1, 'tahun 2025'));
      // Bulan mulai tanggal 25: 10 Desember masih di periode November.
      expect(p('pengeluaran november', start: 25).$2, 0);
      expect(p('pengeluaran desember', start: 25).$2, -11);
      expect(p('pengeluaran bulan lalu').$2, -1);
      // "meja" dan "sepatu" bukan nama bulan.
      expect(p('belanja meja dan sepatu').$3, 'bulan ini');
    });

    test('menjawab bulan yang disebut', () async {
      final r = await _repo();
      await r.upsertAll([
        _t('a', 70000, DateTime(2026, 11, 5)),
        _t('b', 20000, DateTime(2026, 12, 5)),
        _t('c', 100000, DateTime(2026, 12, 1), kind: TxKind.income),
      ]);
      final a = Assistant(r, now: now);
      expect(a.answer('pengeluaran november?').text, contains('70.000'));
      final x = a.answer('pengeluaran november 2026');
      expect(x.drafts, isEmpty);
      expect(x.text, contains('70.000'));
      expect(a.answer('kopi 25rb').drafts, hasLength(1));
      final both = a.answer('pemasukan dan pengeluaran bulan ini?').text;
      expect(both, contains('100.000'));
      expect(both, contains('20.000'));
      expect(both, contains('Sisa Rp 80.000'));
    });

    test('insight tidak menghitung catatan bertanggal nanti', () async {
      final r = await _repo();
      await r.upsertAll([
        _t('a', 20000, DateTime(2026, 12, 8)),
        _t('b', 9000000, DateTime(2026, 12, 28))..memo = 'Sewa',
      ]);
      final ins = Assistant(r, now: now).monthlyInsights().join('\n');
      expect(ins, contains('belanja Rp 20.000'));
      expect(ins, isNot(contains('Sewa')));
      // Mulai mencatat tanggal 8: yang kosong hanya tanggal 9 dan 10.
      expect(ins, contains('2 hari tanpa belanja'));
    });
  });

  group('tantangan', () {
    test('saran menabung memakai rentang catatan yang ada', () {
      final pay = _t('g', 5000000, DateTime(2026, 12, 1), kind: TxKind.income);
      expect(suggestSave([pay], 30, now), 500000);
      final old = _t('o', 1000, DateTime(2026, 6));
      expect(suggestSave([pay, old], 30, now), 170000);
    });

    test('belanja usaha tidak menggagalkan lencana pribadi', () {
      final mine = [_t('a', 1000, DateTime(2026, 12, 1))];
      final shop = [
        for (var i = 1; i < 10; i++)
          _t('s$i', 1000, DateTime(2026, 12, i), book: 'usaha'),
      ];
      final p = badgeProgress(
        txns: [...mine, ...shop],
        goals: const [],
        debts: const [],
        challenges: const [],
        now: now,
        challengeTxns: mine,
      );
      expect(p['nospend5'], (8, 5));
      expect(p['count100']!.$1, 10);
    });

    test('yang sudah gagal tidak disebut berjalan', () async {
      final r = await _repo();
      final today = dayOf(DateTime.now());
      await r.upsertAll([
        Challenge(
          id: 'c',
          kind: ChallengeKind.dailycap,
          title: 'Hemat',
          start: today,
          days: 7,
          amount: 10000,
        ),
      ]);
      expect(gameSummary(r, DateTime.now()), contains('1 tantangan berjalan'));
      await r.upsert(_t('x', 50000, today));
      expect(gameSummary(r, DateTime.now()), isNot(contains('berjalan')));
    });
  });

  test('gabungan perubahan dari dua perangkat', () {
    expect(
      mergeEdits({'a': 1, 'b': 1, 'c': null}, {'a': 2, 'b': 1, 'c': null}, {
        'a': 1,
        'b': 5,
        'c': 7,
      }),
      {'a': 2, 'b': 5, 'c': 7},
    );
  });

  group('layar', () {
    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 400));
      }
    }

    Future<BuildContext> open(WidgetTester t, Repository r) async {
      t.view.physicalSize = const Size(1200, 6000);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(CatatkuApp(repo: r));
      await settle(t);
      return t.element(find.byType(Scaffold).first);
    }

    Future<void> tapText(WidgetTester t, Finder f) async {
      await t.tap(f.last);
      await settle(t);
    }

    testWidgets('ubah kendaraan dan keinginan tidak menimpa perangkat lain', (
      t,
    ) async {
      final r = (await t.runAsync(_repo))!;
      final v = Vehicle(id: 'v', name: 'Vario', odometer: 1000);
      final w = Wish(id: 'w', name: 'Sepatu', price: 300000);
      await t.runAsync(() => r.upsertAll([v, w]));
      final c = await open(t, r);
      showPanel(c, (_) => VehicleEditor(existing: v)).ignore();
      await settle(t);
      // Odometer bertambah dari perangkat lain selama lembar terbuka.
      await t.runAsync(
        () => r.upsert(Vehicle.fromJson(v.toJson())..odometer = 1500),
      );
      await settle(t);
      await t.enterText(find.widgetWithText(TextField, 'Vario'), 'Vario 125');
      await tapText(t, find.text('Simpan'));
      expect(r.vehicles.single.name, 'Vario 125');
      expect(r.vehicles.single.odometer, 1500);

      showPanel(c, (_) => WishEditor(existing: w)).ignore();
      await settle(t);
      await t.runAsync(
        () => r.upsert(Wish.fromJson(w.toJson())..status = WishStatus.bought),
      );
      await settle(t);
      await t.enterText(
        find.widgetWithText(TextField, 'Sepatu'),
        'Sepatu lari',
      );
      await tapText(t, find.text('Simpan'));
      final done = r.byId(tWishes, 'w')! as Wish;
      expect((done.name, done.status), ('Sepatu lari', WishStatus.bought));
    });

    testWidgets('target tidak menjadi minus', (t) async {
      final r = (await t.runAsync(_repo))!;
      final g = Goal(id: 'g', name: 'Laptop', target: 1000000, saved: 500000);
      await t.runAsync(() => r.upsert(g));
      final c = await open(t, r);
      showPanel(c, (_) => GoalEditor(existing: g)).ignore();
      await settle(t);
      await t.runAsync(
        () => r.upsert(Goal.fromJson(g.toJson())..saved = 100000),
      );
      await settle(t);
      await t.enterText(find.widgetWithText(TextField, '500.000'), '0');
      await tapText(t, find.text('Simpan'));
      expect(r.goals.single.saved, 0);
    });

    testWidgets('ganti jenis melepas saringan kategori yang tidak cocok', (
      t,
    ) async {
      final r = (await t.runAsync(_repo))!;
      final food = r.rootsOf(TxKind.expense).first;
      await t.runAsync(
        () => r.upsertAll([
          _t('a', 1000, DateTime.now(), cat: food.id)..memo = 'nasi',
          _t('b', 5000, DateTime.now(), kind: TxKind.income)..memo = 'bonus',
        ]),
      );
      final c = await open(t, r);
      openHistory(c, filter: TxnFilter(categoryId: food.id)).ignore();
      await settle(t);
      expect(find.text('nasi'), findsWidgets);
      await tapText(t, find.text('Jenis'));
      await tapText(t, find.text('Pemasukan'));
      expect(find.text('bonus'), findsWidgets);
    });

    testWidgets('statistik membandingkan sampai hari ini saja', (t) async {
      final r = (await t.runAsync(_repo))!;
      final n = DateTime.now();
      // Tahunan: selalu ada hari lain setelah hari ini, kecuali 31 Desember.
      if (n.month == 12 && n.day == 31) return;
      await t.runAsync(
        () => r.upsertAll([
          _t('a', 100000, DateTime(n.year, 1, 1)),
          _t('b', 900000, DateTime(n.year, 12, 31)),
          _t('c', 200000, DateTime(n.year - 1, 1, 1)),
        ]),
      );
      final c = await open(t, r);
      Navigator.of(c)
          .push(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: StatsScreen()),
            ),
          )
          .ignore();
      await settle(t);
      await tapText(t, find.text('Tahun'));
      expect(find.textContaining('50%'), findsWidgets);
      expect(find.textContaining('400%'), findsNothing);
    });
  });
}
