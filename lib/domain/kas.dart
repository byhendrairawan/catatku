/// Kas bersama: periode iuran, saldo, dan laporan untuk grup.
library;

import '../data/models.dart';

/// Awal periode iuran yang memuat [d]: tanggal 1, atau hari Senin.
DateTime kasStart(Kas k, DateTime d) => k.weekly
    ? DateTime(d.year, d.month, d.day - (d.weekday - 1))
    : DateTime(d.year, d.month);

DateTime kasShift(Kas k, DateTime start, int n) => k.weekly
    ? DateTime(start.year, start.month, start.day + 7 * n)
    : DateTime(start.year, start.month + n);

String kasKey(Kas k, DateTime d) {
  final s = ymd(kasStart(k, d));
  return k.weekly ? s : s.substring(0, 7);
}

int kasRate(Kas k, String key) => k.rates[key] ?? k.dues;

bool kasPaid(Kas k, String key, int member) =>
    k.paid[key]?.contains(member) ?? false;

/// Menandai atau membatalkan iuran satu anggota.
void toggleKas(Kas k, String key, int member) {
  final set = {...?k.paid[key]};
  if (!set.remove(member)) set.add(member);
  if (set.isEmpty) {
    k.paid.remove(key);
    k.rates.remove(key);
  } else {
    k.rates[key] ??= k.dues;
    k.paid[key] = set;
  }
}

int kasDuesTotal(Kas k) =>
    k.paid.entries.fold(0, (a, e) => a + e.value.length * kasRate(k, e.key));

({int income, int spent, int balance}) kasTotals(Kas k) {
  var income = kasDuesTotal(k), spent = 0;
  for (final e in k.entries) {
    e.amount >= 0 ? income += e.amount : spent -= e.amount;
  }
  return (income: income, spent: spent, balance: k.opening + income - spent);
}

/// Id anggota berikutnya. Id bekas anggota yang keluar tidak dipakai lagi,
/// supaya iurannya dulu tidak pindah ke orang baru.
int nextMember(Kas k) {
  var top = 0;
  for (final m in k.members) {
    if (m.id >= top) top = m.id + 1;
  }
  for (final s in k.paid.values) {
    for (final id in s) {
      if (id >= top) top = id + 1;
    }
  }
  return top;
}

/// Laporan siap tempel di grup.
String kasText(
  Kas k,
  String key,
  String period,
  String Function(int) money,
  String Function(DateTime) date,
) {
  final t = kasTotals(k);
  final yes = [
    for (final m in k.members)
      if (kasPaid(k, key, m.id)) m.name,
  ];
  final no = [
    for (final m in k.members)
      if (!kasPaid(k, key, m.id)) m.name,
  ];
  final last = [...k.entries]..sort((a, b) => b.at.compareTo(a.at));
  return [
    'Laporan kas ${k.name}',
    'Saldo ${money(t.balance)}',
    'Masuk ${money(t.income)}, keluar ${money(t.spent)}',
    '',
    'Iuran $period (${money(kasRate(k, key))})',
    'Sudah: ${yes.isEmpty ? '-' : yes.join(', ')}',
    'Belum: ${no.isEmpty ? '-' : no.join(', ')}',
    if (last.isNotEmpty) ...[
      '',
      'Catatan terakhir',
      for (final e in last.take(10))
        '${date(e.at)} ${e.memo}: ${e.amount < 0 ? '-' : '+'}${money(e.amount.abs())}',
    ],
  ].join('\n');
}
