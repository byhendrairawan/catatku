// Regresi audit v1.37: penguraian teks, hitungan usaha, bot, dan pasangan data.
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/txn_links.dart';
import 'package:catatku/domain/assistant.dart';
import 'package:catatku/domain/bot_summary.dart';
import 'package:catatku/domain/business.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/event_plan.dart';
import 'package:catatku/domain/quick_entry.dart';
import 'package:catatku/domain/csv_text.dart';
import 'package:catatku/domain/receipt.dart';
import 'package:catatku/domain/shopping.dart';
import 'package:catatku/domain/vehicle.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;

Future<Repository> _repo() async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  await r.removeSamples();
  return r;
}

Txn _txn(
  Repository r,
  int amount, {
  TxKind kind = TxKind.expense,
  DateTime? at,
  String? cat,
  String memo = '',
}) => Txn(
  id: newId(),
  bookId: r.defaultBookId,
  kind: kind,
  amount: amount,
  categoryId: cat,
  accountId: r.accounts.first.id,
  occurredAt: at ?? DateTime(2026, 12, 10, 9),
  memo: memo,
);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('teks menjadi angka dan tanggal', () {
    test('nominal bertingkat dijumlahkan', () {
      expect(parseQuick('sewa 1jt 500rb', const [])!.amount, 1500000);
      expect(parseQuick('sewa 1 juta 500 ribu', const [])!.amount, 1500000);
      expect(parseQuick('sewa 1 juta 500 ribu', const [])!.memo, 'sewa');
      // Bukan bertingkat: dua angka yang setara, atau dipisah kata.
      expect(parseQuick('kopi 20rb 30rb', const [])!.amount, 30000);
      expect(parseQuick('laptop 5jt ongkir 50rb', const [])!.amount, 5000000);
    });

    test('potongan tanpa angka di akhir tidak hilang', () {
      final l = parseQuickMany('kopi 18rb, sama teman', const []);
      expect(l.single.memo, 'kopi, sama teman');
      expect(l.single.amount, 18000);
    });

    test('nominal minus dengan simbol, minus di akhir, dan minus unicode', () {
      expect(parseLooseAmount('Rp -25.000'), -25000);
      expect(parseLooseAmount('Rp-25.000'), -25000);
      expect(parseLooseAmount('IDR -25,000'), -25000);
      expect(parseLooseAmount('25.000-'), -25000);
      expect(parseLooseAmount('\u221225.000'), -25000);
      expect(parseLooseAmount('Rp (7.500)'), -7500);
      // ",-" adalah penulisan rupiah biasa, bukan minus.
      expect(parseLooseAmount('Rp 25.000,-'), 25000);
      expect(parseLooseAmount('Rp 25.000'), 25000);
    });

    test('bentuk tanggal lain', () {
      final d = DateTime(2026, 12, 5);
      for (final s in [
        '2026/12/05',
        '2026.12.05',
        '20261205',
        '05-Des-2026',
        '05-Dec-26',
        '5 Des 26',
        '5 Desember 2026',
        '2026-12-05T10:00:00',
        '05/12/2026 10:30',
      ]) {
        expect(parseLooseDate(s), d, reason: s);
      }
      expect(parseLooseDate('17 Agt 2026'), DateTime(2026, 8, 17));
      // Nominal bukan tanggal.
      expect(parseLooseDate('12.100'), isNull);
      expect(parseLooseDate('12.100.000'), isNull);
    });

    test('tanpa tahun: Desember yang diimpor Januari milik tahun lalu', () {
      final jan = DateTime(2027, 1, 3);
      expect(parseLooseDate('28/12', now: jan), DateTime(2026, 12, 28));
      expect(parseLooseDate('02/01', now: jan), DateTime(2027, 1, 2));
    });

    test('daftar belanja: titik desimal di depan satuan', () {
      final l = parseShopping('beras 17.5rb, telur 28.000, gula 1.250rb');
      expect(l.map((i) => i.price), [17500, 28000, 1250000]);
    });

    test('struk: total diskon dan PPN bukan total belanja', () {
      expect(
        parseReceipt('TOKO A\nTotal Diskon 5.000\nTotal 55.000').total,
        55000,
      );
      expect(
        parseReceipt('TOKO A\nTotal PPN 5.500\nTotal 55.500').total,
        55500,
      );
      expect(parseReceipt('TOKO A\nTotal (incl PPN) 55.500').total, 55500);
      expect(
        parseReceipt('TOKO A\nTotal PPN 5.500\nTotal incl PPN 55.500').total,
        55500,
      );
      expect(
        parseReceipt('TOKO A\nTotal Hemat 9.000\nRoti 12.000').total,
        12000,
      );
    });

    test('CSV: baris baru gaya lama ikut dikutip', () {
      expect(csvEscape('a\rb'), '"a\rb"');
    });
  });

  test('uang pengganti reimburse bukan omzet usaha', () async {
    final r = await _repo();
    final e = _txn(r, 100000)..reimburse = 2;
    final back = _txn(r, 100000, kind: TxKind.income)..reimburseOf = e.id;
    final sale = _txn(r, 50000, kind: TxKind.income);
    final pl = profitLoss(const [], [
      e,
      back,
      sale,
    ], DateRange(DateTime(2026, 12), DateTime(2026, 12, 31)));
    expect(pl.otherIncome, 50000);
    expect(monthlyOmzet(const [], [e, back, sale], 2026)[11], 50000);
  });

  test(
    'ringkasan bot: cicilan sekali saja, sesuai sisa, hanya utang',
    () async {
      final r = await _repo();
      Debt debt(DebtKind k, int paid) =>
          Debt(
              id: newId(),
              kind: k,
              person: k.name,
              amount: 1200000,
              paid: paid,
              due: DateTime(2026, 12, 20),
            )
            ..tenor = 12
            ..installment = 100000;
      final now = DateTime(2026, 12, 10);
      final owe = debt(DebtKind.owe, 1150000);
      owe.startDate = DateTime(2026, 12, 20);
      await r.upsertAll([owe, debt(DebtKind.lend, 0)]);
      final bills = (buildBotSummary(r, now)['bills'] as List).cast<Map>();
      expect(bills.where((b) => b['k'] == 'utang'), isEmpty);
      expect(bills.every((b) => '${b['id']}'.contains(owe.id)), isTrue);
      for (final b in bills) {
        expect(b['amt'], 50000);
      }
    },
  );

  test('servis lama yang baru dicatat tidak memundurkan jadwal', () {
    final v = Vehicle(id: 'v', name: 'Beat')
      ..lastServiceAt = DateTime(2026, 11, 1)
      ..lastServiceKm = 9000;
    applyVehicleCost(v, VehicleCost.service, DateTime(2026, 3, 1), 5000);
    expect(v.lastServiceAt, DateTime(2026, 11, 1));
    expect(v.lastServiceKm, 9000);
    applyVehicleCost(v, VehicleCost.service, DateTime(2026, 12, 1), 11000);
    expect(v.lastServiceAt, DateTime(2026, 12, 1));
    expect(v.lastServiceKm, 11000);
  });

  test(
    'bayar acara memakai kategori pengganti bila kategorinya dihapus',
    () async {
      final r = await _repo();
      final c = r.rootsOf(TxKind.expense).first;
      final item = EventItem('i', 'Katering', 0);
      final e = EventPlan(id: newId(), name: 'Nikah', categoryId: c.id)
        ..items = [item];
      await r.upsertAll([e, c..deleted = true]);
      await payEvent(r, e, item, 1000, r.accounts.first.id);
      final t = r.txns.firstWhere((t) => t.eventId == e.id);
      expect(t.categoryId, r.fallbackCategory(TxKind.expense)!.id);
    },
  );

  test('mengubah tanggal bayar utang ikut mengubah riwayat utangnya', () async {
    final r = await _repo();
    final d =
        Debt(
            id: newId(),
            kind: DebtKind.owe,
            person: 'Budi',
            amount: 500000,
            paid: 200000,
          )
          ..payments = [
            GoalDeposit(DateTime(2026, 12, 1), 100000),
            GoalDeposit(DateTime(2026, 12, 9), 100000),
          ];
    final t = _txn(r, 100000, at: DateTime(2026, 12, 1, 9))
      ..extra['debt_id'] = d.id;
    await r.upsertAll([d, t]);
    expect(debtIdOf(t), d.id);
    final before = Txn.fromJson(t.toJson());
    t.occurredAt = DateTime(2026, 11, 28, 9);
    await syncReimburseAfterEdit(r, t, before: before);
    final p = r.debt(d.id)!;
    expect(p.paid, 200000);
    expect(p.payments.map((x) => dayOf(x.at)), [
      DateTime(2026, 11, 28),
      DateTime(2026, 12, 9),
    ]);
  });

  group('asisten', () {
    test('kata "hemat" atau "total" tidak menghalangi pencatatan', () async {
      final r = await _repo();
      final a = Assistant(r, now: DateTime(2026, 12, 10));
      expect(a.answer('makan paket hemat 25rb').drafts.single.amount, 25000);
      expect(a.answer('total belanja 80.000').drafts.single.amount, 80000);
      expect(a.answer('tips hemat 25rb sehari').drafts, isEmpty);
      expect(a.answer('sisa anggaran 500rb').drafts, isEmpty);
    });

    test('subkategori yang ditanya dijawab untuk itu saja', () async {
      final r = await _repo();
      final park = r.byPath(TxKind.expense, 'Transportasi/Parkir')!;
      await r.upsertAll([
        _txn(r, 2000, cat: park.id),
        _txn(r, 50000, cat: park.parentId),
      ]);
      final a = Assistant(r, now: DateTime(2026, 12, 10));
      final text = a.answer('berapa pengeluaran parkir bulan ini?').text;
      expect(text, contains('2.000 dari 1 catatan'));
      expect(
        a.answer('berapa pengeluaran transportasi bulan ini?').text,
        contains('52.000 dari 2 catatan'),
      );
    });
  });
}
