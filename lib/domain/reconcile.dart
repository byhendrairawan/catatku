/// Mencocokkan saldo dompet dengan saldo aslinya di bank, e-wallet, atau uang
/// yang dihitung, dan menunjuk catatan yang mungkin jadi penyebab selisihnya.
library;

import '../data/models.dart';
import '../data/repository.dart';
import '../data/statement_ops.dart' show accountDelta;

/// Saldo [a] menurut catatan sampai saat [at].
int balanceAt(Repository r, Account a, DateTime at) => r.allTxns
    .where((t) => !t.occurredAt.isAfter(at))
    .fold(a.initialBalance, (s, t) => s + accountDelta(t, a.id));

/// Satu hari di riwayat dompet: catatannya dan saldo di akhir hari itu.
class WalletDay {
  WalletDay(this.day, this.close);
  final DateTime day;
  final int close;
  final List<Txn> txns = [];
}

/// Riwayat [a] per hari, terbaru di atas, seperti buku tabungan.
List<WalletDay> walletDays(Repository r, Account a) =>
    r.memo('dompet:${a.id}', () {
      final out = <WalletDay>[];
      var close = r.balanceOf(a);
      for (final t in r.allTxns) {
        if (t.accountId != a.id && t.toAccountId != a.id) continue;
        final day = dayOf(t.occurredAt);
        if (out.isEmpty || out.last.day != day) out.add(WalletDay(day, close));
        out.last.txns.add(t);
        close -= accountDelta(t, a.id);
      }
      return out;
    });

/// Terakhir kali saldonya dicocokkan.
class Checked {
  const Checked(this.at, this.balance);
  final DateTime at;

  /// Saldo menurut catatan pada saat itu, yang sudah sama dengan aslinya.
  final int balance;
}

const _key = 'cocok';

Checked? lastChecked(Account a) {
  final j = a.extra[_key];
  if (j is! Map) return null;
  final at = DateTime.tryParse('${j['at']}')?.toLocal();
  final v = j['saldo'];
  return at == null || v is! num ? null : Checked(at, v.toInt());
}

/// Berapa saldo pada saat dicocokkan bergeser sejak itu, karena catatan
/// sebelum hari itu ditambah, diubah, atau dihapus. 0 bila tetap cocok.
int driftSince(Repository r, Account a) {
  final c = lastChecked(a);
  return c == null ? 0 : balanceAt(r, a, c.at) - c.balance;
}

enum HintKind {
  /// Tanpa catatan ini saldonya cocok: tercatat dua kali, atau batal.
  extra,

  /// Pemasukan dan pengeluarannya tertukar.
  flipped,

  /// Nol kurang satu.
  zeroShort,

  /// Nol kelebihan satu.
  zeroOver,

  /// Tercatat di dompet lain.
  elsewhere,
}

class GapHint {
  const GapHint(this.kind, this.txn);
  final HintKind kind;
  final Txn txn;
}

