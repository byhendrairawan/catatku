import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/models.dart';
import '../domain/arisan.dart' show ArisanDue;
import '../domain/credit_card.dart' show CardBill;
import '../domain/reminders.dart';
import '../domain/salary.dart' show SalaryDue;

/// Pengingat lokal (tanpa server): catat harian, tagihan H-1, utang jatuh tempo.
/// - Android, iOS, macOS, Windows: dijadwalkan di sistem, muncul walau
///   aplikasi tertutup.
/// - Linux: sistem tidak punya jadwal notifikasi, jadi pengingat muncul saat
///   aplikasi terbuka (termasuk yang jamnya terlewat hari ini).
/// - Web: tidak ada.
class Notifier {
  Notifier._();
  static final _p = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);

  static bool get _linux => defaultTargetPlatform == TargetPlatform.linux;

  /// Linux: pengingat hanya muncul selama aplikasi terbuka.
  static bool get whileOpenOnly => !kIsWeb && _linux;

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
    linux: LinuxNotificationDetails(),
    windows: WindowsNotificationDetails(),
  );

  static List<NoticeAction> _actionsOf(PlannedReminder r) => [
    if (r.payable) NoticeAction.paid,
    if (r.snoozable) NoticeAction.snooze,
    if (r.daily) NoticeAction.free,
  ];

  /// Tampilan pengingat [r] berikut tombolnya. Semua tombol membuka aplikasi,
  /// supaya kunci aplikasi tetap berlaku sebelum ada yang dicatat.
  @visibleForTesting
  static NotificationDetails detailsOf(PlannedReminder r) {
    final actions = _actionsOf(r);
    if (actions.isEmpty) return _details;
    final darwin = DarwinNotificationDetails(
      categoryIdentifier: r.daily
          ? _dailyCategory
          : r.payable
          ? _payCategory
          : _plainCategory,
    );
    return NotificationDetails(
      android: AndroidNotificationDetails(
        'pengingat',
        'Pengingat',
        channelDescription: 'Pengingat mencatat dan tagihan',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        actions: [
          for (final a in actions)
            AndroidNotificationAction(a.id, a.label, showsUserInterface: true),
        ],
      ),
      iOS: darwin,
      macOS: darwin,
      linux: LinuxNotificationDetails(
        actions: [
          for (final a in actions)
            LinuxNotificationAction(key: a.id, label: a.label),
        ],
      ),
      windows: WindowsNotificationDetails(
        actions: [
          for (final a in actions)
            WindowsAction(content: a.label, arguments: a.tag(r.key)),
        ],
      ),
    );
  }

  static const _payCategory = 'tagihan',
      _plainCategory = 'pengingat',
      _dailyCategory = 'harian';

  /// Di iOS dan macOS tombolnya didaftarkan sekali per jenis notifikasi.
  static final _categories = [
    for (final (id, actions) in [
      (_payCategory, const [NoticeAction.paid, NoticeAction.snooze]),
      (_plainCategory, const [NoticeAction.snooze]),
      (_dailyCategory, const [NoticeAction.free]),
    ])
      DarwinNotificationCategory(
        id,
        actions: [
          for (final a in actions)
            DarwinNotificationAction.plain(
              a.id,
              a.label,
              options: {DarwinNotificationActionOption.foreground},
            ),
        ],
      ),
  ];

  /// Kunci pengingat, dengan tanda tombolnya bila yang ditekan tombol.
  @visibleForTesting
  static String? tagOf(NotificationResponse? x) {
    final key = x?.payload;
    if (x == null || key == null) return null;
    final a = NoticeAction.values.where((a) => a.id == x.actionId).firstOrNull;
    // Di Windows isinya sudah lengkap: tombol dan kuncinya.
    return a == null ? key : a.tag(key);
  }

  static void Function(String key)? _onOpen;
  static String? _tapped;

  /// [fn] dipanggil dengan kunci pengingat yang diketuk (lihat
  /// [PlannedReminder.key] dan [NoticeAction.tag]), termasuk bila ketukannya yang membuka aplikasi.
  static void onOpen(void Function(String key) fn) {
    _onOpen = fn;
    final key = _tapped;
    _tapped = null;
    if (key != null) fn(key);
  }

  static void _tap(String? key) {
    if (key == null || key.isEmpty) return;
    final fn = _onOpen;
    fn == null ? _tapped = key : fn(key);
  }

  /// Menampilkan satu notifikasi sekarang juga. Tidak melakukan apa-apa bila
  /// perangkatnya tidak mendukung atau izinnya belum diberikan.
  static Future<void> showNow(String key, String title, String body) async {
    if (!await _init()) return;
    await _p.show(
      id: key.hashCode & 0x7fffffff,
      title: title,
      body: body,
      notificationDetails: _details,
      payload: key,
    );
  }

  static Future<bool> _init() async {
    if (!supported) return false;
    if (_ready) return true;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(_guessLocation());
    await _p.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: _categories,
        ),
        macOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: _categories,
        ),
        linux: const LinuxInitializationSettings(
          defaultActionName: 'Buka Celengin',
        ),
        windows: const WindowsInitializationSettings(
          appName: 'Celengin',
          appUserModelId: 'HendraIrawan.Catatku',
          // Tetap: identitas pemanggil notifikasi aplikasi ini di Windows.
          guid: '6f1d3c3e-8a43-4b0e-9f0b-2c7d5a1e4b21',
        ),
      ),
      onDidReceiveNotificationResponse: (x) => _tap(tagOf(x)),
    );
    _ready = true;
    // Linux tidak bisa membuka aplikasi yang tertutup lewat notifikasi.
    if (!_linux) {
      try {
        final from = await _p.getNotificationAppLaunchDetails();
        if (from?.didNotificationLaunchApp ?? false) {
          _tap(tagOf(from!.notificationResponse));
        }
      } catch (e) {
        debugPrint('Asal pembukaan aplikasi tidak terbaca: $e');
      }
    }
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
    // Jadwal yang dipasang sebelum diizinkan bisa ditolak sistem.
    _sign = null;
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

  static Timer? _timer;

  /// Jadwal terakhir yang berhasil dipasang di sistem, dan jam setempatnya.
  static String? _sign;
  static Duration? _offset;

  /// Jadwalkan ulang semua pengingat sesuai pengaturan dan data terbaru.
  /// [shown] dan [onShown] (Linux): kunci pengingat yang sudah tampil, supaya
  /// tidak muncul dua kali saat aplikasi dibuka ulang.
  static Future<void> _queue = Future.value();
  static int _turn = 0;

  /// Dijalankan bergiliran: dua penjadwalan yang berbarengan saling menghapus
  /// atau menggandakan pengingat. Yang sudah basi dilewati.
  static Future<void> reschedule({
    required Settings settings,
    required List<RecurringRule> rules,
    required List<Debt> debts,
    List<Vehicle> vehicles = const [],
    List<Investment> investments = const [],
    List<CardBill> cards = const [],
    List<ArisanDue> arisans = const [],
    List<SalaryDue> salaries = const [],
    List<DateTime> levelReports = const [],
    List<OwnedAsset> assets = const [],
    int? taxYear,
    bool recordedToday = false,
    int streak = 0,
    List<Goal> goals = const [],
    required String Function(int) money,
    Set<String> shown = const {},
    Future<void> Function(String key)? onShown,
  }) {
    final turn = ++_turn;
    final run = _queue.then((_) async {
      if (turn != _turn) return;
      await _reschedule(
        turn,
        settings: settings,
        rules: rules,
        debts: debts,
        vehicles: vehicles,
        investments: investments,
        cards: cards,
        arisans: arisans,
        salaries: salaries,
        levelReports: levelReports,
        assets: assets,
        taxYear: taxYear,
        recordedToday: recordedToday,
        streak: streak,
        goals: goals,
        money: money,
        shown: shown,
        onShown: onShown,
      );
    });
    _queue = run.catchError((_) {});
    return run;
  }

  static Future<void> _reschedule(
    int turn, {
    required Settings settings,
    required List<RecurringRule> rules,
    required List<Debt> debts,
    required List<Vehicle> vehicles,
    required List<Investment> investments,
    required List<CardBill> cards,
    required List<ArisanDue> arisans,
    required List<SalaryDue> salaries,
    required List<DateTime> levelReports,
    required List<OwnedAsset> assets,
    required int? taxYear,
    required bool recordedToday,
    required int streak,
    required List<Goal> goals,
    required String Function(int) money,
    required Set<String> shown,
    Future<void> Function(String key)? onShown,
  }) async {
    if (!await _init()) return;
    List<PlannedReminder> plan({bool pastToday = false}) => planReminders(
      settings: settings,
      rules: rules,
      debts: debts,
      vehicles: vehicles,
      investments: investments,
      cards: cards,
      arisans: arisans,
      salaries: salaries,
      levelReports: levelReports,
      assets: assets,
      taxYear: taxYear,
      recordedToday: recordedToday,
      streak: streak,
      goals: goals,
      money: money,
      now: DateTime.now(),
      includePastToday: pastToday,
    );

    if (_linux) {
      _timer?.cancel();
      final done = {...shown};
      Future<void> show(PlannedReminder r) async {
        if (!done.add(r.key)) return;
        await _p.show(
          id: r.key.hashCode & 0x7fffffff,
          title: r.title,
          body: r.body,
          notificationDetails: detailsOf(r),
          payload: r.key,
        );
        await onShown?.call(r.key);
      }

      // Yang jamnya sudah lewat hari ini (aplikasi baru dibuka).
      final now = DateTime.now();
      for (final r in plan(pastToday: true)) {
        if (!r.daily && !r.at.isAfter(now)) await show(r);
      }
      // Satu pewaktu untuk pengingat berikutnya; setelah tampil, susun ulang.
      void arm() {
        if (turn != _turn) return;
        final next = plan()..sort((a, b) => a.at.compareTo(b.at));
        if (next.isEmpty) return;
        final wait = next.first.at.difference(DateTime.now());
        // Paling lama 6 jam sekali dicek ulang (jam komputer bisa berubah,
        // laptop bisa tidur).
        final cap = wait > const Duration(hours: 6)
            ? const Duration(hours: 6)
            : wait;
        _timer = Timer(cap < Duration.zero ? Duration.zero : cap, () async {
          final t = DateTime.now();
          for (final r in next) {
            if (r.at.isAfter(t.add(const Duration(seconds: 5)))) continue;
            // Laptop tertidur lewat jam pengingat harian: lewati saja.
            if (r.daily && t.difference(r.at) > const Duration(hours: 2)) {
              continue;
            }
            await show(r);
          }
          arm();
        });
      }

      arm();
      return;
    }

    // Hampir semua perubahan data tidak menyentuh pengingat. Menghapus dan
    // menulis ulang puluhan jadwal ke sistem setiap kali membuat HP bekerja
    // sia-sia, jadi dilewati bila isinya sama.
    final list = plan();
    final offset = DateTime.now().timeZoneOffset;
    final sign = planSignature(list, offset);
    if (sign == _sign) return;
    _sign = null;
    if (offset != _offset) tz.setLocalLocation(_guessLocation());
    _offset = offset;
    await _p.cancelAll();
    var id = 1;
    for (final r in list) {
      final at = tz.TZDateTime.from(r.at, tz.local);
      // Waktunya bisa lewat selagi daftar ini ditulis. Jadwal di masa lalu
      // ditolak sistem dan menggagalkan semua pengingat sesudahnya.
      if (!at.isAfter(tz.TZDateTime.now(tz.local))) continue;
      await _p.zonedSchedule(
        id: id++,
        title: r.title,
        body: r.body,
        scheduledDate: at,
        notificationDetails: detailsOf(r),
        payload: r.key,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
    _sign = sign;
  }
}
