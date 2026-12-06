import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../ui/screens/settings_screen.dart' show exportJson;
import 'files.dart';
import 'notify.dart';

/// Layanan latar: cadangan otomatis harian dan penjadwalan ulang pengingat.
Future<void> startServices(Repository r) async {
  unawaited(runAutoBackup(r));
  unawaited(rescheduleReminders(r));
  Timer? t;
  r.addListener(() {
    t?.cancel();
    t = Timer(const Duration(seconds: 4), () => rescheduleReminders(r));
  });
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
