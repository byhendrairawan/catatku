bool get supported => false;

Future<void> update({
  required String label,
  required String amount,
  required String today,
  required String day,
  required String until,
  required String streak,
  required String streakUntil,
}) async {}

void listen(void Function(Uri uri) onLaunch) {}

Future<void> updateGoals({
  required String label,
  required String goal,
  required int percent,
  required String budget,
}) async {}
