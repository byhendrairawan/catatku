/// Daftar pengingat lokal yang akan dijadwalkan: catat harian, tagihan H-1,
/// cicilan, utang, kartu kredit, arisan, pajak/STNK, servis kendaraan, jatuh
/// tempo investasi, garansi, laporan level akhir bulan, dan batas lapor SPT.
/// Murni (tanpa plugin), supaya sama di semua platform dan mudah diuji.
library;

import '../data/models.dart';
import 'arisan.dart' show ArisanDue;
import 'asset.dart' show warranties;
import 'calc.dart';
import 'extras.dart' show CardBill;
import 'invest.dart';
import 'vehicle.dart';

/// Satu pengingat. [key] tetap untuk kejadian yang sama, dipakai untuk
/// mencegah pengingat yang sama tampil dua kali.
class PlannedReminder {
  const PlannedReminder({
    required this.key,
    required this.at,
    required this.title,
    required this.body,
    this.daily = false,
  });
  final String key;
  final DateTime at;
  final String title, body;

  /// Pengingat harian (berulang tiap hari pada jam yang sama).
  final bool daily;
}

/// Isi seluruh jadwal sebagai satu teks, untuk tahu apakah ada yang berubah.
/// [offset]: jam setempat; berpindah zona waktu berarti dijadwal ulang.
String planSignature(List<PlannedReminder> plan, Duration offset) => [
  offset.inMinutes,
  for (final r in plan)
    '${r.key}|${r.at.toIso8601String()}|${r.daily}|${r.title}|${r.body}',
].join('\n');

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Batas jumlah pengingat sekali jadwal (Android/iOS membatasi jumlahnya).
const maxReminders = 60;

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
  List<DateTime> levelReports = const [],
  List<OwnedAsset> assets = const [],
  int? taxYear,
  required String Function(int) money,
  required DateTime now,
  bool includePastToday = false,
}) {
  final out = <PlannedReminder>[];
  final daily = <PlannedReminder>[];
  final today = DateTime(now.year, now.month, now.day);

  /// Mengembalikan true bila pengingatnya masih akan datang.
  bool once(
    String key,
    DateTime day,
    String title,
    String body, {
    int hour = 9,
  }) {
    final at = DateTime(day.year, day.month, day.day, hour);
    final ok =
        at.isAfter(now) ||
        (includePastToday &&
            !DateTime(day.year, day.month, day.day).isBefore(today));
    if (!ok) return false;
    out.add(
      PlannedReminder(
        key: '$key:${_ymd(day)}',
        at: at,
        title: title,
        body: body,
      ),
    );
    return true;
  }

  if (settings.remindDaily) {
    var at = DateTime(now.year, now.month, now.day, settings.remindHour);
    if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
    daily.add(
      PlannedReminder(
        key: 'daily:${_ymd(at)}',
        at: at,
        title: 'Sudah catat hari ini?',
        body: 'Luangkan 10 detik untuk mencatat pengeluaran hari ini.',
        daily: true,
      ),
    );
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
      u.date.subtract(const Duration(days: 1)),
      'Besok jatuh tempo: ${u.rule.memo.isEmpty ? 'tagihan' : u.rule.memo}',
      u.rule.ask
          ? 'Sekitar ${money(u.rule.amount)}. Ketuk untuk mengisi jumlahnya setelah dibayar.'
          : '${money(u.rule.amount)} akan tercatat otomatis besok.',
    );
  }
  // Cicilan bertenor: sehari sebelum tanggal bayar. Yang sudah lewat dan belum
  // dicatat tidak boleh menghentikan pengingat cicilan berikutnya.
  for (final d in debts) {
    for (final x in installmentsLeft(d)) {
      if (once(
        'inst:${d.id}',
        x.date.subtract(const Duration(days: 1)),
        d.kind == DebtKind.owe
            ? 'Besok bayar cicilan ${d.person}'
            : 'Besok ${d.person} bayar cicilan',
        'Cicilan ke-${x.n} dari ${d.tenor}: ${money(x.pay)}.',
      )) {
        break;
      }
    }
  }
  // Kartu kredit dan paylater: terlambat sehari saja kena denda.
  for (final c in cards) {
    once(
      'card:${c.account.id}',
      c.due.subtract(const Duration(days: 1)),
      'Besok jatuh tempo ${c.account.name}',
      'Tagihan ${money(c.amount)}. Lewat tempo kena denda dan bunga.',
    );
  }
  for (final a in arisans) {
    once(
      'arisan:${a.arisan.id}',
      a.date.subtract(const Duration(days: 1)),
      'Besok arisan ${a.arisan.name}',
      'Iuran putaran ke-${a.round + 1}: ${money(a.arisan.amount)}.',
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
        due.subtract(const Duration(days: 7)),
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
    if (i.due == null || !investStat(i, now).held) continue;
    once(
      'invest:${i.id}',
      i.due!.subtract(const Duration(days: 1)),
      'Besok jatuh tempo: ${i.name}',
      'Cek pencairannya, lalu catat hasilnya di Investasi.',
    );
  }
  for (final a in warranties(assets, now)) {
    once(
      'warranty:${a.id}',
      a.warranty!.subtract(const Duration(days: 14)),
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
      d.due!.subtract(const Duration(days: 1)),
      d.kind == DebtKind.owe
          ? 'Besok bayar utang ke ${d.person}'
          : 'Besok ${d.person} janji melunasi',
      'Sisa ${money(d.remaining)}.',
    );
  }
  // Yang paling dekat didahulukan, supaya tagihan harian atau mingguan tidak
  // menggeser cicilan, utang, dan pajak saat jumlahnya melewati batas.
  out.sort((a, b) => a.at.compareTo(b.at));
  return [...daily, ...out.take(maxReminders - daily.length)];
}