/// Catatan yang, bila dibetulkan, tepat menutup [gap] (saldo asli dikurangi
/// saldo di catatan). Paling banyak [max], yang paling mungkin lebih dulu.
List<GapHint> gapHints(
  Repository r,
  Account a,
  int gap,
  DateTime now, {
  int max = 4,
}) {
  if (gap == 0) return const [];
  final checked = lastChecked(a);
  final old = DateTime(now.year, now.month, now.day - 90);
  // Yang sudah pernah cocok tidak dicurigai lagi, kecuali memang berubah.
  final from =
      checked != null && checked.at.isAfter(old) && driftSince(r, a) == 0
      ? checked.at
      : old;
  final out = {for (final k in HintKind.values) k: <GapHint>[]};
  void add(HintKind k, Txn t) => out[k]!.add(GapHint(k, t));
  for (final t in r.allTxns) {
    if (t.occurredAt.isBefore(from)) break; // urut turun
    if (dayOf(t.occurredAt).isAfter(now)) continue;
    final d = accountDelta(t, a.id);
    if (d == 0) {
      // Bukan catatan dompet ini: apakah seharusnya di sini?
      final v = switch (t.kind) {
        TxKind.income => t.amount,
        TxKind.expense => -t.amount,
        TxKind.transfer => 0,
      };
      if (v != 0 && v == gap) add(HintKind.elsewhere, t);
      continue;
    }
    if (-d == gap) add(HintKind.extra, t);
    if (t.kind != TxKind.transfer && -2 * d == gap) add(HintKind.flipped, t);
    if (9 * d == gap) add(HintKind.zeroShort, t);
    if (d % 10 == 0 && d ~/ 10 - d == gap) add(HintKind.zeroOver, t);
  }
  // Yang kembar paling mungkin memang tercatat dua kali.
  bool twin(Txn t) => r.allTxns.any(
    (x) =>
        x.id != t.id &&
        x.kind == t.kind &&
        x.amount == t.amount &&
        x.accountId == t.accountId &&
        x.toAccountId == t.toAccountId &&
        dayOf(x.occurredAt).difference(dayOf(t.occurredAt)).abs() <
            const Duration(days: 2),
  );
  final extra = out[HintKind.extra]!;
  final twins = {
    for (final h in extra)
      if (twin(h.txn)) h,
  };
  return [
    ...twins,
    // Harga langganan yang sama berkali-kali cukup diwakili yang terbaru.
    for (final (i, h) in extra.indexed)
      if (!twins.contains(h) &&
          !extra.take(i).any((x) => x.txn.memo == h.txn.memo))
        h,
    for (final k in HintKind.values.skip(1)) ...out[k]!,
  ].take(max).toList();
}

/// Cara menutup selisih.
enum GapFix {
  /// Dicatat sebagai pengeluaran atau pemasukan hari ini.
  note,

  /// Saldo awalnya digeser; laporan tidak berubah.
  shift,
}

/// Menandai [a] cocok dengan saldo asli [real], setelah selisihnya ditutup
/// dengan [fix]. Mengembalikan cara membatalkannya.
Future<Future<void> Function()> reconcile(
  Repository r,
  Account a,
  int real, {
  GapFix fix = GapFix.note,
  DateTime? now,
}) async {
  final at = now ?? DateTime.now();
  final live = r.live(a);
  final before = {
    for (final k in [_key, 'sample_balance', 'own_balance']) k: live.extra[k],
  };
  final gap = real - r.balanceToday(live);
  Txn? added;
  if (gap != 0 && fix == GapFix.note) {
    final kind = gap < 0 ? TxKind.expense : TxKind.income;
    added = Txn(
      id: newId(),
      bookId: r.defaultBookId,
      kind: kind,
      amount: gap.abs(),
      categoryId: r.fallbackCategory(kind)?.id,
      accountId: live.id,
      occurredAt: at,
      memo: 'Penyesuaian saldo',
    );
  } else if (gap != 0) {
    live.initialBalance += gap;
    // Saldo diisi sendiri: jangan ikut dinolkan saat hapus contoh.
    live.extra.remove('sample_balance');
    live.extra['own_balance'] = true;
  }
  live.extra[_key] = {
    'at': at.toUtc().toIso8601String(),
    'saldo':
        balanceAt(r, live, at) +
        (added == null ? 0 : accountDelta(added, live.id)),
  };
  await r.upsertAll([live, ?added]);
  return () {
    // Hanya yang diubah di sini yang dikembalikan.
    final a = r.live(live);
    if (fix == GapFix.shift) a.initialBalance -= gap;
    for (final MapEntry(:key, :value) in before.entries) {
      value == null ? a.extra.remove(key) : a.extra[key] = value;
    }
    return r.upsertAll([a, if (added != null) r.live(added)..deleted = true]);
  };
}

/// Membawa tanda cocok terbaru dari [from] ke salinan yang disimpan formulir
/// dompet, yang bisa dibuka sebelum saldonya dicocokkan.
void keepChecked(Account from, Account to) {
  final j = from.extra[_key];
  j == null ? to.extra.remove(_key) : to.extra[_key] = j;
}
