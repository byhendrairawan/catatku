/// Mencocokkan mutasi bank dengan catatan yang sudah ada, lalu menyimpannya.
///
/// Aturannya supaya saldo tidak dobel:
/// * Baris yang jumlah, arah, dan tanggalnya (selisih paling banyak sehari)
///   sama dengan catatan di dompet itu dianggap sudah tercatat. Satu catatan
///   hanya boleh menutup satu baris.
/// * Tarik tunai dan isi e-wallet/e-money adalah transfer ke dompet sendiri, bukan
///   pengeluaran.
/// * Bila sisi lain sebuah transfer sudah diimpor dari bank lain, catatan itu
///   diubah menjadi transfer, bukan ditambah catatan kedua.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart' show md5;

import '../core/presets.dart' show bankMarkOf, isPrepaid;
import '../domain/auto_rule.dart';
import '../domain/quick_entry.dart' show parseQuick;
import '../domain/statement.dart';
import 'models.dart';
import 'repository.dart';
import 'txn_links.dart' show TxnSnapshot;

const _kRef = 'bank_ref', _kMemo = 'bank_memo', _kAccounts = 'bankAccounts';

/// Satu baris mutasi beserta rencananya; bisa diubah sebelum disimpan.
class ImportItem {
  ImportItem(this.row, this.ref, this.memo);
  final StatementRow row;

  /// Sidik baris ini: tetap sama saat berkas yang sama diimpor lagi.
  final String ref;
  String memo;
  bool pick = true;
  String? categoryId;

  /// Dompet sendiri di sisi lain; terisi berarti transfer.
  String? otherId;

  /// Catatan yang sudah ada untuk baris ini.
  Txn? twin;

  /// Catatan dari dompet lain yang ternyata sisi lain transfer ini.
  Txn? pair;

  bool get incoming => row.amount > 0;
  TxKind get kind => otherId != null
      ? TxKind.transfer
      : incoming
      ? TxKind.income
      : TxKind.expense;
}

/// Perubahan saldo [accountId] karena [t].
int accountDelta(Txn t, String accountId) {
  var v = 0;
  if (t.accountId == accountId) {
    v += t.kind == TxKind.income ? t.amount : -t.amount;
  }
  if (t.kind == TxKind.transfer && t.toAccountId == accountId) v += t.amount;
  return v;
}

int _days(DateTime a, DateTime b) => DateTime.utc(
  a.year,
  a.month,
  a.day,
).difference(DateTime.utc(b.year, b.month, b.day)).inDays.abs();

final _cash = RegExp(
  r'tarik(an)? tunai|tarikan atm|cash withdrawal|penarikan|setor(an)? tunai|cash deposit',
  caseSensitive: false,
);
final _topup = RegExp(
  r'top ?-?up|isi saldo|gopay|go-pay|\bovo\b|\bdana\b|shopee ?pay|link ?aja'
  r'|flazz|brizzi|tap ?cash|jak ?card',
  caseSensitive: false,
);
final _moved = RegExp(
  r'transfer|trsf|trf|bi-?fast|switching|top ?-?up|kirim|pemindahan|kr otomatis|llg|rtgs',
  caseSensitive: false,
);

