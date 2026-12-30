// v1.79: perburuan bug dan rumus yang keliru.
import 'dart:convert';

import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/assistant.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/commands.dart';
import 'package:catatku/domain/quick_entry.dart';
import 'package:catatku/domain/month.dart';
import 'package:catatku/domain/note_query.dart';
import 'package:catatku/domain/recap.dart';
import 'package:catatku/domain/reflect.dart';
import 'package:catatku/domain/spoken.dart';
import 'package:catatku/domain/update.dart';
import 'package:catatku/domain/vehicle.dart';
import 'package:catatku/domain/week_save.dart';
import 'package:catatku/platform/update_check.dart';
import 'package:catatku/platform/update_install.dart';
import 'package:catatku/ui/widgets/common.dart';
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

final _now = DateTime(2026, 12, 10, 12);
var _n = 0;

Txn _t(
  Repository r,
  int amount,
  DateTime at, {
  TxKind kind = TxKind.expense,
  String? book,
  String memo = '',
  Json? extra,
}) => Txn(
  id: 't${_n++}',
  bookId: book ?? r.defaultBookId,
  kind: kind,
  amount: amount,
  accountId: r.accounts.first.id,
  occurredAt: at,
  memo: memo,
  extra: extra,
);

class _Installer extends UpdateInstaller {
  @override
  bool supports(InstallKind kind) => true;
  @override
  Future<String> download(
    ReleaseAsset asset, {
    required void Function(double) onProgress,
    required bool Function() cancelled,
  }) async => '/tmp/${asset.name}';
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('rumus', () {
    test('mengembalikan uang pinjaman bukan perkiraan belanja', () async {
      final r = await _repo();
      final d = Debt(
        id: 'd',
        person: 'Budi',
        amount: 1000000,
        due: DateTime(2026, 12, 20),
      );
      await r.upsertAll([
        d,
        _t(r, 100000, DateTime(2026, 12, 2)),
        _t(r, 1000000, DateTime(2026, 12, 1), kind: TxKind.income)
          ..loanOf = d.id,
      ]);
      final ins = currentMonthInsight(r, _now);
      expect(ins.projected, 310000);
      // Uangnya tetap disisihkan dari jatah harian.
      expect(ins.reserved, 1000000);
      // Utang belanja tanpa uang pinjaman masuk tetap belanja.
      await r.upsert(
        Debt(
          id: 'e',
          person: 'Warung',
          amount: 50000,
          due: DateTime(2026, 12, 20),
        ),
      );
      expect(currentMonthInsight(r, _now).projected, 360000);
    });

    test('tagihan di hari terakhir ikut walau tanggalnya punya jam', () {
      final r = RecurringRule(
        id: 'r',
        bookId: 'b',
        amount: 1000,
        frequency: Frequency.month,
        nextDate: DateTime(2026, 12, 24, 15),
      );
      expect(upcomingBills([r], _now, days: 14), hasLength(1));
    });

    test('biaya harian per bulan memakai panjang bulan rata-rata', () {
      final r = RecurringRule(
        id: 'r',
        bookId: 'b',
        amount: 4000,
        frequency: Frequency.day,
        nextDate: _now,
      );
      expect(monthlyCost(r), 121667); // 4.000 x 365 / 12
    });

    test('pajak yang menunggak maju sampai lewat hari bayar', () {
      DateTime tax(DateTime? due, DateTime at) {
        final v = Vehicle(id: 'v', name: 'Vario', taxDue: due);
        applyVehicleCost(v, VehicleCost.tax, at, null);
        return v.taxDue!;
      }

      expect(
        tax(DateTime(2023, 3, 5), DateTime(2026, 12, 10)),
        DateTime(2027, 3, 5),
      );
      // Dibayar lebih awal tetap maju satu tahun dari jatuh temponya.
      expect(
        tax(DateTime(2027, 1, 5), DateTime(2026, 12, 10)),
        DateTime(2028, 1, 5),
      );
      expect(tax(null, DateTime(2026, 12, 10)), DateTime(2027, 12, 10));
      // 29 Februari tidak bergeser setelah beberapa tahun.
      expect(
        tax(DateTime(2024, 2, 29), DateTime(2027, 5, 1)),
        DateTime(2028, 2, 29),
      );
    });

    test('kilas balik 29 Februari dibandingkan sampai 28 Februari', () async {
      final r = await _repo();
      await r.upsertAll([
        _t(r, 100, DateTime(2027, 2, 28, 20)),
        _t(r, 900, DateTime(2027, 3, 1)),
        _t(r, 50, DateTime(2028, 2, 1)),
      ]);
      expect(yearRecap(r, 2028, DateTime(2028, 2, 29, 9)).prevSpent, 100);
    });
  });

