import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../domain/reminders.dart' show smartRemindHour;
import '../domain/arisan.dart';
import '../domain/salary.dart' show salaryDue;
import '../domain/budget_alert.dart';
import '../domain/calc.dart';
import '../domain/credit_card.dart' show cardBills;
import '../domain/game.dart' show recordStreak, streakAlive;
import '../domain/month.dart';
import '../domain/spend_watch.dart' show watchAlerts;
import '../domain/spend_level.dart';
import '../domain/tax_recap.dart' show taxFiled;
import 'attach.dart';
import 'backup.dart';
import 'files.dart';
import 'gdrive.dart';
import 'home_widget.dart';
import 'notify.dart';
import 'rates.dart';
import 'sync.dart';
import '../domain/errors.dart';

/// Layanan latar: cadangan otomatis harian dan penjadwalan ulang pengingat.
Future<void> startServices(Repository r) async {
  // Menunggu layar pertama tampil dulu: menyalin ribuan catatan bersamaan
  // dengan pembukaan membuat aplikasi terasa berat sekali sehari.
  Timer(const Duration(seconds: 4), () => runAutoBackup(r));
  unawaited(_remind(r));
  unawaited(refreshHomeWidget(r));
  unawaited(refreshGoalWidget(r));
  Timer? t, w;
  r.addListener(() {
    t?.cancel();
    t = Timer(const Duration(seconds: 4), () => _remind(r));
    w?.cancel();
    w = Timer(const Duration(seconds: 1), () {
      refreshHomeWidget(r);
      refreshGoalWidget(r);
    });
  });
  // Aplikasi sering dibiarkan terbuka/di latar berhari-hari: saat tanggal
  // berganti, buat tagihan/gaji berulang yang jatuh tempo dan segarkan widget
  // (sebelumnya hanya terjadi saat aplikasi baru dibuka).
  var day = ymd(DateTime.now());
  Future<void> newDay() async {
    final d = ymd(DateTime.now());
    if (d == day) {
      // Cadangan hari ini gagal (mis. tanpa internet saat dibuka pagi tadi).
      if (_retryAt?.isBefore(DateTime.now()) ?? false) await runAutoBackup(r);
      return;
    }
    day = d;
    // Layar pindah ke tanggal hari ini walau tidak ada tagihan baru.
    r.notifyRemote();
    unawaited(refreshHomeWidget(r));
    unawaited(refreshGoalWidget(r));
    unawaited(runAutoBackup(r));
    await catchUpRecurring(r);
    await RateService.instance.updateFollowed(r);
  }

  Timer.periodic(const Duration(minutes: 5), (_) => newDay());
  AppLifecycleListener(onResume: newDay);
}

/// Membuat tagihan/gaji berulang yang jatuh tempo. Bila sinkron aktif, tarik
/// dulu perubahan terbaru (paling lama 20 detik), supaya aturan yang sudah
/// diubah atau dihapus di perangkat lain tidak membuat catatan lama.
Future<void> catchUpRecurring(Repository r) async {
  final sync = SyncService.instance;
  if (sync != null && r.settings.extra['vault_key'] != null) {
    try {
      final pulled = sync.state == SyncState.syncing
          ? sync.settled
          : sync.syncNow();
      await pulled.timeout(const Duration(seconds: 20));
    } on TimeoutException {
      // Jaringan lambat: catat saja, id-nya tetap sehingga tidak dobel.
    }
  }
  r.runRecurring();
}

/// Anggaran diperiksa setelah jadwal terpasang: memasang jadwal menghapus
/// notifikasi yang sedang tampil.
Future<void> _remind(Repository r) async {
  await rescheduleReminders(r);
  await notifyBudgets(r);
  await notifyWatch(r);
}

typedef ShowNotice = Future<void> Function(
  String key,
  String title,
  String body,
);

