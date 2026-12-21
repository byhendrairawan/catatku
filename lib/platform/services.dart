import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../ui/screens/settings_screen.dart' show exportJson;
import '../domain/calc.dart';
import 'files.dart';
import 'gdrive.dart';
import 'home_widget.dart';
import 'notify.dart';
import '../domain/errors.dart';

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
    unawaited(runAutoBackup(r));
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
    // Linux: catatan pengingat yang sudah tampil hari ini (tidak disinkron).
    final today = ymd(DateTime.now());
    final log = r.settings.extra['notif_shown'];
    final shown = log is Map && log['d'] == today
        ? {...(log['k'] as List? ?? const []).cast<String>()}
        : <String>{};
    await Notifier.reschedule(
      settings: r.settings,
      rules: r.recurring,
      debts: r.debts,
      vehicles: r.vehicles,
      money: m.plain,
      shown: shown,
      onShown: (key) async {
        final d = ymd(DateTime.now());
        if (d != today) shown.clear();
        shown.add(key);
        r.settings.extra['notif_shown'] = {'d': d, 'k': shown.toList()};
        await r.saveSettings();
      },
    );
  } catch (_) {
    // Pengingat tidak boleh mengganggu aplikasi.
  }
}

Future<void> runAutoBackup(Repository r, {bool force = false}) async {
  final s = r.settings;
  final today = ymd(DateTime.now());
  if (s.autoBackup && (force || s.lastBackup != today)) {
    try {
      final path = await autoBackup(exportJson(r));
      if (path != null) {
        s.lastBackup = today;
        await r.saveSettings();
      }
    } catch (e) {
      debugPrint('Cadangan otomatis gagal: $e');
    }
  }
  await runDriveBackup(r);
}

/// Cadangan harian ke Google Drive (bila terhubung). Tidak pernah melempar
/// galat: kegagalan dicatat di Settings agar tampil di Pengaturan.
Future<DriveFile?> runDriveBackup(
  Repository r, {
  bool force = false,
  DriveClient? client,
}) async {
  final s = r.settings;
  if (!s.driveConnected || !s.driveConfigured) return null;
  if (!force && (!s.driveAuto || s.driveLast == ymd(DateTime.now()))) {
    return null;
  }
  try {
    final f = await (client ?? DriveClient(s)).upload(exportJson(r));
    s.extra['gd_last'] = ymd(DateTime.now());
    s.extra.remove('gd_error');
    await r.saveSettings();
    return f;
  } catch (e) {
    s.extra['gd_error'] = e is DriveException ? e.message : friendlyError(e);
    await r.saveSettings();
    debugPrint('Cadangan Drive gagal: $e');
    return null;
  }
}