  group('nominal', () {
    test('koma di depan juta adalah desimal', () {
      expect(parseQuick('laptop 1,250jt', const [])!.amount, 1250000);
      expect(parseQuick('laptop 1,5 juta', const [])!.amount, 1500000);
      expect(parseQuick('rumah 1.250 juta', const [])!.amount, 1250000000);
      expect(parseQuick('kopi 25,000', const [])!.amount, 25000);
      expect(spokenDigits('beli laptop 1,250 juta'), 'beli laptop 1250000');
    });

    test('ucapan "tiga hari lalu" tidak ikut menjadi nominal', () async {
      final r = await _repo();
      for (final (said, day) in [
        ('makan dua puluh ribu tiga hari lalu', 7),
        ('3 hari yang lalu makan 20 ribu', 7),
        ('makan 20 ribu seminggu lalu', 3),
        ('dua hari lalu makan 20 ribu', 8),
        ('kemarin makan 20 ribu', 9),
      ]) {
        final l = txnsFromSpeech(r, said, now: _now);
        expect(l, hasLength(1), reason: said);
        expect(
          (l.single.amount, l.single.occurredAt.day, l.single.memo),
          (20000, day, 'makan'),
          reason: said,
        );
      }
    });
  });

  test('catatan yang diketik mengerti hari', () async {
    final r = await _repo();
    List<(int, int?, String)> of(String s) => [
      for (final d in Assistant(r, now: _now).answer(s).drafts)
        (d.amount, d.date?.day, d.memo),
    ];
    expect(of('kemarin makan 20rb, bensin 50rb'), [
      (20000, 9, 'makan'),
      (50000, 9, 'bensin'),
    ]);
    expect(of('3 hari lalu makan 20rb'), [(20000, 7, 'makan')]);
    expect(of('makan 20rb'), [(20000, null, 'makan')]);
    expect(of('bayar kos bulan kemarin 900rb').single.$2, isNull);
  });

  test('tanggal 31 tidak membandingkan bulan ini dengan dirinya', () async {
    final r = await _repo();
    final cat = r.byPath(TxKind.expense, 'Transportasi')!.id;
    await r.upsertAll([
      _t(r, 100000, DateTime(2027, 2, 3))..categoryId = cat,
      _t(r, 500000, DateTime(2027, 3, 1))..categoryId = cat,
    ]);
    expect(
      Assistant(r, now: DateTime(2027, 3, 31, 20)).monthlyInsights().join(),
      matches(r'\+Rp.400\.000'),
    );
  });

  group('periode asisten', () {
    test('"3 bulan lalu" bukan bulan lalu', () {
      (PeriodType, int) of(String s) {
        final p = periodOf(s, now: _now);
        return (p.$1, p.$2);
      }

      expect(of('pengeluaran 3 bulan lalu'), (PeriodType.month, -3));
      expect(of('belanja dua minggu lalu'), (PeriodType.week, -2));
      expect(of('belanja sebulan lalu'), (PeriodType.month, -1));
      expect(of('belanja 4 hari yang lalu'), (PeriodType.day, -4));
      expect(of('bulan lalu'), (PeriodType.month, -1));
      expect(of('kopi mar 2025'), (PeriodType.month, -21));
    });

    test('jawabannya memakai periode itu', () async {
      final r = await _repo();
      await r.upsertAll([
        _t(r, 10000, DateTime(2026, 9, 5), memo: 'seblak'),
        _t(r, 20000, DateTime(2026, 11, 5), memo: 'seblak'),
        _t(r, 40000, DateTime(2026, 12, 5), memo: 'seblak'),
      ]);
      String ask(String s) => Assistant(r, now: _now).answer(s).text;
      expect(ask('pengeluaran 3 bulan lalu'), contains('10.000'));
      expect(
        ask('pengeluaran 2 bulan terakhir'),
        allOf(contains('60.000'), contains('2 bulan terakhir')),
      );
      expect(
        ask('berapa pengeluaran seblak 7 hari terakhir'),
        contains('40.000'),
      );
      expect(ask('kapan terakhir beli seblak'), contains('40.000'));
    });

    test('rentang "terakhir" sampai hari ini', () {
      DateRange of(String s) => lastSpan(lastSpanRe.firstMatch(s)!, _now);
      expect(of('7 hari terakhir').start, DateTime(2026, 12, 4));
      expect(of('3 bulan terakhir').start, DateTime(2026, 10));
      expect(of('setahun terakhir').start, DateTime(2026));
      expect(of('sebulan terakhir').start, DateTime(2026, 11, 11));
      expect(of('3 bulan terakhir').end, DateTime(2026, 12, 10));
    });

    test('perintah memakai periode yang benar', () async {
      final r = await _repo();
      await r.upsertAll([
        _t(r, 10000, DateTime(2026, 9, 5), memo: 'seblak'),
        _t(r, 20000, DateTime(2026, 11, 5), memo: 'seblak'),
      ]);
      final q = parseQuery(r, 'cari seblak 3 bulan lalu', now: _now)!;
      expect(q.filter.apply(r, r.txns).single.amount, 10000);
      expect(q.label, '3 bulan lalu');
      final c = parseCommand(
        r,
        'pindahkan seblak 3 bulan lalu ke Transportasi',
        now: _now,
      );
      expect(c?.text ?? '', isNot(contains('Nov')));
    });
  });

