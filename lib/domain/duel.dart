/// Tantangan di buku bersama: satu yang berjalan per buku, dihitung di tiap HP
/// dari catatan buku itu saja. Tidak menyentuh jaringan.
library;

import '../core/format.dart' show clipText;
import '../data/models.dart';
import '../data/repository.dart';

enum DuelKind {
  /// Siapa yang mencatat di lebih banyak hari.
  rajin,

  /// Belanja buku ini bersama-sama di bawah batas.
  hemat,
}

class Duel {
  const Duel({
    required this.kind,
    required this.start,
    required this.days,
    required this.at,
    this.amount = 0,
    this.by = '',
    this.off = false,
  });
  final DuelKind kind;
  final DateTime start;
  final int days, amount;

  /// Kapan dibuat atau dihentikan (UTC); yang terakhir yang berlaku.
  final DateTime at;

  /// Pembuatnya. Kosong = diri sendiri.
  final String by;

  /// Dihentikan sebelum selesai.
  final bool off;

  /// Id barisnya di server. Versi lama melewati baris yang tidak dikenalnya.
  static const id = 'tantangan';

  DateTime get end => DateTime(start.year, start.month, start.day + days - 1);

  Json toJson() => {
    'id': id,
    'kind': id,
    'type': kind.name,
    'start': ymd(start),
    'days': days,
    'amount': amount,
    'at': at.toUtc().toIso8601String(),
    'by': by,
    if (off) 'off': true,
  };

  /// Null bila isinya tidak masuk akal.
  static Duel? parse(Object? j, DateTime now) {
    if (j is! Map || j['kind'] != id) return null;
    final kind = DuelKind.values.asNameMap()[j['type']];
    final start = DateTime.tryParse('${j['start']}');
    final at = DateTime.tryParse('${j['at']}');
    final days = j['days'], amount = j['amount'];
    if (kind == null ||
        start == null ||
        at == null ||
        days is! int ||
        days < 1 ||
        days > 60 ||
        amount is! int ||
        amount < 0 ||
        (kind == DuelKind.hemat && amount == 0) ||
        // Jam HP yang melompat ke depan tidak boleh mengunci bukunya.
        at.isAfter(now.toUtc().add(const Duration(days: 1)))) {
      return null;
    }
    return Duel(
      kind: kind,
      start: dayOf(start),
      days: days,
      at: at,
      amount: amount,
      by: clipText('${j['by'] ?? ''}', 40),
      off: j['off'] == true,
    );
  }
}

const _mine = 'aku';

Map<String, Object?> _all(Book b) => switch (b.extra['duels']) {
  final Map m => Map<String, Object?>.from(m),
  _ => {},
};

/// Tantangan terakhir di [b], termasuk yang sudah selesai. Null bila tidak ada
/// atau dihentikan.
Duel? duelOf(Book b, DateTime now) {
  Duel? last;
  for (final j in _all(b).values) {
    final d = Duel.parse(j, now);
    if (d != null && (last == null || d.at.isAfter(last.at))) last = d;
  }
  return last == null || last.off ? null : last;
}

/// Tantangan yang dibuat di sini dan belum dikirim, null bila tidak ada.
Json? duelToSend(Book b, String by) {
  final j = _all(b)[_mine];
  if (j is! Map || b.extra['duel_sent'] == '${b.share?.id}|${j['at']}') {
    return null;
  }
  return {...Json.from(j), 'by': by};
}

void markDuelSent(Book b, Json j) =>
    b.extra['duel_sent'] = '${b.share?.id}|${j['at']}';

/// Simpan tantangan buatan sendiri.
void setDuel(Book b, Duel d) =>
    b.extra['duels'] = {..._all(b), _mine: d.toJson()};

/// Terima tantangan dari anggota [author]. Mengembalikan true bila berubah.
bool takeDuel(Book b, String author, Json j, DateTime now) {
  final d = Duel.parse(j, now);
  if (d == null) return false;
  final all = _all(b);
  if ((all[author] as Map?)?['at'] == j['at']) return false;
  b.extra['duels'] = {...all, author: d.toJson()};
  return true;
}

class DuelState {
  const DuelState(this.scores, this.spent, this.day, this.done);

  /// Hari mencatat tiap orang, terbanyak di atas. Nama kosong = diri sendiri.
  final List<(String, int)> scores;

  /// Belanja buku selama tantangan.
  final int spent;

  /// Hari ke berapa, dan apakah sudah selesai.
  final int day;
  final bool done;

  /// Pemenang; null bila seri atau belum ada yang mencatat.
  String? get winner =>
      scores.isEmpty ||
          scores.first.$2 == 0 ||
          (scores.length > 1 && scores[1].$2 == scores.first.$2)
      ? null
      : scores.first.$1;
}

DuelState duelState(Repository r, Book b, Duel d, DateTime now) {
  final today = dayOf(now);
  final days = <String, Set<DateTime>>{'': {}};
  var spent = 0;
  for (final t in r.txnsOfBook(b.id)) {
    final day = dayOf(t.occurredAt);
    if (t.deleted || day.isBefore(d.start) || day.isAfter(d.end)) continue;
    if (t.kind == TxKind.transfer || !t.personal) continue;
    (days[t.foreign ? t.byName : ''] ??= {}).add(day);
    if (t.kind == TxKind.expense) spent += t.amount;
  }
  final n =
      DateTime.utc(today.year, today.month, today.day)
          .difference(DateTime.utc(d.start.year, d.start.month, d.start.day))
          .inDays +
      1;
  return DuelState(
    [for (final e in days.entries) (e.key, e.value.length)]
      ..sort((a, b) => b.$2.compareTo(a.$2)),
    spent,
    n.clamp(0, d.days),
    today.isAfter(d.end),
  );
}