/// Memberi tahu anggaran yang baru lewat 80% atau habis, sekali per periode.
Future<void> notifyBudgets(
  Repository r, {
  ShowNotice show = Notifier.showNow,
}) async {
  if (!r.settings.remindBudget) return;
  await _notifyNew(
    r,
    budgetAlerts(r, DateTime.now(), Money(r.settings).plain),
    'budget_shown',
    show,
  );
}

/// Memberi tahu jenis belanja yang baru terlalu tinggi, sekali per bulan.
Future<void> notifyWatch(
  Repository r, {
  ShowNotice show = Notifier.showNow,
}) async {
  if (!r.settings.remindWatch) return;
  await _notifyNew(
    r,
    watchAlerts(r, DateTime.now(), Money(r.settings).plain),
    'watch_shown',
    show,
  );
}

Future<void> _notifyNew(
  Repository r,
  List<BudgetAlert> alerts,
  String store,
  ShowNotice show,
) async {
  final (fresh, seen) = newBudgetAlerts(alerts, r.settings.extra[store]);
  if (seen == null) return;
  // Diingat lebih dulu: menyimpan memicu pemeriksaan berikutnya.
  r.settings.extra[store] = seen;
  await r.saveSettings();
  for (final a in fresh) {
    try {
      await show(a.key, a.title, a.body);
    } catch (e) {
      debugPrint('Notifikasi belanja gagal: $e');
    }
  }
}

/// Isi widget layar utama: sisa bulan ini dan belanja hari ini.
Future<void> refreshHomeWidget(Repository r) async {
  if (!homeWidgetSupported) return;
  final s = r.settings;
  final now = DateTime.now();
  final ins = currentMonthInsight(r, now);
  final spent = sumKind(shownBetween(r, now, now), TxKind.expense);
  final m = Money(s);
  final hide = s.hideAmounts || s.pin.isNotEmpty;
  final streak = r.memo(
    'streak:${ymd(now)}',
    () => recordStreak(r.allTxns, now, free: r.freeDays),
  );
  await updateHomeWidget(
    streak: streak.current > 1 ? '🔥 ${streak.current} hari' : '',
    streakUntil: ymd(streakAlive(streak, now)),
    label: 'Sisa bulan ini',
    amount: hide ? '••••••' : m.plain(ins.net),
    today: hide
        ? 'Ketuk + untuk catat cepat'
        : spent == 0
        ? 'Belum ada belanja hari ini'
        : 'Belanja hari ini ${m.plain(spent)}',
    day: hide ? '' : ymd(now),
    until: hide
        ? ''
        : ymd(
            periodRange(
              PeriodType.month,
              0,
              now,
              monthStart: s.monthStart,
              weekStart: s.weekStart,
            ).end,
          ),
  );
}

/// Isi widget target dan anggaran: target yang belum tercapai dengan
/// kemajuan terbesar, dan anggaran yang sisanya paling sedikit.
Future<void> refreshGoalWidget(Repository r) async {
  if (!homeWidgetSupported) return;
  final s = r.settings;
  final m = Money(s);
  final hide = s.hideAmounts || s.pin.isNotEmpty;
  final now = DateTime.now();
  final open = [
    for (final g in r.goals)
      if (!g.deleted && !g.done && g.target > 0) g,
  ]..sort((a, b) => (b.saved / b.target).compareTo(a.saved / a.target));
  final g = open.firstOrNull;
  String budget = '';
  int? least;
  for (final b in r.budgets) {
    final u = r.usageOf(b, now);
    if (!u.range.contains(now)) continue;
    final left = u.cap(b.limit) - u.spent;
    if (least == null || left < least) {
      least = left;
      budget = hide
          ? 'Anggaran ${b.name}'
          : left < 0
          ? 'Anggaran ${b.name} lewat ${m.plain(-left)}'
          : 'Sisa anggaran ${b.name} ${m.plain(left)}';
    }
  }
  final pct = g == null ? 0 : (g.saved * 100 / g.target).floor().clamp(0, 100);
  await updateGoalWidget(
    label: g == null ? 'Target' : 'Target ${g.name}',
    goal: g == null
        ? ''
        : hide
        ? '$pct% tercapai'
        : '${m.plain(g.saved)} dari ${m.plain(g.target)} · $pct%',
    percent: pct,
    budget: budget,
  );
}