/// Menyusun rencana impor [s] ke dompet [accountId].
List<ImportItem> planImport(Repository r, Statement s, String accountId) {
  final account = r.account(accountId);
  final others = [
    for (final a in r.accounts)
      if (a.id != accountId) a,
  ];
  final seen = <String, int>{};
  final items = <ImportItem>[];
  for (final row in s.rows) {
    final d = row.date;
    final key =
        '${d.year}-${d.month}-${d.day}|${row.amount}|${row.balance}|${row.raw}';
    final n = seen.update(key, (v) => v + 1, ifAbsent: () => 0);
    final ref = md5.convert(utf8.encode('$key|$n')).toString().substring(0, 16);
    items.add(ImportItem(row, ref, row.memo));
  }

  // 1. Yang sudah tercatat. Impor ulang dikenali dari sidiknya, sisanya dari
  // jumlah dan tanggal; hari yang sama didahulukan.
  final byRef = <String, Txn>{};
  final byAmount = <int, List<Txn>>{};
  for (final t in r.allTxns) {
    final v = accountDelta(t, accountId);
    if (v == 0) continue;
    for (final x in _refs(t)) {
      byRef[x] = t;
    }
    (byAmount[v] ??= []).add(t);
  }
  final used = <String>{};
  for (final i in items) {
    final t = byRef[i.ref];
    if (t != null && used.add(t.id)) i.twin = t;
  }
  for (final gap in [0, 1]) {
    for (final i in items) {
      if (i.twin != null) continue;
      final t = (byAmount[i.row.amount] ?? const <Txn>[])
          .where(
            (t) =>
                !used.contains(t.id) && _days(t.occurredAt, i.row.date) == gap,
          )
          .firstOrNull;
      if (t != null) {
        used.add(t.id);
        i.twin = t;
      }
    }
  }

  // 2. Sisi lain transfer yang lebih dulu diimpor dari dompet lain.
  final loose = <int, List<Txn>>{};
  for (final t in r.allTxns) {
    if (t.kind == TxKind.transfer ||
        t.accountId == null ||
        t.accountId == accountId ||
        t.extra[_kRef] == null ||
        t.splits.isNotEmpty ||
        !t.personal ||
        t.investId != null ||
        !_moved.hasMatch(t.extra[_kMemo] as String? ?? t.memo)) {
      continue;
    }
    (loose[accountDelta(t, t.accountId!)] ??= []).add(t);
  }
  for (final i in items) {
    if (i.twin != null) {
      i.pick = false;
      continue;
    }
    if (_moved.hasMatch(i.row.raw)) {
      final t = (loose[-i.row.amount] ?? const <Txn>[])
          .where(
            (t) => !used.contains(t.id) && _days(t.occurredAt, i.row.date) <= 1,
          )
          .firstOrNull;
      if (t != null) {
        used.add(t.id);
        i
          ..pair = t
          ..otherId = t.accountId;
        continue;
      }
    }
    i.otherId = _ownAccount(i, account, others);
  }

  // 3. Kategori: ikuti pilihan sebelumnya untuk keterangan yang mirip, lalu
  // kata kunci bawaan.
  final past = <String, String>{};
  for (final t
      in r.allTxns.toList()
        ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt))) {
    if (t.kind == TxKind.transfer || t.categoryId == null) continue;
    if (t.splits.isNotEmpty || r.category(t.categoryId)?.deleted != false) {
      continue;
    }
    for (final m in {t.memo, cleanMemo(t.extra[_kMemo] as String? ?? '')}) {
      final k = memoKey(m);
      if (k.length >= 3) past['${t.kind.name}|$k'] = t.categoryId!;
    }
  }
  for (final i in items) {
    if (i.twin != null || i.otherId != null) continue;
    i.categoryId = guessCategory(r, i, past);
  }
  return items;
}

/// Kategori untuk [i]; dipakai juga saat transfernya dibatalkan pengguna.
String? guessCategory(
  Repository r,
  ImportItem i, [
  Map<String, String> past = const {},
]) {
  final kind = i.incoming ? TxKind.income : TxKind.expense;
  // Keterangan bank yang asli ikut dilihat: nama tokonya bisa hilang saat
  // dirapikan.
  final ruled =
      ruleCategory(r, kind, i.memo) ?? ruleCategory(r, kind, i.row.raw);
  if (ruled != null) return ruled;
  final known = past['${kind.name}|${memoKey(i.memo)}'];
  if (known != null) return known;
  final q = parseQuick('${i.incoming ? '+' : '-'}1 ${i.memo}', r.categories);
  if (q != null && q.kind == kind && q.categoryId != null) return q.categoryId;
  return r.fallbackCategory(kind)?.id;
}

