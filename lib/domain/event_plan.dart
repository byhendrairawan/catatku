/// Rencana acara: contoh pos biaya dan yang sudah dibayar.
library;

import '../data/models.dart';
import '../data/repository.dart';

/// (nama, ikon, kategori, pos biaya)
const eventTemplates = <(String, String, String, List<String>)>[
  (
    'Nikah',
    'heart',
    'Hajatan',
    [
      'Mahar & seserahan',
      'Gedung atau tenda',
      'Katering',
      'Rias & busana',
      'Dekorasi',
      'Dokumentasi',
      'Undangan & suvenir',
      'KUA & administrasi',
    ],
  ),
  (
    'Mudik',
    'ketupat',
    'Hari raya/Mudik',
    [
      'Tiket atau bensin',
      'Tol & parkir',
      'Makan di jalan',
      'THR & amplop',
      'Oleh-oleh',
      'Baju lebaran',
    ],
  ),
  (
    'Liburan',
    'plane',
    'Liburan',
    ['Transportasi', 'Penginapan', 'Makan', 'Tiket wisata', 'Oleh-oleh'],
  ),
  (
    'Syukuran',
    'pray',
    'Hajatan',
    ['Katering', 'Tenda & kursi', 'Bingkisan', 'Ustaz atau pengisi acara'],
  ),
  (
    'Lahiran & akikah',
    'baby',
    'Hajatan',
    ['Biaya persalinan', 'Perlengkapan bayi', 'Kambing akikah', 'Katering'],
  ),
  (
    'Pindah rumah',
    'home',
    'Rumah',
    ['Uang muka atau sewa', 'Jasa angkut', 'Perabot', 'Perbaikan', 'Syukuran'],
  ),
  (
    'Masuk sekolah',
    'student',
    'Pendidikan',
    [
      'Uang pangkal',
      'SPP pertama',
      'Seragam',
      'Buku & alat tulis',
      'Tas & sepatu',
    ],
  ),
];

/// Transaksi pembayaran acara, terbaru di atas.
List<Txn> eventTxns(Repository r, String id) => r.memo(
  'event:$id',
  () => [
    for (final t in r.allTxns)
      if (t.eventId == id && t.kind == TxKind.expense) t,
  ],
);

class EventStatus {
  EventStatus(this.plan, this.paid, this.byItem);
  final int plan;
  final int paid;

  /// Id pos -> terbayar. Kunci null = pos yang sudah dihapus.
  final Map<String?, int> byItem;
  int get left => plan > paid ? plan - paid : 0;
}

EventStatus eventStatus(Repository r, EventPlan e) {
  final ids = {for (final i in e.items) i.id};
  final by = <String?, int>{};
  var paid = 0;
  for (final t in eventTxns(r, e.id)) {
    final k = ids.contains(t.eventItem) ? t.eventItem : null;
    by[k] = (by[k] ?? 0) + t.amount;
    paid += t.amount;
  }
  return EventStatus(e.plan, paid, by);
}

/// Yang perlu disisihkan per bulan sampai hari acara. Null bila tanpa
/// tanggal, sudah lewat, atau tidak ada sisa.
int? eventMonthlyNeed(EventPlan e, int left, DateTime now) {
  final d = e.date;
  if (d == null || left <= 0) return null;
  final today = DateTime(now.year, now.month, now.day);
  if (d.isBefore(today)) return null;
  final months =
      (d.year - now.year) * 12 +
      d.month -
      now.month +
      (d.day > now.day ? 1 : 0);
  return (left / months.clamp(1, 1200)).ceil();
}

Future<void> payEvent(
  Repository r,
  EventPlan e,
  EventItem item,
  int amount,
  String? accountId, {
  DateTime? at,
}) => r.upsert(
  Txn(
      id: newId(),
      bookId: r.defaultBookId,
      kind: TxKind.expense,
      amount: amount,
      categoryId:
          (r.liveCategory(e.categoryId) ?? r.fallbackCategory(TxKind.expense))
              ?.id,
      accountId: accountId,
      occurredAt: at ?? DateTime.now(),
      memo: '${item.name} · ${e.name}',
    )
    ..eventId = e.id
    ..eventItem = item.id,
);
