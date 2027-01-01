/// Ringkasan keuangan untuk bot Telegram (opt-in). Server bisa membacanya,
/// jadi isinya dibatasi pada angka total: saldo per dompet, total per hari,
/// minggu, dan bulan, 5 kategori terbesar, anggaran, dan tagihan mendatang.
/// Tidak ada catatan/memo transaksi, nomor rekening, atau foto.
/// Pembacanya: supabase/functions/telegram-bot/lib/summary.ts.
library;

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'arisan.dart' show arisanUnpaid;
import 'assistant.dart';
import 'calc.dart';
import 'credit_card.dart' show cardBills;
import 'month.dart';
import 'vehicle.dart';

const botSummaryVersion = 1;

Map<String, dynamic> buildBotSummary(Repository r, DateTime now) {
  final a = Assistant(r, now: now);
  final s = r.settings;
  List<List<Object>> top(Iterable<Txn> txns, [int n = 3]) => [
    for (final e in a.topCats(txns, n)) [a.catName(e.key), e.value],
  ];
  Map<String, dynamic> period(DateRange d, [int n = 3]) {
    final t = a.inRange(d).toList();
    return {
      'from': ymd(d.start),
      'to': ymd(d.end),
      'out': sumKind(t, TxKind.expense),
      'in': sumKind(t, TxKind.income),
      'top': top(t, n),
    };
  }

  final accounts = [for (final x in r.accounts) (x, r.balanceToday(x))]
    ..sort((p, q) => q.$2.compareTo(p.$2));
  final month = a.range(PeriodType.month, 0);
  final ins = currentMonthInsight(r, now);
  final today = DateTime(now.year, now.month, now.day);

  final bills = <Map<String, dynamic>>[
    for (final u in upcomingBills(r.recurring, now, days: 35))
      if (!u.date.isBefore(today))
        {
          'id': u.rule.id,
          'n': u.rule.memo.isNotEmpty
              ? u.rule.memo
              : a.catName(u.rule.categoryId),
          'amt': u.rule.amount,
          'd': ymd(u.date),
          'k': 'bill',
        },
    for (final d in r.debts)
      if (d.kind == DebtKind.owe)
        for (final x in installmentsLeft(d))
          if (!x.date.isBefore(today) && daysBetween(today, x.date) <= 35)
            {
              'id': 'cicil:${d.id}:${x.n}',
              'n': 'Cicilan ${d.person}',
              'amt': x.pay,
              'd': ymd(x.date),
              'k': 'cicilan',
            },
    for (final d in r.debts)
      // Utang bercicilan sudah masuk sebagai cicilan di atas.
      if (!d.settled &&
          !d.isInstallment &&
          d.due != null &&
          d.kind == DebtKind.owe)
        if (!d.due!.isBefore(today) && daysBetween(today, d.due!) <= 35)
          {
            'id': 'utang:${d.id}',
            'n': 'Utang ke ${d.person}',
            'amt': d.remaining,
            'd': ymd(d.due!),
            'k': 'utang',
          },
    for (final x in arisanUnpaid(
      r,
      today,
      DateTime(today.year, today.month, today.day + 35),
    ))
      {
        'id': 'arisan:${x.arisan.id}:${x.round}',
        'n': 'Arisan ${x.arisan.name}',
        'amt': x.arisan.amount,
        'd': ymd(x.date),
        'k': 'arisan',
      },
    for (final c in cardBills(r.accounts, r.allTxns, now))
      if (!c.due.isBefore(today))
        {
          'id': 'kartu:${c.account.id}',
          'n': 'Tagihan ${c.account.name}',
          'amt': c.amount,
          'd': ymd(c.due),
          'k': 'kartu',
        },
  ]..sort((p, q) => (p['d'] as String).compareTo(q['d'] as String));

  return {
    'v': botSummaryVersion,
    'at': now.toUtc().toIso8601String(),
    'today': ymd(today),
    'cur': s.currencySymbol,
    'total': accounts.fold(0, (t, e) => t + e.$2),
    'accounts': [
      for (final e in accounts.take(12)) {'n': e.$1.name, 'b': e.$2},
    ],
    'days': [
      for (var i = 0; i < 8; i++)
        () {
          final d = DateTime(today.year, today.month, today.day - i);
          final p = period(DateRange(d, d));
          return {
            'd': p['from'],
            'out': p['out'],
            'in': p['in'],
            'top': p['top'],
          };
        }(),
    ],
    'weeks': [
      period(a.range(PeriodType.week, 0)),
      period(a.range(PeriodType.week, -1)),
      period(a.range(PeriodType.week, -2)),
    ],
    'month': {
      'label': '${bulanPanjang[month.start.month - 1]} ${month.start.year}',
      'from': ymd(month.start),
      'to': ymd(month.end),
      'out': sumKind(a.inRange(month), TxKind.expense),
      'in': sumKind(a.inRange(month), TxKind.income),
      'safe': ins.safePerDay,
      'daysLeft': ins.daysLeft,
      'top': top(a.inRange(month), 5),
    },
    // Bulan lalu, untuk laporan bulanan bot di awal bulan.
    'prev': () {
      final pm = a.range(PeriodType.month, -1);
      return {
        'label': '${bulanPanjang[pm.start.month - 1]} ${pm.start.year}',
        'from': ymd(pm.start),
        'to': ymd(pm.end),
        'out': sumKind(a.inRange(pm), TxKind.expense),
        'in': sumKind(a.inRange(pm), TxKind.income),
        'top': top(a.inRange(pm), 5),
      };
    }(),
    'budgets': [
      for (final b in r.budgets)
        () {
          final u = r.usageOf(b, now);
          return {
            'id': b.id,
            'n': b.name,
            'cap': u.cap(b.limit),
            'spent': u.spent,
            'from': ymd(u.range.start),
            'to': ymd(u.range.end),
          };
        }(),
    ],
    'bills': bills.take(40).toList(),
  };
}
