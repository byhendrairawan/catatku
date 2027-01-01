/// Daftar pengingat lokal yang akan dijadwalkan: catat harian, tagihan H-1,
/// cicilan, utang, kartu kredit, arisan, gaji dicicil, pajak/STNK, servis kendaraan, jatuh
/// tempo investasi, garansi, laporan level akhir bulan, dan batas lapor SPT.
/// Murni (tanpa plugin), supaya sama di semua platform dan mudah diuji.
library;

import '../data/models.dart';
import 'arisan.dart' show ArisanDue;
import 'asset.dart' show warranties;
import 'calc.dart';
import 'credit_card.dart' show CardBill;
import 'invest.dart';
import 'invest_income.dart';
import 'salary.dart' show SalaryDue;
import 'vehicle.dart';
import 'week_save.dart';

/// Satu pengingat. [key] tetap untuk kejadian yang sama, dipakai untuk
/// mencegah pengingat yang sama tampil dua kali.
class PlannedReminder {
  const PlannedReminder({
    required this.key,
    required this.at,
    required this.title,
    required this.body,
    this.daily = false,
    this.payable = false,
    this.snoozable = false,
  });
  final String key;
  final DateTime at;
  final String title, body;

  /// Pengingat mencatat, dengan tombol "Tidak belanja".
  final bool daily;

  /// Diberi tombol "Sudah dibayar" dan "Ingatkan besok".
  final bool payable, snoozable;
}

/// Tombol di notifikasi. Tanda pengenalnya ikut membawa kunci pengingat
/// ("bayar|bill:abc:2026-12-28"), karena Windows hanya mengirim satu teks.
enum NoticeAction {
  paid('bayar', 'Sudah dibayar'),
  snooze('tunda', 'Ingatkan besok'),
  free('libur', 'Tidak belanja');

  const NoticeAction(this.id, this.label);
  final String id, label;

  String tag(String key) => '$id|$key';

  /// Memisahkan tombol dan kunci pengingat dari teks yang diterima.
  static (NoticeAction?, String) read(String text) {
    for (final a in values) {
      if (text.startsWith('${a.id}|')) {
        return (a, text.substring(a.id.length + 1));
      }
    }
    return (null, text);
  }
}

/// Kunci asli dari pengingat yang pernah ditunda
/// ("bill:abc:2026-12-28@2026-12-29" menjadi "bill:abc:2026-12-28").
String baseKey(String key) => key.split('@').first;

/// Hari pengingat itu tampil pertama kali, dibaca dari kuncinya.
DateTime? keyDay(String key) => DateTime.tryParse(baseKey(key).split(':').last);

/// Daftar tunda setelah [key] diminta tampil lagi besok. Yang tanggalnya
/// sudah lewat dibuang, supaya daftarnya tidak menumpuk.
Map<String, DateTime> snooze(
  Map<String, DateTime> old,
  String key,
  DateTime now,
) => {
  for (final e in old.entries)
    if (!e.value.isBefore(dayOf(now))) e.key: e.value,
  baseKey(key): DateTime(now.year, now.month, now.day + 1),
};

/// Kalimat "Besok ..." disesuaikan untuk pengingat yang tampil [later] hari
/// setelah hari aslinya.
String snoozedText(String text, int later) {
  final s = text
      .replaceAll(
        'akan tercatat otomatis besok',
        'tercatat otomatis saat Celengin dibuka',
      )
      .replaceAll(' tinggal seminggu', ' sudah dekat')
      .replaceAll(' habis dua minggu lagi', ' segera habis')
      .replaceAll(' seminggu lagi', ' segera jatuh tempo');
  if (!s.startsWith('Besok ')) return s;
  final rest = s.substring(6);
  if (later <= 1) return 'Hari ini $rest';
  return 'Lewat ${later - 1} hari: '
      '${rest.replaceFirst(RegExp('^jatuh tempo:? '), '')}';
}