  group('cerita', () {
    test('catatan usaha tidak menutupi kenangan pribadi', () async {
      final r = await _repo();
      await r.upsertAll([
        Book(id: 'toko', name: 'Toko')..business = true,
        _t(r, 900000, DateTime(2025, 12, 10), book: 'toko', memo: 'stok'),
        _t(r, 50000, DateTime(2025, 12, 10), memo: 'makan bareng Ibu'),
      ]);
      expect(memoryOf(r, _now)?.txn.memo, 'makan bareng Ibu');
    });

    test('puas dan menyesal hanya dari catatan pribadi', () async {
      final r = await _repo();
      await r.upsertAll([
        Book(id: 'toko', name: 'Toko')..business = true,
        _t(r, 900, _now, book: 'toko', extra: {'worth': Worth.yes.id}),
        _t(r, 50, _now, extra: {'worth': Worth.yes.id}),
      ]);
      expect(worthSum(r, DateRange(DateTime(2026, 12), _now)).yes, 50);
    });

    test('hari sebelum catatan pertama bukan hari tanpa belanja', () async {
      final r = await _repo();
      // Minggu Senin 7 sampai Minggu 13; catatan pertama Rabu.
      await r.upsertAll([
        _t(r, 100, DateTime(2026, 12, 9, 8)),
        _t(r, 100, DateTime(2026, 12, 11, 8)),
        _t(r, 100, DateTime(2026, 12, 13, 8)),
      ]);
      expect(weekStory(r, -1, DateTime(2026, 12, 15)).free, 2);
    });
  });

  test('mengosongkan kotak minggu menghapus setoran dompet yang sama', () {
    final g = Goal(id: 'g', name: '52', target: 1);
    WeekPlan(
      step: 1000,
      start: DateTime(2026),
      shape: WeekShape.flat,
    ).saveTo(g);
    toggleWeek(g, 0, _now, accountId: 'a');
    toggleWeek(g, 1, _now, accountId: 'b');
    toggleWeek(g, 0, _now, accountId: 'a');
    expect(g.deposits.single.accountId, 'b');
    expect(g.saved, 1000);
  });

  test('unduhan versi lama tidak dipasang sebagai versi baru', () async {
    final r = await _repo();
    var version = '99.0.0';
    final u = Updater(
      forcedKind: InstallKind.deb,
      installer: _Installer(),
      client: MockClient((_) async {
        final name = 'celengin_${version}_amd64.deb';
        return http.Response(
          jsonEncode({
            'tag_name': 'v$version',
            'html_url': '$releasesPage/tag/v$version',
            'body': '',
            'assets': [
              {
                'name': name,
                'browser_download_url':
                    '$releasesPage/download/v$version/$name',
                'size': 10,
                'digest': 'sha256:${'a' * 64}',
              },
            ],
          }),
          200,
        );
      }),
    );
    await u.check(r, force: true);
    expect(await u.download(), isTrue);
    await u.check(r, force: true);
    expect(u.phase, UpdatePhase.ready); // versi yang sama tetap siap
    version = '99.1.0';
    await u.check(r, force: true);
    expect(u.phase, UpdatePhase.idle);
  });

  testWidgets('batang kemajuan aman untuk nilai yang aneh', (t) async {
    for (final v in [double.nan, double.infinity, -1.0, 2.0]) {
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Column(
            children: [ProgressBar(value: v, color: Colors.red)],
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(t.getSize(find.byType(ProgressBar)).height, 8);
    }
  });
}
