import 'home_widget_io.dart'
    if (dart.library.js_interop) 'home_widget_web.dart'
    as impl;

/// Widget layar utama HP (Android). Di platform lain tidak melakukan apa-apa.
bool get homeWidgetSupported => impl.supported;

/// Perbarui isi widget. [day] tanggal yang dihitung di [today] dan [until] hari
/// terakhir periodenya (yyyy-MM-dd): lewat dari itu widget tidak lagi
/// menampilkan angka lama. Kosong bila isinya tidak bergantung tanggal.
/// [streak] rangkaian hari mencatat, tampil sampai [streakUntil].
Future<void> updateHomeWidget({
  required String label,
  required String amount,
  required String today,
  required String day,
  required String until,
  required String streak,
  required String streakUntil,
}) => impl.update(
  label: label,
  amount: amount,
  today: today,
  day: day,
  until: until,
  streak: streak,
  streakUntil: streakUntil,
);

/// Perbarui widget target dan anggaran.
Future<void> updateGoalWidget({
  required String label,
  required String goal,
  required int percent,
  required String budget,
}) => impl.updateGoals(
  label: label,
  goal: goal,
  percent: percent,
  budget: budget,
);

/// Panggil [onLaunch] dengan alamat (mis. catatku://catat) saat aplikasi
/// dibuka dari widget, termasuk bila aplikasi baru dijalankan karenanya.
void listenHomeWidget(void Function(Uri uri) onLaunch) => impl.listen(onLaunch);
