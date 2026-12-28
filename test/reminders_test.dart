import 'package:catatku/data/models.dart';
import 'package:catatku/domain/reminders.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String rp(int v) => 'Rp$v';
  final s = Settings()
    ..remindDaily = true
    ..remindHour = 20
    ..remindBills = true;
  final debt = Debt(
    id: 'd1',
    person: 'Budi',
    amount: 500000,
    kind: DebtKind.owe,
    due: DateTime(2026, 12, 19),
  );

  test('harian berikutnya dan utang H-1 jam 9', () {
    final p = planReminders(
      settings: s,
      rules: const [],
      debts: [debt],
      money: rp,
      now: DateTime(2026, 12, 18, 7),
    );
    final daily = p.firstWhere((r) => r.daily);
    expect(daily.at, DateTime(2026, 12, 18, 20));
    final d = p.firstWhere((r) => r.key.startsWith('debt:'));
    expect(d.at, DateTime(2026, 12, 18, 9));
    expect(d.key, 'debt:d1:2026-12-18');
    expect(d.title, 'Besok bayar utang ke Budi');
  });

  test('yang terlewat hari ini hanya ikut bila diminta (Linux)', () {
    final now = DateTime(2026, 12, 18, 13);
    List<PlannedReminder> plan(bool past) => planReminders(
      settings: s,
      rules: const [],
      debts: [debt],
      money: rp,
      now: now,
      includePastToday: past,
    );
    expect(plan(false).where((r) => r.key.startsWith('debt:')), isEmpty);
    expect(plan(true).where((r) => r.key.startsWith('debt:')).length, 1);
    // Harian lewat jam 20 pindah ke besok.
    final late = planReminders(
      settings: s,
      rules: const [],
      debts: const [],
      money: rp,
      now: DateTime(2026, 12, 18, 21),
    );
    expect(late.first.at, DateTime(2026, 12, 19, 20));
    expect(late, hasLength(remindDays));
  });

  test('pengingat tagihan mati: hanya harian', () {
    final off = Settings()
      ..remindDaily = true
      ..remindBills = false;
    final p = planReminders(
      settings: off,
      rules: const [],
      debts: [debt],
      money: rp,
      now: DateTime(2026, 12, 18, 7),
    );
    expect(p, hasLength(remindDays));
    expect(p.every((r) => r.daily), isTrue);
  });
}
