/// Mengubah isi CSV (mutasi bank, ekspor aplikasi lain, atau ekspor Celengin
/// sendiri) menjadi catatan, lengkap dengan dompet, kategori, dan transfernya.
library;

import '../core/presets.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../data/seed.dart' show palette;
import 'auto_rule.dart' show ruleCategory;
import 'quick_entry.dart';
import 'csv_text.dart';

/// Letak tiap kolom; null berarti tidak ada di berkas.
class CsvColumns {
  const CsvColumns({
    this.date,
    this.amount,
    this.credit,
    this.memo,
    this.kind,
    this.category,
    this.account,
    this.toAccount,
    this.time,
    this.book,
    this.subcategory,
  });
  final int? date, amount, credit, memo;
  final int? kind, category, account, toAccount, time, book;

  /// Subkategori di kolom terpisah, seperti ekspor Money Manager.
  final int? subcategory;
}

class CsvResult {
  const CsvResult({
    this.txns = const [],
    this.accounts = const [],
    this.categories = const [],
    this.skipped = 0,
  });
  final List<Txn> txns;

  /// Dompet dan kategori yang ada di berkas tetapi belum ada di Celengin.
  final List<Account> accounts;
  final List<Category> categories;

  /// Baris yang tidak bisa dibaca: tanpa tanggal, tanpa jumlah, atau transfer
  /// yang pasangannya tidak ditemukan.
  final int skipped;

  /// Yang perlu disimpan bersama [use] (sebagian dari [txns]): hanya dompet
  /// dan kategori baru yang benar-benar dipakai.
  List<Entity> entitiesFor(List<Txn> use) {
    final acc = {
      for (final t in use) ...[?t.accountId, ?t.toAccountId],
    };
    final cat = {for (final t in use) ?t.categoryId};
    cat.addAll([
      for (final c in categories)
        if (cat.contains(c.id)) ?c.parentId,
    ]);
    return [
      ...accounts.where((a) => acc.contains(a.id)),
      ...categories.where((c) => cat.contains(c.id)),
      ...use,
    ];
  }
}

/// Tanggal di berkas ini ditulis bulan dulu, mis. "12/25/2026"? Dilihat dari
/// seluruh kolomnya, supaya "12/05/2026" di berkas yang sama ikut benar.
bool monthFirst(Iterable<String> dates) {
  var us = false;
  for (final s in dates) {
    final m = RegExp(r'^\s*(\d{1,2})[/.-](\d{1,2})[/.-]\d{2,4}').firstMatch(s);
    if (m == null) continue;
    final a = int.parse(m[1]!), b = int.parse(m[2]!);
    if (a > 12) return false;
    if (b > 12) us = true;
  }
  return us;
}

/// "12/05/2026" yang ditulis bulan dulu menjadi "05/12/2026".
String _dayFirst(String s) => s.replaceFirstMapped(
  RegExp(r'^\s*(\d{1,2})([/.-])(\d{1,2})(?=[/.-]\d{2,4})'),
  (m) => '${m[3]}${m[2]}${m[1]}',
);

/// "Makan > Kopi" dan "Makan: Kopi" menjadi "Makan/Kopi", seperti di Celengin.
String _path(String s) =>
    s.trim().replaceAll(RegExp(r'\s*(?: > |: | / )\s*'), '/');

/// Nama yang pantas jadi dompet baru, bukan nomor rekening atau kode.
bool _isName(String s) => RegExp(r'[A-Za-z]').hasMatch(s);

String _cut(String s, int n) => String.fromCharCodes(s.runes.take(n)).trim();

/// Nama sepanjang ini masih muat; sisanya dipotong.
const _maxName = 40;

Account _newAccount(String name, int sort) {
  final mark = bankMarkOf(name);
  final preset = mark == null
      ? null
      : accountPresets.where((p) => p.$1 == mark.key).firstOrNull;
  final low = name.toLowerCase();
  final kind =
      preset?.$2 ??
      (RegExp(r'\b(cash|tunai|dompet|wallet)\b').hasMatch(low)
          ? 'cash'
          : RegExp(r'\b(credit|kredit)\b').hasMatch(low)
          ? 'credit'
          : 'bank');
  final k = kindOf(kind);
  return Account(
    id: newId(),
    name: _cut(name, _maxName),
    icon: k.icon,
    color: preset?.$3 ?? palette[sort % palette.length],
    type: k.liability ? AccountType.liability : AccountType.asset,
    sort: sort,
  )..kind = kind;
}