/// Tahun pajak yang batas lapornya berikutnya, null bila sudah dilaporkan.
int? _openTaxYear(Repository r, DateTime now) {
  final y = now.month <= 3 ? now.year - 1 : now.year;
  return r.taxYear(y).done.contains(taxFiled) ? null : y;
}

Future<void> rescheduleReminders(Repository r) async {
  try {
    if (r.settings.remindAuto) {
      final h = smartRemindHour([
        for (final t in r.allTxns.take(400))
          if (!t.deleted) t.updatedAt.toLocal(),
      ], DateTime.now());
      if (h != null && h != r.settings.remindHour) {
        r.settings.remindHour = h;
        await r.saveSettings();
      }
    }
    final m = Money(r.settings);
    // Linux: catatan pengingat yang sudah tampil hari ini (tidak disinkron).
    final today = ymd(DateTime.now());
    final log = r.settings.extra['notif_shown'];
    final shown = log is Map && log['d'] == today
        ? {...(log['k'] as List? ?? const []).cast<String>()}
        : <String>{};
    final streak = r.memo(
      'streak:$today',
      () => recordStreak(r.allTxns, DateTime.now(), free: r.freeDays),
    );
    await Notifier.reschedule(
      settings: r.settings,
      rules: r.recurring,
      debts: r.debts,
      vehicles: r.vehicles,
      investments: r.investments,
      cards: r.memo(
        'cardBills:$today',
        () => cardBills(r.accounts, r.allTxns, DateTime.now()),
      ),
      arisans: arisanUnpaid(
        r,
        DateTime.now(),
        DateTime.now().add(const Duration(days: 40)),
      ).toList(),
      salaries: salaryDue(r, DateTime.now().add(const Duration(days: 40))),
      // Tanpa catatan yang bisa dinilai, laporannya kosong: jangan ditawarkan.
      levelReports:
          r.settings.remindLevel &&
              r
                      .memo(
                        'level:0:$today',
                        () => spendReport(r, 0, DateTime.now()),
                      )
                      .level !=
                  null
          ? spendReportDays(DateTime.now(), monthStart: r.settings.monthStart)
          : const [],
      assets: r.assets,
      taxYear: r.settings.remindTax ? _openTaxYear(r, DateTime.now()) : null,
      recordedToday: streak.today,
      streak: streak.current,
      goals: r.goals,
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

/// Kapan cadangan yang gagal dicoba lagi. Null bila tidak ada yang gagal.
DateTime? _retryAt;

Future<void> runAutoBackup(Repository r, {bool force = false}) async {
  _retryAt = null;
  final s = r.settings;
  final today = ymd(DateTime.now());
  // Tanpa catatan sendiri (baru dipasang, baru dihapus, atau "Mulai baru"
  // setelah kunci hilang) jangan mencadangkan: data bawaan akan menimpa
  // cadangan hari ini dan lama-lama menggeser semua cadangan yang berisi.
  if (s.autoBackup && r.worthBackup && (force || s.lastBackup != today)) {
    try {
      final path = await autoBackup(await exportBytes(r));
      if (path != null) {
        s.lastBackup = today;
        s.extra.remove('backup_error');
        await r.saveSettings();
      }
    } catch (e) {
      debugPrint('Cadangan otomatis gagal: $e');
      s.extra['backup_error'] = friendlyError(e);
      _retryLater();
      await r.saveSettings();
    }
  }
  await runDriveBackup(r);
}

void _retryLater() =>
    _retryAt = DateTime.now().add(const Duration(minutes: 30));

/// Cadangan harian ke Google Drive (bila terhubung). Tidak pernah melempar
/// galat: kegagalan dicatat di Settings agar tampil di Pengaturan.
Future<DriveFile?> runDriveBackup(
  Repository r, {
  bool force = false,
  DriveClient? client,
}) async {
  final s = r.settings;
  if (!s.driveConnected || !s.driveConfigured) return null;
  if (!force &&
      (_driveRun != null ||
          !s.driveAuto ||
          !r.worthBackup ||
          s.driveLast == ymd(DateTime.now()))) {
    return null;
  }
  // Diminta langsung saat cadangan harian masih berjalan: tunggu selesai, supaya
  // tidak ada dua folder atau dua unggahan bersamaan.
  while (_driveRun != null) {
    await _driveRun;
  }
  final done = Completer<void>();
  _driveRun = done.future;
  try {
    final drive = client ?? DriveClient(s);
    final f = await drive.uploadBytes(await exportBytes(r));
    s.extra['gd_last'] = ymd(DateTime.now());
    s.extra.remove('gd_error');
    if (s.backupPhotos) {
      try {
        await uploadPhotos(r, drive);
      } catch (e) {
        // Catatannya sudah aman; fotonya dilanjutkan pada cadangan berikutnya.
        final why = e is DriveException ? e.message : friendlyError(e);
        s.extra['gd_error'] =
            'Catatan tersimpan, tetapi foto struk belum. $why';
        debugPrint('Foto ke Drive gagal: $e');
      }
    }
    await r.saveSettings();
    return f;
  } catch (e) {
    s.extra['gd_error'] = e is DriveException ? e.message : friendlyError(e);
    // Izin yang dicabut tidak pulih sendiri; selain itu dicoba lagi nanti.
    if (e is! DriveException || !e.authLost) _retryLater();
    await r.saveSettings();
    debugPrint('Cadangan Drive gagal: $e');
    return null;
  } finally {
    _driveRun = null;
    done.complete();
  }
}

Future<void>? _driveRun;

/// Mengunggah foto struk yang belum ada di Drive. Nama berkas foto unik dan
/// isinya tidak pernah berubah, jadi yang sudah ada tidak dikirim ulang.
Future<int> uploadPhotos(Repository r, DriveClient drive) async {
  final mine = photoNames(r);
  if (mine.isEmpty) return 0;
  final there = await drive.photos();
  var n = 0;
  await pooled(mine.where((x) => !there.containsKey(x)), 3, (name) async {
    final b = await readReceipt(name);
    if (b == null) return;
    await drive.uploadPhoto(name, b);
    n++;
  });
  return n;
}

/// Menghapus foto struk milik catatan yang sudah dihapus permanen, di perangkat
/// ini maupun dari perangkat lain. Foto yang gagal dihapus dicoba lagi nanti.
Future<void> cleanPurgedReceipts(Repository r) async {
  final all = r.allOf(tTxns).cast<Txn>();
  final gone = [
    for (final t in all)
      if (t.purged && t.attachment != null) t,
  ];
  if (gone.isEmpty) return;
  final used = {
    for (final t in all)
      if (!t.purged && t.attachment != null) ?receiptName(t.attachment!),
  };
  final done = <Txn>[];
  for (final t in gone) {
    try {
      if (!used.contains(receiptName(t.attachment!))) {
        await deleteReceipt(t.attachment!);
      }
      done.add(t);
    } catch (e) {
      debugPrint('Foto struk belum terhapus: $e');
    }
  }
  await r.dropAttachments(done);
}

/// Pengunduh foto struk dari Drive untuk pemulihan. Daftarnya dibaca sekali,
/// saat foto pertama diminta.
Future<List<int>?> Function(String) photoFetcher(DriveClient drive) {
  Future<Map<String, String>>? list;
  return (name) async {
    final id = (await (list ??= drive.photos()))[name];
    return id == null ? null : drive.downloadPhoto(id);
  };
}
