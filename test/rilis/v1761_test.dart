// Audit hitungan v1.76.1: setiap angka uang dihitung ulang terpisah.
import 'dart:math';

import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/txn_links.dart';
import 'package:catatku/domain/asset.dart';
import 'package:catatku/domain/assistant.dart';
import 'package:catatku/domain/bank_notice.dart';
import 'package:catatku/domain/bot_summary.dart';
import 'package:catatku/domain/business.dart';
import 'package:catatku/domain/calc.dart';
import 'package:catatku/domain/compare.dart';
import 'package:catatku/domain/credit_card.dart';
import 'package:catatku/domain/health.dart';
import 'package:catatku/domain/month.dart';
import 'package:catatku/domain/note_query.dart';
import 'package:catatku/domain/schedule.dart';
import 'package:catatku/domain/spoken.dart';
import 'package:catatku/domain/tax_recap.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/sheets/debt_sheets.dart';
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

final _now = DateTime(2026, 12, 10, 12);
var _n = 0;

Txn _t(
  Repository r,
  int amount,
  DateTime at, {
  TxKind kind = TxKind.expense,
  String? book,
  String? cat,
  String? from,
  String? to,
  String? rule,
  Json? extra,
}) => Txn(
  id: 't${_n++}',
  bookId: book ?? r.defaultBookId,
  kind: kind,
  amount: amount,
  categoryId: cat,
  accountId: from ?? r.accounts.first.id,
  toAccountId: to,
  recurringId: rule,
  occurredAt: at,
  extra: extra,
);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('proyeksi akhir bulan', () {
    MonthInsight of(List<Txn> l, DateTime now, {int reserved = 0}) =>
        monthInsight(
          l,
          periodRange(PeriodType.month, 0, now),
          periodRange(PeriodType.month, -1, now),
          now,
          reserved: reserved,
        );

    test('sewa di tanggal 1 tidak dikalikan 31', () async {
      final r = await _repo();
      final day1 = DateTime(2026, 12, 1, 9);
      final l = [
        _t(r, 1500000, day1, rule: 'kos'),
        _t(r, 500000, day1, extra: {'debt_id': 'motor'}),
        _t(r, 20000, day1),
      ];
      expect(of(l, day1).projected, 20000 * 31 + 2000000);
    });

    test('tagihan yang belum dibayar ikut diperkirakan', () async {
      final r = await _repo();
      final l = [_t(r, 100000, DateTime(2026, 12, 2))];
      expect(of(l, _now, reserved: 700000).projected, 310000 + 700000);
    });
  });

  group('anggaran menyeluruh', () {
    final a = Budget(id: 'a', bookId: 'a', name: 'A', limit: 3000000);
    final b = Budget(id: 'b', bookId: 'b', name: 'B', limit: 2000000);
    test('per buku dijumlah hanya bila semua buku dibatasi', () {
      int? of(List<Budget> l) =>
          overallMonthlyBudget(l, null, books: const ['a', 'b']);
      expect(of([a, b]), 5000000);
      expect(of([a]), isNull);
      expect(
        of([a, b, Budget(id: 'c', name: 'Semua', limit: 4000000)]),
        4000000,
      );
    });

    test('anggaran buku usaha tidak menambah jatah pribadi', () async {
      final r = await _repo();
      await r.upsertAll([
        Book(id: 'toko', name: 'Toko')..business = true,
        Budget(id: 'x', bookId: 'toko', name: 'Toko', limit: 90000000),
        _t(r, 3100000, DateTime(2026, 12, 1), kind: TxKind.income),
      ]);
      expect(currentMonthInsight(r, _now).cap, 3100000);
    });
  });

  group('pinjaman', () {
    test('meminjamkan dan dilunasi: kekayaan tetap, bukan pemasukan', () async {
      final r = await _repo();
      final acc = r.accounts.first;
      final now = DateTime.now();
      final d = Debt(
        id: 'd',
        person: 'Budi',
        amount: 1000000,
        kind: DebtKind.lend,
      );
      await r.upsert(_t(r, 5000000, now, kind: TxKind.income));
      final wealth = netWorth(r, now).net;
      final quota = currentMonthInsight(r, now);
      await r.upsertAll([d, loanTxn(r, d, acc.id)]);
      expect(r.balanceOf(acc), 4000000);
      expect(netWorth(r, now).net, wealth);
      var ins = currentMonthInsight(r, now);
      expect((ins.spent, ins.income), (0, 5000000));
      // Uangnya sudah tidak di tangan, jadi jatahnya turun.
      expect(ins.safePerDay, (5000000 - 1000000) ~/ ins.daysLeft);

      d
        ..paid = 1000000
        ..payments = [GoalDeposit(now, 1000000)];
      final back = debtPaymentTxn(r, d, 1000000, acc.id);
      await r.upsertAll([d, back]);
      ins = currentMonthInsight(r, now);
      expect(r.balanceOf(acc), 5000000);
      expect(netWorth(r, now).net, wealth);
      expect(ins.income, 5000000);
      expect(ins.safePerDay, quota.safePerDay);
      expect(taxRecap(r, now.year, now).income.total, 5000000);
    });

    test('uang pinjaman yang dikembalikan bukan belanja dua kali', () async {
      final r = await _repo();
      final acc = r.accounts.first;
      final now = DateTime.now();
      final d = Debt(id: 'd', person: 'Ani', amount: 600000);
      await r.upsertAll([
        _t(r, 5000000, now, kind: TxKind.income),
        d,
        loanTxn(r, d, acc.id),
        _t(r, 600000, now), // dibelanjakan
      ]);
      expect(netWorth(r, now).net, 5000000 - 600000);
      await r.upsertAll([
        d
          ..paid = 600000
          ..payments = [GoalDeposit(now, 600000)],
        debtPaymentTxn(r, d, 600000, acc.id),
      ]);
      final ins = currentMonthInsight(r, now);
      expect((ins.income, ins.spent), (5000000, 600000));
      expect(ins.cap - ins.spent - ins.setAside, r.balanceOf(acc));
      expect(netWorth(r, now).net, 5000000 - 600000);
    });

    test('utang tanpa catatan uang masuk tetap belanja saat dibayar', () async {
      final r = await _repo();
      final d = Debt(id: 'd', person: 'Toko', amount: 300000);
      await r.upsert(d);
      expect(debtPaymentTxn(r, d, 300000, null).personal, isTrue);
    });

    test('dengan anggaran, melunasi utang tidak menaikkan jatah', () async {
      final r = await _repo();
      final acc = r.accounts.first;
      final d = Debt(
        id: 'd',
        person: 'Ani',
        amount: 500000,
        startDate: DateTime(2026, 11, 20),
        due: DateTime(2026, 12, 20),
      );
      await r.upsertAll([
        Budget(id: 'b', name: 'Bulanan', limit: 4000000),
        d,
        loanTxn(r, d, acc.id),
      ]);
      final before = currentMonthInsight(r, _now).todayQuota;
      final pay = debtPaymentTxn(r, d, 500000, acc.id)..occurredAt = _now;
      await r.upsertAll([
        d
          ..paid = 500000
          ..payments = [GoalDeposit(_now, 500000)],
        pay,
      ]);
      expect(currentMonthInsight(r, _now).todayQuota, before);
    });

    test('jenis catatannya diganti: bukan pinjaman lagi', () async {
      final r = await _repo();
      final d = Debt(id: 'd', person: 'Ani', amount: 500000);
      final t = loanTxn(r, d, r.accounts.first.id);
      await r.upsertAll([d, t]);
      final before = Txn.fromJson(t.toJson());
      await syncReimburseAfterEdit(r, t..kind = TxKind.expense, before: before);
      expect(r.txn(t.id)!.loan, isFalse);
    });

    testWidgets('dari layar utang: saldo dompet ikut berubah', (t) async {
      late Repository r;
      await t.runAsync(() async => r = await _repo());
      final acc = r.mainAccount!;
      final before = r.balanceOf(acc);
      await t.pumpWidget(CatatkuApp(repo: r));
      await t.pump(const Duration(seconds: 2));
      showDialog<void>(
        context: t.element(find.byType(Scaffold).first),
        builder: (_) =>
            const Dialog(child: SingleChildScrollView(child: DebtEditor())),
      );
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('Saya meminjamkan'));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Uangnya keluar dari dompet'), findsOneWidget);
      await t.enterText(
        find.widgetWithText(TextField, 'Nama orang / lembaga'),
        'Budi',
      );
      await t.enterText(
        find.widgetWithText(TextField, 'Jumlah pinjaman'),
        '250000',
      );
      await t.ensureVisible(find.text('Simpan').last);
      await t.pump(const Duration(milliseconds: 400));
      await t.runAsync(() async {
        await t.tap(find.text('Simpan').last);
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await t.pump(const Duration(seconds: 1));
      expect(r.debts.single.amount, 250000);
      expect(r.balanceOf(acc), before - 250000);
      expect(r.allTxns.single.loanOf, r.debts.single.id);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    });
  });

  group('tagihan kartu yang lewat tempo', () {
    final card = Account(id: 'k', name: 'BCA', type: AccountType.liability)
      ..statementDay = 20
      ..dueDay = 5;
    Txn buy(int v, DateTime at) => Txn(
      id: 'b$v',
      bookId: 'b',
      kind: TxKind.expense,
      amount: v,
      accountId: 'k',
      occurredAt: at,
    );
    Txn pay(int v, DateTime at) => Txn(
      id: 'p$v',
      bookId: 'b',
      kind: TxKind.transfer,
      amount: v,
      accountId: 'a',
      toAccountId: 'k',
      occurredAt: at,
    );
    final txns = [
      buy(300000, DateTime(2026, 11, 10)),
      buy(70000, DateTime(2026, 12, 2)),
    ];

    test('tetap ditagih, dan jumlah semuanya sama dengan utangnya', () {
      final b = cardBills([card], txns, _now);
      expect(
        [for (final x in b) (x.due, x.amount)],
        [(DateTime(2026, 12, 5), 300000), (DateTime(2027, 1, 5), 70000)],
      );
    });

    test('dibayar sebagian: sisanya masuk tagihan berikutnya', () {
      final b = cardBills(
        [card],
        [...txns, pay(100000, DateTime(2026, 12, 4))],
        _now,
      ).single;
      expect((b.due, b.amount), (DateTime(2027, 1, 5), 270000));
    });

    test('saldo awal tidak dianggap menunggak', () {
      final old = Account.fromJson(card.toJson())..initialBalance = -900000;
      expect(cardBills([old], const [], _now).single.due.year, 2027);
    });

    test('tampil di jadwal uang sebagai terlambat, tidak di bot', () async {
      final r = await _repo();
      await r.upsertAll([Account.fromJson(card.toJson()), ...txns]);
      final due = moneySchedule(r, _now).first;
      expect((due.lateAt(_now), due.amount), (true, 300000));
      final bills = buildBotSummary(r, _now)['bills'] as List;
      expect(bills.map((x) => (x as Map)['amt']), [70000]);
    });
  });

  group('rata-rata', () {
    test('bulan pertama yang setengah tercatat tidak ikut', () async {
      final r = await _repo();
      await r.upsertAll([
        _t(r, 100000, DateTime(2026, 10, 25)),
        _t(r, 900000, DateTime(2026, 11, 3)),
      ]);
      final a = monthlyAverage(r, _now);
      expect((a.expense, a.months), (900000, 1));
      final c = compareMonths(
        r,
        0,
        CompareWith.average,
        DateTime(2026, 12, 31),
      );
      expect(c.before, 900000);
    });

    test('asisten mengikuti bulan yang mulai tanggal 25', () async {
      final r = await _repo();
      r.settings.monthStart = 25;
      await r.upsertAll([
        _t(r, 100000, DateTime(2026, 11, 26)),
        _t(r, 200000, DateTime(2026, 12, 2)),
      ]);
      final q = parseQuery(r, 'rata-rata pengeluaran tahun ini', now: _now)!;
      expect(runQuery(r, q, (v) => '$v', now: _now), contains('300000'));
    });
  });

  test('angka asisten sama dengan Beranda walau ada buku usaha', () async {
    final r = await _repo();
    await r.upsertAll([
      Book(id: 'toko', name: 'Toko')..business = true,
      _t(r, 5000000, _now, kind: TxKind.income),
      _t(r, 1000000, _now),
      _t(r, 40000000, _now, kind: TxKind.income, book: 'toko'),
      _t(r, 30000000, _now, book: 'toko'),
    ]);
    final a = Assistant(r, now: _now);
    expect(a.monthlyInsights().join(), contains('(80% ditabung)'));
    final ins = currentMonthInsight(r, _now);
    expect(sumKind(shownTxns(r), TxKind.expense), ins.spent);
    r.settings.selectedBookId = 'toko';
    expect(sumKind(shownTxns(r), TxKind.expense), 30000000);
  });

  test('nominal yang diucapkan', () {
    for (final (say, want) in [
      ('dua juta lima ratus', '2500000'),
      ('motor 2 juta 500', 'motor 2500000'),
      ('dua juta lima ratus ribu', '2500000'),
      ('dua ribu lima ratus', '2500'),
      ('satu juta dua ratus lima puluh', '1250000'),
      ('dua juta seribu', '2001000'),
      ('makan 50 ribu 20 ribu parkir', 'makan 50000 20000 parkir'),
      ('lima puluh ribu dua puluh ribu', '50000 20000'),
    ]) {
      expect(spokenDigits(say), want, reason: say);
    }
  });

  test('imbauan "segera hubungi" bukan pembayaran yang belum jadi', () {
    const ok =
        'Transaksi QRIS Rp25.000 ke Kopi Tuku berhasil. '
        'Segera hubungi 1500888 jika bukan Anda.';
    expect(parseBankText(ok)?.amount, 25000);
    expect(parseBankText('Segera bayar tagihan Rp25.000 ke Kopi Tuku'), isNull);
  });

  // ------------------------------------------------------------ hitung ulang

  test('hitung ulang terpisah: ribuan catatan acak, semua angka cocok', () async {
    for (final seed in [1, 2, 3]) {
      final rnd = Random(seed);
      final r = await _repo();
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      r.settings.monthStart = [1, 25, 10][seed - 1];
      final biz = Book(id: 'toko', name: 'Toko')..business = true;
      final accs = [
        for (var i = 0; i < 4; i++)
          Account(
            id: 'a$i',
            name: 'A$i',
            type: i == 3 ? AccountType.liability : AccountType.asset,
            initialBalance: rnd.nextInt(9) * 100000,
          ),
      ];
      await r.upsertAll([biz, ...accs]);
      final cats = r.categoriesOf(TxKind.expense).toList();
      final incs = r.categoriesOf(TxKind.income).toList();
      final books = [r.defaultBookId, 'toko'];
      final raw = <Txn>[];
      for (var i = 0; i < 1500; i++) {
        final k = TxKind.values[rnd.nextInt(3)];
        final from = rnd.nextInt(4);
        final amount = (rnd.nextInt(500) + 1) * 1000;
        final t = _t(
          r,
          amount,
          DateTime(now.year, now.month, now.day + 15 - rnd.nextInt(150), 12),
          kind: k,
          book: books[rnd.nextInt(4) == 0 ? 1 : 0],
          cat: k == TxKind.expense
              ? cats[rnd.nextInt(cats.length)].id
              : k == TxKind.income
              ? incs[rnd.nextInt(incs.length)].id
              : null,
          from: 'a$from',
          to: k == TxKind.transfer ? 'a${(from + 1) % 4}' : null,
        );
        if (k == TxKind.expense && i % 20 == 0) t.reimburse = 1;
        if (k == TxKind.expense && i % 21 == 0) t.equity = 'drawing';
        if (k == TxKind.expense && i % 17 == 0 && amount > 2000) {
          t.splits = [
            TxSplit(cats[0].id, 1000),
            TxSplit(cats[rnd.nextInt(cats.length)].id, amount - 1000),
          ];
        }
        if (k == TxKind.income && i % 11 == 0) t.extra['debt_id'] = 'x';
        if (i % 33 == 0) t.deleted = true;
        raw.add(t);
      }
      await r.upsertAll(raw);

      // Dari sini hanya memakai data mentah, tanpa rumus aplikasi.
      final live = [
        for (final t in raw)
          if (!t.deleted) t,
      ];
      int bal(String id, bool Function(Txn) when) {
        var v = accs.firstWhere((a) => a.id == id).initialBalance;
        for (final t in live.where(when)) {
          if (t.accountId == id) {
            v += t.kind == TxKind.income ? t.amount : -t.amount;
          }
          if (t.kind == TxKind.transfer && t.toAccountId == id) v += t.amount;
        }
        return v;
      }

      bool soFar(Txn t) =>
          t.occurredAt.isBefore(DateTime(now.year, now.month, now.day + 1));
      var wealth = 0;
      for (final a in accs) {
        expect(r.balanceOf(r.account(a.id)!), bal(a.id, (_) => true));
        expect(r.balanceToday(r.account(a.id)!), bal(a.id, soFar));
        wealth += bal(a.id, soFar);
      }
      // Laba rugi toko: tanpa modal, prive, dan pelunasan pinjaman.
      var omzet = 0, cost = 0;
      for (final t in live.where((t) => t.bookId == 'toko')) {
        if (t.equity != null || t.reimburse != 0) continue;
        if (t.extra['debt_id'] != null) continue;
        if (t.kind == TxKind.income) omzet += t.amount;
        if (t.kind == TxKind.expense) cost += t.amount;
      }
      final pl = profitLoss(
        const [],
        live.where((t) => t.bookId == 'toko').toList(),
        DateRange(DateTime(2000), DateTime(2100)),
      );
      expect(pl.otherIncome, omzet);
      expect(pl.expenses, cost);
      expect(pl.expenseByCategory.values.fold(0, (a, v) => a + v), cost);
      for (final a in r.accounts.where((a) => !a.id.startsWith('a'))) {
        wealth += a.initialBalance;
      }
      expect(netWorth(r, now).net, wealth);

      final ms = r.settings.monthStart;
      final start = today.day >= ms
          ? DateTime(now.year, now.month, ms)
          : DateTime(now.year, now.month - 1, ms);
      final end = DateTime(start.year, start.month + 1, ms); // tidak termasuk
      bool counted(Txn t) =>
          t.reimburse == 0 &&
          t.equity == null &&
          !(t.kind == TxKind.income && t.extra['debt_id'] != null);
      final month = [
        for (final t in live)
          if (t.bookId != 'toko' &&
              !t.occurredAt.isBefore(start) &&
              t.occurredAt.isBefore(end))
            t,
      ];
      int total(TxKind k) => month
          .where((t) => t.kind == k && counted(t))
          .fold(0, (a, t) => a + t.amount);
      final ins = currentMonthInsight(r, now);
      expect(ins.spent, total(TxKind.expense));
      expect(ins.income, total(TxKind.income));
      final loans = month
          .where((t) => t.kind == TxKind.income && t.extra['debt_id'] != null)
          .fold(0, (a, t) => a + t.amount);
      final left = DateTime.utc(
        end.year,
        end.month,
        end.day,
      ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
      expect(ins.daysLeft, left);
      final room = ins.income - ins.spent + loans;
      expect(ins.safePerDay, room <= 0 ? 0 : room ~/ left);

      // Kategori: jumlah semua irisan sama dengan total, tidak ada yang hilang.
      final per = <String?, int>{};
      for (final t in month) {
        if (t.kind != TxKind.expense || !counted(t)) continue;
        final parts = t.splits.isEmpty
            ? [(t.categoryId, t.amount)]
            : [for (final s in t.splits) (s.categoryId, s.amount)];
        for (final (id, v) in parts) {
          final root = r.category(id)?.parentId ?? id;
          per[root] = (per[root] ?? 0) + v;
        }
      }
      final shown = rollUp(
        byCategory(
          shownBetween(r, start, DateTime(end.year, end.month, end.day - 1)),
          TxKind.expense,
        ),
        r.parentMap,
      );
      expect(shown, per);
      expect(shown.values.fold(0, (a, b) => a + b), ins.spent);

      // Anggaran satu kategori utama, semua buku. Buku usaha tidak ikut,
      // sama seperti Beranda (v1.89).
      final root = cats.firstWhere((c) => c.parentId == null).id;
      final b = Budget(
        id: 'g',
        name: 'G',
        limit: 1000000,
        items: [BudgetItem(root, 1000000)],
      );
      await r.upsert(b);
      var used = 0;
      for (final t in live) {
        if (t.kind != TxKind.expense || !counted(t)) continue;
        if (t.bookId == 'toko') continue;
        if (t.occurredAt.isBefore(start) || !t.occurredAt.isBefore(end)) {
          continue;
        }
        for (final (id, v)
            in t.splits.isEmpty
                ? [(t.categoryId, t.amount)]
                : [
                    for (final s in t.splits)
                      (s.categoryId as String?, s.amount),
                  ]) {
          if (id == root || r.category(id)?.parentId == root) used += v;
        }
      }
      expect(r.usageOf(r.budgets.single, now).spent, used);
    }
  });
}