/// Membaca [rows]. Dengan [create], dompet dan kategori yang belum ada dibuat;
/// tanpa itu, dompetnya [accountId] dan kategorinya ditebak dari keterangan.
CsvResult readCsv(
  Repository r,
  List<List<String>> rows,
  CsvColumns col, {
  required bool header,
  String? accountId,
  bool create = false,
}) {
  final body = [
    for (final row in rows.skip(header ? 1 : 0))
      if (row.any((x) => x.trim().isNotEmpty)) row,
  ];
  String at(List<String> row, int? i) =>
      i != null && i < row.length ? row[i] : '';
  final us = monthFirst(body.map((row) => at(row, col.date)));
  final cats = r.categories;
  final newAcc = <String, Account>{};
  final newCat = <String, Category>{};

  String? account(String name) {
    name = _cut(name.trim(), _maxName);
    if (name.isEmpty) return accountId;
    final low = name.toLowerCase();
    final has = r.accounts
        .where((a) => a.name.toLowerCase() == low)
        .firstOrNull;
    if (has != null) return has.id;
    if (!create || !_isName(name)) return accountId;
    return (newAcc[low] ??= _newAccount(
      name,
      r.accounts.length + newAcc.length,
    )).id;
  }

  Category root(TxKind k, String name) =>
      r
          .rootsOf(k)
          .where((c) => c.name.toLowerCase() == name.toLowerCase())
          .firstOrNull ??
      (newCat['${k.name}|${name.toLowerCase()}'] ??= Category(
        id: newId(),
        name: _cut(name, _maxName),
        color: palette[(cats.length + newCat.length) % palette.length],
        kind: k,
        sort: cats.length + newCat.length,
      ));

  String? category(TxKind k, String raw) {
    final path = _path(raw).split('/').map((x) => _cut(x, _maxName)).join('/');
    if (path.isEmpty) return null;
    final has = r.byPath(k, path);
    // "Makan/Kopi" yang hanya cocok induknya: subnya masih bisa dibuat.
    final whole =
        has != null &&
        (!path.contains('/') ||
            has.parentId != null ||
            has.name.toLowerCase() == path.toLowerCase());
    if (whole || !create || !_isName(path)) return has?.id;
    // Sudah ada sebagai subkategori: tidak dibuat kembar.
    if (!path.contains('/')) {
      final low = path.toLowerCase();
      final sub = r
          .categoriesOf(k)
          .where((c) => c.name.toLowerCase() == low)
          .firstOrNull;
      return (sub ?? root(k, path)).id;
    }
    final i = path.indexOf('/');
    final parent = root(k, path.substring(0, i));
    final name = path.substring(i + 1);
    if (name.isEmpty) return parent.id;
    return (newCat['${k.name}|${path.toLowerCase()}'] ??= Category(
      id: newId(),
      name: _cut(name, _maxName),
      icon: parent.icon,
      color: parent.color,
      kind: k,
      sort: cats.length + newCat.length,
    )..parentId = parent.id).id;
  }

  // Bila ada angka negatif di kolom jumlah, angka positif dianggap pemasukan.
  final signed = body.any(
    (row) => (parseLooseAmount(at(row, col.amount)) ?? 0) < 0,
  );
  final out = <Txn>[];
  // Transfer yang ditulis dua baris: keluar dari satu dompet, masuk ke lain.
  final halves = <(Txn, bool incoming)>[];
  var skipped = 0;
  for (final row in body) {
    final when = at(row, col.date);
    final d = parseLooseDate(us ? _dayFirst(when) : when);
    if (d == null) {
      skipped++;
      continue;
    }
    final raw = at(row, col.amount);
    final v = parseLooseAmount(raw) ?? 0;
    final cr = (parseLooseAmount(at(row, col.credit)) ?? 0).abs();
    TxKind kind;
    int amount;
    if (col.credit != null) {
      kind = v != 0 ? TxKind.expense : TxKind.income;
      amount = v != 0 ? v.abs() : cr;
    } else {
      amount = v.abs();
      final isCr =
          raw.trim().startsWith('+') ||
          RegExp(r'(?<![A-Za-z])CR\b', caseSensitive: false).hasMatch(raw);
      kind = isCr || (signed && v > 0) ? TxKind.income : TxKind.expense;
    }
    if (amount == 0) {
      skipped++;
      continue;
    }
    // Kolom "Jenis": jangan jadikan pemasukan sebagai pengeluaran.
    final jenis = at(row, col.kind).trim().toLowerCase();
    final transfer = jenis.contains('transfer');
    if (transfer) {
      if (RegExp(r'\b(in|incoming|masuk)\b').hasMatch(jenis)) {
        kind = TxKind.income;
      } else if (RegExp(r'\b(out|outgoing|keluar)\b').hasMatch(jenis)) {
        kind = TxKind.expense;
      }
    } else if (RegExp(r'pendapatan|pemasukan|income').hasMatch(jenis) ||
        RegExp(r'^(cr|c|k|kredit|credit|masuk|inc)\.?$').hasMatch(jenis)) {
      kind = TxKind.income;
    } else if (RegExp(r'pengeluaran|expense|spending').hasMatch(jenis) ||
        RegExp(r'^(db|dr|d|debit|debet|keluar|exp)\.?$').hasMatch(jenis)) {
      kind = TxKind.expense;
    }
    final memo = at(row, col.memo).trim();
    final hm = RegExp(r'^(\d{1,2})[:.](\d{2})').firstMatch(at(row, col.time));
    final bookName = at(row, col.book).trim().toLowerCase();
    final book = bookName.isEmpty
        ? null
        : r.books.where((b) => b.name.toLowerCase() == bookName).firstOrNull;
    final t = Txn(
      id: newId(),
      bookId: book?.id ?? r.defaultBookId,
      kind: kind,
      amount: amount,
      accountId: account(at(row, col.account)),
      occurredAt: DateTime(
        d.year,
        d.month,
        d.day,
        hm == null ? 12 : int.parse(hm[1]!).clamp(0, 23),
        hm == null ? 0 : int.parse(hm[2]!).clamp(0, 59),
      ),
      memo: memo,
    );
    if (transfer) {
      final name = at(row, col.toAccount).trim();
      if (name.isEmpty) {
        halves.add((t, kind == TxKind.income));
        continue;
      }
      final to = account(name);
      if (to == null || to == t.accountId) {
        skipped++;
        continue;
      }
      out.add(
        t
          ..kind = TxKind.transfer
          ..toAccountId = to,
      );
      continue;
    }
    final guess = parseQuick('$memo 1', cats);
    t.categoryId =
        category(kind, () {
          final c = at(row, col.category).trim();
          final sub = at(row, col.subcategory).trim();
          return c.isEmpty || sub.isEmpty ? c : '$c/$sub';
        }()) ??
        ruleCategory(r, kind, memo) ??
        (guess?.kind == kind ? guess?.categoryId : null) ??
        r
            .categoriesOf(kind)
            .where((c) => c.name == 'Lainnya')
            .firstOrNull
            ?.id ??
        r.fallbackCategory(kind)?.id;
    out.add(t);
  }

  final waiting = [
    for (final (t, incoming) in halves)
      if (incoming) t,
  ];
  for (final (t, incoming) in halves) {
    if (incoming) continue;
    final i = waiting.indexWhere(
      (x) =>
          x.amount == t.amount &&
          x.accountId != t.accountId &&
          x.occurredAt.difference(t.occurredAt).inHours.abs() < 24,
    );
    if (i < 0) {
      skipped++;
      continue;
    }
    out.add(
      t
        ..kind = TxKind.transfer
        ..toAccountId = waiting.removeAt(i).accountId,
    );
  }
  skipped += waiting.length;
  return CsvResult(
    txns: out,
    accounts: newAcc.values.toList(),
    categories: newCat.values.toList(),
    skipped: skipped,
  );
}
