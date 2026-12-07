import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../ui/screens/settings_screen.dart' show exportJson;
import '../domain/calc.dart';
import 'files.dart';
import 'home_widget.dart';
import 'notify.dart';

/// Layanan latar: cadangan otomatis harian dan penjadwalan ulang pengingat.
Future<void> startServices(Repository r) async {
  unawaited(runAutoBackup(r));
  unawaited(rescheduleReminders(r));
  unawaited(refreshHomeWidget(r));
  Timer? t, w;
  r.addListener(() {
    t?.cancel();
    t = Timer(const Duration(seconds: 4), () => rescheduleReminders(r));
    w?.cancel();
    w = Timer(const Duration(seconds: 1), () => refreshHomeWidget(r));
  });
  // Aplikasi sering dibiarkan terbuka/di latar berhari-hari: saat tanggal
  // berganti, buat tagihan/gaji berulang yang jatuh tempo dan segarkan widget
  // (sebelumnya hanya terjadi saat aplikasi baru dibuka).
  var day = ymd(DateTime.now());
  void newDay() {
    final d = ymd(DateTime.now());
    if (d == day) return;
    day = d;
    r.runRecurring();
    unawaited(refreshHomeWidget(r));
  }

  Timer.periodic(const Duration(minutes: 5), (_) => newDay());
  AppLifecycleListener(onResume: newDay);
}

/// Isi widget layar utama: sisa bulan ini dan belanja hari ini.
Future<void> refreshHomeWidget(Repository r) async {
  if (!homeWidgetSupported) return;
  final s = r.settings;
  final now = DateTime.now();
  final range = periodRange(
    PeriodType.month,
    0,
    now,
    monthStart: s.monthStart,
    weekStart: s.weekStart,
  );
  final prev = periodRange(
    PeriodType.month,
    -1,
    now,
    monthStart: s.monthStart,
    weekStart: s.weekStart,
  );
  final ins = monthInsight(r.txns, range, prev, now);
  final today = ymd(now);
  final spent = r.txns
      .where(
        (t) =>
            t.kind == TxKind.expense &&
            t.personal &&
            ymd(t.occurredAt) == today,
      )
      .fold<int>(0, (a, t) => a + t.amount);
  final m = Money(s);
  final hide = s.hideAmounts || s.pin.isNotEmpty;
  await updateHomeWidget(
    label: 'Sisa bulan ini',
    amount: hide ? '••••••' : m.plain(ins.net),
    today: hide
        ? 'Ketuk + untuk catat cepat'
        : spent == 0
        ? 'Belum ada belanja hari ini'
        : 'Belanja hari ini ${m.plain(spent)}',
  );
}

Future<void> rescheduleReminders(Repository r) async {
  try {
    final m = Money(r.settings);
    await Notifier.reschedule(
      settings: r.settings,
      rules: r.recurring,
      debts: r.debts,
      vehicles: r.vehicles,
      money: m.plain,
    );
  } catch (_) {
    // Pengingat tidak boleh mengganggu aplikasi.
  }
}

Future<void> runAutoBackup(Repository r, {bool force = false}) async {
  final s = r.settings;
  if (!s.autoBackup) return;
  final today = ymd(DateTime.now());
  if (!force && s.lastBackup == today) return;
  try {
    final path = await autoBackup(exportJson(r));
    if (path == null) return;
    s.lastBackup = today;
    await r.saveSettings();
  } catch (e) {
    debugPrint('Cadangan otomatis gagal: $e');
  }
}