/// Isi seluruh jadwal sebagai satu teks, untuk tahu apakah ada yang berubah.
/// [offset]: jam setempat; berpindah zona waktu berarti dijadwal ulang.
String planSignature(List<PlannedReminder> plan, Duration offset) => [
  offset.inMinutes,
  for (final r in plan)
    '${r.key}|${r.payable}|${r.at.toIso8601String()}|${r.daily}|${r.title}|${r.body}',
].join('\n');

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Batas jumlah pengingat sekali jadwal (Android/iOS membatasi jumlahnya).
const maxReminders = 60;

/// Berapa hari ke depan pengingat mencatat dipasang.
const remindDays = 14;

/// Menyusun pengingat setelah [now]. [includePastToday]: ikut sertakan
/// pengingat sekali-jalan yang jamnya sudah lewat tetapi masih hari ini
/// (untuk desktop yang hanya bisa menampilkan saat aplikasi terbuka).
List<PlannedReminder> planReminders({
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
  required String Function(int) money,
  required DateTime now,
  bool includePastToday = false,
  bool recordedToday = false,
  int streak = 0,
  List<Goal> goals = const [],
}) {
  final out = <PlannedReminder>[];
  final daily = <PlannedReminder>[];
  final today = DateTime(now.year, now.month, now.day);
  final snoozed = settings.snoozed;

  /// Mengembalikan true bila pengingatnya masih akan datang.
  bool once(
    String key,
    DateTime day,
    String title,
    String body, {
    int hour = 9,
    bool payable = false,
    bool snoozable = true,
  }) {
    final id = '$key:${_ymd(day)}';
    bool add(DateTime day, String id, String title, String body) {
      final at = DateTime(day.year, day.month, day.day, hour);
      final ok =
          at.isAfter(now) ||
          (includePastToday &&
              !DateTime(day.year, day.month, day.day).isBefore(today));
      if (!ok) return false;
      out.add(
        PlannedReminder(
          key: id,
          at: at,
          title: title,
          body: body,
          payable: payable,
          snoozable: snoozable,
        ),
      );
      return true;
    }

    // Yang ditunda ikut hilang sendiri begitu tagihannya dibayar, karena
    // pemanggilnya tidak menyebutnya lagi.
    if (snoozed[id] case final to?) {
      final later = daysBetween(day, to);
      add(
        to,
        '$id@${_ymd(to)}',
        snoozedText(title, later),
        snoozedText(body, later),
      );
    }
    return add(day, id, title, body);
  }

  if (settings.remindDaily) {
    // Dijadwalkan satu per satu, bukan berulang, supaya hari yang sudah dicatat
    // bisa dilewati. Daftarnya disusun ulang tiap aplikasi dibuka.
    for (var i = recordedToday ? 1 : 0; daily.length < remindDays; i++) {
      final at = DateTime(
        now.year,
        now.month,
        now.day + i,
        settings.remindHour,
      );
      if (!at.isAfter(now)) continue;
      // Hanya malam ini (atau besok bila hari ini sudah) rangkaiannya pasti.
      final sure = i == 0 || (i == 1 && recordedToday);
      daily.add(
        PlannedReminder(
          key: 'daily:${_ymd(at)}',
          at: at,
          title: sure && streak >= 3
              ? 'Rangkaianmu sudah $streak hari'
              : 'Sudah catat hari ini?',
          body: sure && streak >= 3
              ? 'Catat satu saja supaya tidak putus, atau tandai tidak belanja.'
              : 'Luangkan 10 detik untuk mencatat, atau tandai tidak belanja.',
          daily: true,
        ),
      );
    }
  }

  // Nabung 52 minggu: di hari mulainya tiap minggu, bila kotaknya belum terisi.
  if (settings.remindBills) {
    for (final g in goals) {
      final w = WeekPlan.of(g);
      if (w == null || g.done) continue;
      final i = w.nextFrom(today);
      if (i == null) continue;
      once(
        'week:${g.id}',
        w.dayOf(i),
        '${g.name}: minggu ke-${i + 1}',
        'Waktunya menyisihkan ${money(w.amountOf(i))}.',
      );
    }
  }

  // Laporan level belanja: malam di hari terakhir bulan. Levelnya tidak
  // disebut karena belanja malam itu masih bisa mengubahnya.
  for (final d in levelReports) {
    once(
      'level',
      d,
      'Laporan akhir bulan sudah siap',
      'Bulan ini kamu boros atau hemat? Lihat julukanmu di Beranda.',
      hour: 19,
      snoozable: false,
    );
  }

  // SPT tahun pajak [taxYear] yang belum dilaporkan.
  if (taxYear != null) {
    for (final (day, title) in [
      (1, 'Saatnya lapor SPT $taxYear'),
      (24, 'Batas lapor SPT tinggal seminggu'),
    ]) {
      once(
        'spt',
        DateTime(taxYear + 1, 3, day),
        title,
        'Paling lambat 31 Maret. Bahannya sudah ada di Rekap SPT.',
      );
    }
  }

  if (!settings.remindBills) return [...daily, ...out];

  for (final u in upcomingBills(rules, now, days: 40)) {
    once(
      'bill:${u.rule.id}',
      _daysBefore(u.date, 1),
      'Besok jatuh tempo: ${u.rule.memo.isEmpty ? 'tagihan' : u.rule.memo}',
      u.rule.ask
          ? 'Sekitar ${money(u.rule.amount)}. Ketuk untuk mengisi jumlahnya setelah dibayar.'
          : '${money(u.rule.amount)} akan tercatat otomatis besok.',
      payable: true,
    );
  }
  // Cicilan bertenor: sehari sebelum tanggal bayar. Yang sudah lewat dan belum
  // dicatat tidak boleh menghentikan pengingat cicilan berikutnya.
  for (final d in debts) {
    for (final x in installmentsLeft(d)) {
      if (once(
        'inst:${d.id}',
        _daysBefore(x.date, 1),
        d.kind == DebtKind.owe
            ? 'Besok bayar cicilan ${d.person}'
            : 'Besok ${d.person} bayar cicilan',
        'Cicilan ke-${x.n} dari ${d.tenor}: ${money(x.pay)}.',
        payable: d.kind == DebtKind.owe,
      )) {
        break;
      }
    }
  }
  // Kartu kredit dan paylater: terlambat sehari saja kena denda.
  for (final c in cards) {
    once(
      'card:${c.account.id}',
      _daysBefore(c.due, 1),
      'Besok jatuh tempo ${c.account.name}',
      'Tagihan ${money(c.amount)}. Lewat tempo kena denda dan bunga.',
      payable: true,
    );
  }
  for (final a in arisans) {
    once(
      'arisan:${a.arisan.id}',
      _daysBefore(a.date, 1),
      'Besok arisan ${a.arisan.name}',
      'Iuran putaran ke-${a.round + 1}: ${money(a.arisan.amount)}.',
    );
  }
  // Gaji dicicil: pada harinya, untuk mengecek uangnya sudah masuk.
  for (final s in salaries) {
    once(
      'gaji:${s.salary.id}',
      s.date,
      'Cicilan gaji ke-${s.step.n} sudah masuk?',
      '${s.salary.name}: ${money(s.step.left)}. Ketuk untuk mencatatnya.',
    );
  }
  // Kendaraan: pajak & STNK seminggu sebelumnya, servis pada harinya.
  for (final v in vehicles) {
    for (final (due, what, k) in [
      (v.taxDue, 'Pajak tahunan', 'tax'),
      (v.plateDue, 'STNK 5 tahunan', 'plate'),
    ]) {
      if (due == null) continue;
      once(
        '$k:${v.id}',
        _daysBefore(due, 7),
        '$what ${v.name} seminggu lagi',
        'Jatuh tempo ${due.day}/${due.month}/${due.year}.',
      );
    }
    final sd = nextServiceDate(v);
    if (sd != null) {
      once(
        'service:${v.id}',
        sd,
        'Waktunya servis ${v.name}',
        'Sudah ${v.serviceMonths} bulan sejak servis terakhir.',
      );
    }
  }
  // Deposito dan obligasi: sehari sebelum jatuh tempo, selama masih dimiliki.
  for (final i in investments) {
    final due = dueOf(i, now);
    if (due == null || !investStat(i, now).held) continue;
    once(
      'invest:${i.id}',
      DateTime(due.year, due.month, due.day - 1),
      'Besok jatuh tempo: ${i.name}',
      i.rollMonths > 0
          ? 'Diperpanjang otomatis. Cairkan sebelum itu bila uangnya mau dipakai.'
          : 'Cek pencairannya, lalu catat hasilnya di Investasi.',
    );
  }
  // Bunga, kupon, dan nabung rutin. Yang terlewat sudah tampil di Investasi.
  for (final e in investEvents(
    investments,
    now,
    DateTime(now.year, now.month, now.day + 40),
  )) {
    switch (e.kind) {
      case InvestEventKind.coupon:
        once(
          'kupon:${e.asset.id}',
          e.on,
          'Bunga ${e.asset.name} hari ini',
          'Perkiraan ${money(e.amount)} setelah pajak. Cocokkan, lalu catat.',
        );
      case InvestEventKind.plan
          when nextPlan(e.asset, now)?.late != true || e.on.isAfter(today):
        once(
          'nabung:${e.asset.id}',
          e.on,
          'Waktunya nabung ${e.asset.name}',
          'Rencanamu ${money(e.amount)} bulan ini.',
        );
      default:
    }
  }
  for (final a in warranties(assets, now)) {
    once(
      'warranty:${a.id}',
      _daysBefore(a.warranty!, 14),
      'Garansi ${a.name} habis dua minggu lagi',
      'Kalau ada yang rusak, klaim sebelum ${a.warranty!.day}/${a.warranty!.month}/${a.warranty!.year}.',
    );
  }
  // Utang bercicilan sudah diingatkan per cicilan di atas.
  for (final d in debts.where(
    (d) => !d.settled && d.due != null && !d.isInstallment,
  )) {
    once(
      'debt:${d.id}',
      _daysBefore(d.due!, 1),
      d.kind == DebtKind.owe
          ? 'Besok bayar utang ke ${d.person}'
          : 'Besok ${d.person} janji melunasi',
      'Sisa ${money(d.remaining)}.',
      payable: d.kind == DebtKind.owe,
    );
  }
  // Yang paling dekat didahulukan, supaya tagihan harian atau mingguan tidak
  // menggeser cicilan, utang, dan pajak saat jumlahnya melewati batas.
  out.sort((a, b) => a.at.compareTo(b.at));
  return [...daily, ...out.take(maxReminders - daily.length)];
}