/// Keterangan tanpa angka dan tagar, untuk mengenali baris yang serupa.
String memoKey(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'#\S+|[^a-z ]+'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

Iterable<String> _refs(Txn t) => [
  if (t.extra[_kRef] case final String a) a,
  if (t.extra['${_kRef}2'] case final String b) b,
];

/// Dompet sendiri di sisi lain tarik tunai atau isi e-wallet/e-money.
String? _ownAccount(ImportItem i, Account? self, List<Account> others) {
  final raw = i.row.raw;
  if (_cash.hasMatch(raw)) {
    final cash = others.where((a) => a.kind == 'cash').toList();
    return cash.length == 1 ? cash.first.id : null;
  }
  if (!_topup.hasMatch(raw)) return null;
  final text = ' ${raw.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), ' ')} ';
  bool named(Account a) {
    final mark = bankMarkOf(a.name);
    if (mark == null) return false;
    return [mark.key, ...mark.aliases].any(
      (n) => text.contains(
        ' ${n.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), ' ').trim()} ',
      ),
    );
  }

  // Keluar dari bank menuju e-wallet/e-money, atau sebaliknya dilihat dari
  // mutasi e-wallet.
  final wallet = self != null && isPrepaid(self.kind);
  if (i.incoming != wallet) return null;
  final hit = others
      .where((a) => isPrepaid(a.kind) != wallet && named(a))
      .toList();
  return hit.length == 1 ? hit.first.id : null;
}

/// Hasil penyimpanan, cukup untuk membatalkannya lagi.
class ImportUndo {
  const ImportUndo(this.added, this.before);
  final List<String> added;
  final TxnSnapshot before;
}

/// Menyimpan baris yang dicentang. [adjust] digeserkan ke saldo awal dompet.
Future<ImportUndo> saveImport(
  Repository r,
  List<ImportItem> items,
  String accountId, {
  String? bookId,
  int adjust = 0,
  String? statementAccount,
}) async {
  final before = <(String, Json)>[];
  final out = <Entity>[];
  final added = <String>[];
  final perDay = <String, int>{};
  for (final i in items) {
    if (!i.pick) continue;
    final pair = i.pair;
    if (pair != null && i.otherId == pair.accountId && !pair.deleted) {
      before.add((tTxns, pair.toJson()));
      final from = i.incoming ? pair.accountId : accountId;
      final to = i.incoming ? accountId : pair.accountId;
      pair
        ..kind = TxKind.transfer
        ..accountId = from
        ..toAccountId = to
        ..categoryId = null
        ..extra['${_kRef}2'] = i.ref;
      out.add(pair);
      continue;
    }
    final d = i.row.date;
    // Tanpa jam: urutannya dijaga mengikuti mutasi.
    final n = perDay.update(
      '${d.year}-${d.month}-${d.day}',
      (v) => v + 1,
      ifAbsent: () => 0,
    );
    final id = newId();
    added.add(id);
    final transfer = i.otherId != null;
    out.add(
      Txn(
          id: id,
          bookId: bookId ?? r.defaultBookId,
          kind: i.kind,
          amount: i.row.amount.abs(),
          categoryId: transfer ? null : i.categoryId,
          accountId: transfer && i.incoming ? i.otherId : accountId,
          toAccountId: !transfer
              ? null
              : i.incoming
              ? accountId
              : i.otherId,
          occurredAt: i.row.hasTime
              ? d
              : DateTime(d.year, d.month, d.day, 12, n ~/ 60, n % 60),
          memo: i.memo,
        )
        ..extra[_kRef] = i.ref
        ..extra[_kMemo] = i.row.raw,
    );
  }
  final account = r.account(accountId);
  if (adjust != 0 && account != null) {
    before.add((tAccounts, account.toJson()));
    account.initialBalance += adjust;
    out.add(account);
  }
  await r.upsertAll(out);
  if (statementAccount != null && statementAccount.length >= 4) {
    r.settings.extra[_kAccounts] = {
      ...?(r.settings.extra[_kAccounts] as Map?),
      _tail(statementAccount): accountId,
    };
    await r.saveSettings();
  }
  return ImportUndo(added, before);
}

/// Membatalkan [saveImport].
Future<void> undoImport(Repository r, ImportUndo u) async {
  final out = <Entity>[];
  for (final id in u.added) {
    final t = r.byId(tTxns, id);
    if (t != null) out.add(t..deleted = true);
  }
  for (final (table, j) in u.before) {
    out.add(entityFromJson(table, j));
  }
  await r.upsertAll(out);
}

String _tail(String n) => n.substring(n.length - 4);

/// [own] (nomor di dompet) dan [seen] (dari mutasi, sering disamarkan) berakhir
/// dengan angka yang sama.
bool sameNumber(String own, String seen) {
  String digits(String s) => s.replaceAll(RegExp(r'\D'), '');
  final a = digits(own);
  // Bagian setelah penyamaran terakhir: "xxxxxx7890" tinggal "7890".
  final b = digits(seen.split(RegExp('[xX*•]')).last);
  if (a.length < 4 || b.length < 4) return false;
  return a.length >= b.length ? a.endsWith(b) : b.endsWith(a);
}

/// Dompet yang paling mungkin untuk mutasi [s]: yang dipakai terakhir kali
/// untuk nomor rekening ini, atau yang namanya cocok dengan banknya.
Account? accountFor(Repository r, Statement s) {
  final n = s.account;
  if (n != null && n.length >= 4) {
    final id = (r.settings.extra[_kAccounts] as Map?)?[_tail(n)];
    final a = r.account(id as String?);
    if (a != null && !a.deleted) return a;
    // Nomor yang diisi sendiri di dompetnya.
    final own = r.accounts.where((a) => sameNumber(a.number, n)).toList();
    if (own.length == 1) return own.first;
  }
  if (s.bank == null) return null;
  final hit = r.accounts
      .where((a) => bankMarkOf(a.name)?.key == s.bank)
      .toList();
  return hit.length == 1 ? hit.first : null;
}

/// Selisih saldo bank dengan saldo di Celengin setelah [items] disimpan, pada
/// tanggal transaksi terakhir di mutasi. Null bila mutasinya tanpa saldo.
int? balanceGap(
  Repository r,
  Statement s,
  List<ImportItem> items,
  String accountId,
) {
  final closing = s.closing;
  final account = r.account(accountId);
  if (closing == null || account == null) return null;
  final last = s.rows.last.date;
  final end = DateTime(last.year, last.month, last.day + 1);
  var bal = account.initialBalance;
  for (final t in r.allTxns) {
    // Catatan yang dipasangkan bisa bertanggal sehari sesudahnya.
    if (t.occurredAt.isBefore(end)) bal += accountDelta(t, accountId);
  }
  for (final i in items) {
    if (i.pick) bal += i.row.amount;
    if (i.twin != null && !i.twin!.occurredAt.isBefore(end)) {
      bal += i.row.amount;
    }
  }
  return closing - bal;
}
