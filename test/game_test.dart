import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/game.dart';
import 'package:flutter_test/flutter_test.dart';

Txn tx(
  DateTime at, {
  int amt = 10000,
  TxKind k = TxKind.expense,
  String? cat,
}) => Txn(
  id: newId(),
  bookId: 'b',
  kind: k,
  amount: amt,
  accountId: 'a',
  categoryId: cat,
  occurredAt: at,
);

void main() {
  final now = DateTime(2026, 12, 7, 15);

  test('streak: hari ini belum mencatat tidak memutus rangkaian', () {
    final t = [
      for (var i = 1; i <= 5; i++) tx(DateTime(2026, 12, 7 - i, 9)),
      tx(DateTime(2026, 11, 20)),
      tx(DateTime(2026, 11, 21)),
    ];
    final s = recordStreak(t, now);
    expect(s.current, 5);
    expect(s.today, isFalse);
    expect(s.best, 5);
    final s2 = recordStreak([...t, tx(DateTime(2026, 12, 7, 8))], now);
    expect(s2.current, 6);
    expect(s2.today, isTrue);
  });

  test('streak: tagihan otomatis dan data contoh tidak dihitung', () {
    final auto = tx(DateTime(2026, 12, 7))..recurringId = 'r';
    final sample = tx(DateTime(2026, 12, 6))..extra['sample'] = true;
    expect(recordStreak([auto, sample], now).current, 0);
  });

  test('streak terpanjang melewati pergantian bulan', () {
    final t = [for (var d = 25; d <= 34; d++) tx(DateTime(2026, 10, d))];
    expect(recordStreak(t, now).best, 10);
    expect(recordStreak(t, now).current, 0);
  });

  test('tantangan hari tanpa belanja', () {
    final c = Challenge(
      id: 'c',
      kind: ChallengeKind.nospend,
      title: '',
      start: DateTime(2026, 12, 1),
      days: 7,
      target: 3,
    );
    // Belanja 1, 2, 4 Des; hari bebas: 3, 5, 6 → menang.
    final t = [
      tx(DateTime(2026, 12, 1)),
      tx(DateTime(2026, 12, 2)),
      tx(DateTime(2026, 12, 4)),
    ];
    expect(evaluateChallenge(c, t, now).status, ChallengeStatus.won);
    // Belanja setiap hari sampai 6 Des: sisa 7 Des saja → kalah.
    final all = [for (var d = 1; d <= 6; d++) tx(DateTime(2026, 12, d))];
    expect(evaluateChallenge(c, all, now).status, ChallengeStatus.lost);
    // Hari ini belum dihitung sebagai bebas belanja.
    final st = evaluateChallenge(
      c,
      all.take(4).toList(),
      DateTime(2026, 12, 6, 10),
    );
    expect(st.status, ChallengeStatus.active);
  });

  test('tantangan batas kategori termasuk subkategori', () {
    final c = Challenge(
      id: 'c',
      kind: ChallengeKind.catcap,
      title: '',
      start: DateTime(2026, 12, 1),
      days: 7,
      amount: 50000,
      categoryId: 'kopi',
    );
    final t = [
      tx(DateTime(2026, 12, 2), amt: 30000, cat: 'kopi'),
      tx(DateTime(2026, 12, 3), amt: 15000, cat: 'kopi-susu'),
      tx(DateTime(2026, 12, 3), amt: 900000, cat: 'lain'),
    ];
    final ids = {'kopi', 'kopi-susu'};
    expect(
      evaluateChallenge(c, t, DateTime(2026, 12, 5), categoryIds: ids).status,
      ChallengeStatus.active,
    );
    expect(
      evaluateChallenge(c, t, DateTime(2026, 12, 9), categoryIds: ids).status,
      ChallengeStatus.won,
    );
    t.add(tx(DateTime(2026, 12, 4), amt: 6000, cat: 'kopi-susu'));
    expect(
      evaluateChallenge(c, t, DateTime(2026, 12, 5), categoryIds: ids).status,
      ChallengeStatus.lost,
    );
  });

  test('tantangan batas harian dan menabung', () {
    final cap = Challenge(
      id: 'd',
      kind: ChallengeKind.dailycap,
      title: '',
      start: DateTime(2026, 12, 1),
      days: 3,
      amount: 50000,
    );
    final ok = [
      tx(DateTime(2026, 12, 1), amt: 30000),
      tx(DateTime(2026, 12, 1), amt: 20000),
    ];
    expect(evaluateChallenge(cap, ok, now).status, ChallengeStatus.won);
    expect(
      evaluateChallenge(cap, [
        ...ok,
        tx(DateTime(2026, 12, 2), amt: 50001),
      ], now).status,
      ChallengeStatus.lost,
    );
    final save = Challenge(
      id: 's',
      kind: ChallengeKind.save,
      title: '',
      start: DateTime(2026, 11, 1),
      days: 30,
      amount: 1000000,
    );
    final t = [
      tx(DateTime(2026, 11, 2), amt: 3000000, k: TxKind.income),
      tx(DateTime(2026, 11, 5), amt: 1500000),
      tx(DateTime(2026, 12, 1), amt: 9000000), // di luar periode
    ];
    expect(evaluateChallenge(save, t, now).status, ChallengeStatus.won);
    expect(
      evaluateChallenge(save, t, DateTime(2026, 11, 20)).status,
      ChallengeStatus.active,
    );
  });

  test('lencana dari data', () {
    final t = [for (var i = 0; i < 8; i++) tx(DateTime(2026, 11, 1 + i))];
    final p = badgeProgress(
      txns: t,
      goals: [],
      debts: [],
      challenges: [],
      now: now,
    );
    expect(p['first']!.$1 >= p['first']!.$2, isTrue);
    expect(p['streak7']!.$1, 8);
    expect(p['count100']!.$1, 8);
    // Sesudah 8 Nov tidak ada belanja: banyak hari bebas belanja di November.
    expect(p['nospend5']!.$1 >= 5, isTrue);
    expect(p['saver3']!.$1, 0);
  });

  test('tantangan dibuat siang hari: belanja pagi itu tidak dihitung', () {
    final made = DateTime.utc(2026, 12, 7, 6); // 13.00 WIB
    final c = Challenge(
      id: 'd',
      kind: ChallengeKind.dailycap,
      title: '',
      start: DateTime(2026, 12, 7),
      days: 7,
      amount: 50000,
    )..since = made;
    final pagi = tx(DateTime(2026, 12, 7, 8), amt: 200000)
      ..updatedAt = made.subtract(const Duration(hours: 5));
    final sore = tx(DateTime(2026, 12, 7, 17), amt: 30000)
      ..updatedAt = made.add(const Duration(hours: 4));
    expect(
      evaluateChallenge(c, [pagi, sore], now).status,
      ChallengeStatus.active,
    );
    // Dicatat sesudah tantangan dimulai (walau jamnya pagi) tetap dihitung.
    final telat = tx(DateTime(2026, 12, 7, 9), amt: 60000)
      ..updatedAt = made.add(const Duration(hours: 1));
    expect(
      evaluateChallenge(c, [pagi, telat], now).status,
      ChallengeStatus.lost,
    );
  });

  test('batas kategori menghitung bagian split', () {
    final c = Challenge(
      id: 'e',
      kind: ChallengeKind.catcap,
      title: '',
      start: DateTime(2026, 12, 1),
      days: 7,
      amount: 50000,
      categoryId: 'kopi',
    );
    final t = tx(DateTime(2026, 12, 2), amt: 100000, cat: 'makan')
      ..splits = [TxSplit('makan', 40000), TxSplit('kopi', 60000)];
    expect(evaluateChallenge(c, [t], now).status, ChallengeStatus.lost);
    // 60.000 / 4 periode × 80% = 12.000
    final old = tx(DateTime(2026, 10, 1), amt: 1000, cat: 'makan');
    expect(suggestCap([t, old], {'kopi'}, 7, now), 12000);
    // Baru mencatat seminggu: rata-ratanya dari seminggu itu saja.
    expect(suggestCap([t], {'kopi'}, 7, now), 48000);
  });

  test('lencana tantangan ikut menghitung subkategori', () {
    final c = Challenge(
      id: 'f',
      kind: ChallengeKind.catcap,
      title: '',
      start: DateTime(2026, 11, 1),
      days: 7,
      amount: 50000,
      categoryId: 'jajan',
    );
    final t = [tx(DateTime(2026, 11, 2), amt: 90000, cat: 'jajan-kopi')];
    int won(Set<String>? Function(Challenge)? f) => badgeProgress(
      txns: t,
      goals: [],
      debts: [],
      challenges: [c],
      now: now,
      challengeCats: f,
    )['challenge1']!.$1;
    expect(won(null), 1); // tanpa subkategori: terlihat menang (salah)
    expect(won((_) => {'jajan', 'jajan-kopi'}), 0);
  });
}