/// [d] mundur [n] hari kalender, jamnya tetap. Mengurangi 24 jam bisa
/// meleset sehari di zona waktu yang memakai jam musim panas.
DateTime _daysBefore(DateTime d, int n) => d.isUtc
    ? d.subtract(Duration(days: n))
    : DateTime(d.year, d.month, d.day - n, d.hour, d.minute, d.second);

/// Jam pengingat mencatat yang pas: satu jam setelah kebiasaan mencatat
/// terakhir tiap hari, dari [saved] (waktu catatan disimpan, zona waktu
/// setempat) 30 hari terakhir. Null bila kebiasaannya belum terlihat.
int? smartRemindHour(Iterable<DateTime> saved, DateTime now) {
  final since = now.subtract(const Duration(days: 30));
  final last = <String, DateTime>{};
  for (final t in saved) {
    if (t.isBefore(since) || t.isAfter(now)) continue;
    final k = _ymd(t);
    final was = last[k];
    if (was == null || t.isAfter(was)) last[k] = t;
  }
  if (last.length < 7) return null;
  final hours = [for (final t in last.values) t.hour]..sort();
  // Nilai tengah: satu malam yang larut tidak menggeser kebiasaannya.
  final usual = hours[hours.length ~/ 2];
  return (usual + 1).clamp(12, 22);
}
