import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/models.dart';
import '../domain/calc.dart';
import '../domain/vehicle.dart';

/// Pengingat lokal (tanpa server): catat harian, tagihan H-1, utang jatuh tempo.
/// Terjadwal di Android, iOS, dan macOS. Di platform lain tidak melakukan apa-apa.
class Notifier {
  Notifier._();
  static final _p = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'pengingat',
      'Pengingat',
      channelDescription: 'Pengingat mencatat dan tagihan',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
    iOS: DarwinNotificationDetails(),
    macOS: DarwinNotificationDetails(),
  );

  static Future<bool> _init() async {
    if (!supported) return false;
    if (_ready) return true;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(_guessLocation());
    await _p.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
        macOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
    return true;
  }

  static tz.Location _guessLocation() {
    final off = DateTime.now().timeZoneOffset;
    const indo = {7: 'Asia/Jakarta', 8: 'Asia/Makassar', 9: 'Asia/Jayapura'};
    if (off.inMinutes % 60 == 0 && indo.containsKey(off.inHours)) {
      return tz.getLocation(indo[off.inHours]!);
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final l in tz.timeZoneDatabase.locations.values) {
      if (l.timeZone(now).offset == off) return l;
    }
    return tz.UTC;
  }

  /// Minta izin notifikasi. Mengembalikan true bila diizinkan.
  static Future<bool> requestPermission() async {
    if (!await _init()) return false;
    final a = _p
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (a != null) return await a.requestNotificationsPermission() ?? false;
    final i = _p
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (i != null) {
      return await i.requestPermissions(alert: true, sound: true) ?? false;
    }
    final m = _p
        .resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin
        >();
    if (m != null) {
      return await m.requestPermissions(alert: true, sound: true) ?? false;
    }
    return true;
  }

  /// Jadwalkan ulang semua pengingat sesuai pengaturan dan data terbaru.
  static Future<void> reschedule({
    required Settings settings,
    required List<RecurringRule> rules,
    required List<Debt> debts,
    List<Vehicle> vehicles = const [],
    required String Function(int) money,
  }) async {
    if (!await _init()) return;
    await _p.cancelAll();
    final now = tz.TZDateTime.now(tz.local);
    var id = 1;

    if (settings.remindDaily) {
      var at = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day,
        settings.remindHour,
      );
      if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
      await _p.zonedSchedule(
        id: id++,
        title: 'Sudah catat hari ini?',
        body: 'Luangkan 10 detik untuk mencatat pengeluaran hari ini.',
        scheduledDate: at,
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    }

    if (settings.remindBills) {
      final local = DateTime.now();
      for (final u in upcomingBills(rules, local, days: 40)) {
        final day = u.date.subtract(const Duration(days: 1));
        final at = tz.TZDateTime(tz.local, day.year, day.month, day.day, 9);
        if (!at.isAfter(now) || id > 60) continue;
        await _p.zonedSchedule(
          id: id++,
          title:
              'Besok jatuh tempo: ${u.rule.memo.isEmpty ? 'tagihan' : u.rule.memo}',
          body: '${money(u.rule.amount)} akan tercatat otomatis besok.',
          scheduledDate: at,
          notificationDetails: _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
      // Cicilan bertenor: sehari sebelum tanggal bayar.
      for (final d in debts) {
        final due = nextInstallmentDue(d);
        if (due == null) continue;
        final day = due.subtract(const Duration(days: 1));
        final at = tz.TZDateTime(tz.local, day.year, day.month, day.day, 9);
        if (!at.isAfter(now) || id > 60) continue;
        await _p.zonedSchedule(
          id: id++,
          title: 'Besok bayar cicilan ${d.person}',
          body:
              'Cicilan ke-${d.paidCount + 1} dari ${d.tenor}: ${money(d.installment)}.',
          scheduledDate: at,
          notificationDetails: _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
      // Kendaraan: pajak & STNK seminggu sebelumnya.
      for (final v in vehicles) {
        for (final (due, what) in [
          (v.taxDue, 'Pajak tahunan'),
          (v.plateDue, 'STNK 5 tahunan'),
        ]) {
          if (due == null) continue;
          final day = due.subtract(const Duration(days: 7));
          final at = tz.TZDateTime(tz.local, day.year, day.month, day.day, 9);
          if (!at.isAfter(now) || id > 60) continue;
          await _p.zonedSchedule(
            id: id++,
            title: '$what ${v.name} seminggu lagi',
            body: 'Jatuh tempo ${due.day}/${due.month}/${due.year}.',
            scheduledDate: at,
            notificationDetails: _details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          );
        }
        final sd = nextServiceDate(v);
        if (sd != null) {
          final at = tz.TZDateTime(tz.local, sd.year, sd.month, sd.day, 9);
          if (at.isAfter(now) && id <= 60) {
            await _p.zonedSchedule(
              id: id++,
              title: 'Waktunya servis ${v.name}',
              body: 'Sudah ${v.serviceMonths} bulan sejak servis terakhir.',
              scheduledDate: at,
              notificationDetails: _details,
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            );
          }
        }
      }
      for (final d in debts.where((d) => !d.settled && d.due != null)) {
        final day = d.due!.subtract(const Duration(days: 1));
        final at = tz.TZDateTime(tz.local, day.year, day.month, day.day, 9);
        if (!at.isAfter(now) || id > 60) continue;
        await _p.zonedSchedule(
          id: id++,
          title: d.kind == DebtKind.owe
              ? 'Besok bayar utang ke ${d.person}'
              : 'Besok ${d.person} janji melunasi',
          body: 'Sisa ${money(d.remaining)}.',
          scheduledDate: at,
          notificationDetails: _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    }
  }
}
