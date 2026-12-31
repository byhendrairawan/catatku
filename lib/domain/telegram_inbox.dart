/// Mengubah kiriman bot Telegram (yang sudah didekripsi) menjadi transaksi.
/// Murni: tidak menyimpan apa pun, supaya mudah diuji.
library;

import 'package:uuid/uuid.dart';

import '../data/models.dart';
import '../data/repository.dart';
import 'auto_rule.dart';
import 'quick_entry.dart';
import 'receipt.dart';

/// Id transaksi tetap per kiriman, jadi dua perangkat yang memproses kiriman
/// yang sama menghasilkan transaksi yang sama (tidak dobel).
String inboxTxnId(String inboxId, int i) =>
    const Uuid().v5(Namespace.url.value, 'catatku:tg:$inboxId:$i');

/// Penanda transaksi dari bot (Txn.extra).
const viaTelegram = 'telegram';

/// Kiriman foto struk yang nominalnya belum diketahui.
class PendingReceipt {
  PendingReceipt({
    required this.inboxId,
    required this.at,
    this.caption = '',
    this.merchant = '',
    this.date,
    this.photo,
    this.mime = 'image/jpeg',
  });
  final String inboxId;
  final DateTime at;
  final String caption, merchant, mime;
  final DateTime? date;

  /// Foto (base64), null bila tidak ikut disimpan.
  final String? photo;
}

DateTime _localAt(Map<String, dynamic> j) =>
    (DateTime.tryParse(j['at'] as String? ?? '') ?? DateTime.now()).toLocal();

/// Akun bawaan untuk catatan dari bot: dompet utama.
String? defaultAccountId(Repository r) => r.mainAccount?.id;

Txn _txn(
  Repository r,
  String id,
  QuickParse p,
  DateTime at, {
  String? attachment,
}) => Txn(
  id: id,
  bookId: r.defaultBookId,
  kind: p.kind,
  amount: p.amount,
  categoryId:
      ruleCategory(r, p.kind, p.memo) ??
      p.categoryId ??
      r.fallbackCategory(p.kind)?.id,
  accountId: ruleWallet(r, p.kind, p.memo) ?? defaultAccountId(r),
  occurredAt: at,
  memo: ruleMemo(r, p.kind, p.memo),
  extra: {'via': viaTelegram, 'attachment': ?attachment},
);

/// Transaksi dari kiriman teks ("makan 25rb, parkir 2rb").
List<Txn> txnsFromText(Repository r, String inboxId, Map<String, dynamic> j) {
  final at = _localAt(j);
  final items = parseQuickMany(j['text'] as String? ?? '', r.categories);
  return [
    for (var i = 0; i < items.length; i++)
      _txn(r, inboxTxnId(inboxId, i), items[i], at),
  ];
}

PendingReceipt pendingFrom(String inboxId, Map<String, dynamic> j) {
  final at = _localAt(j);
  return PendingReceipt(
    inboxId: inboxId,
    at: at,
    caption: j['caption'] as String? ?? '',
    merchant: j['merchant'] as String? ?? '',
    date: plausibleReceiptDate(
      DateTime.tryParse(j['date'] as String? ?? ''),
      at,
    ),
    photo: j['photo'] as String?,
    mime: j['mime'] as String? ?? 'image/jpeg',
  );
}

/// Tanggal yang terbaca dari struk, bila masuk akal: tidak lebih dari sehari
/// sesudah kiriman dan tidak lebih dari setahun sebelumnya. Tahun yang salah
/// baca ("2062") membuat catatan jatuh bertahun-tahun dari sekarang.
DateTime? plausibleReceiptDate(DateTime? d, DateTime at) {
  if (d == null) return null;
  final day = DateTime(d.year, d.month, d.day);
  final sent = DateTime(at.year, at.month, at.day);
  if (day.isAfter(DateTime(sent.year, sent.month, sent.day + 1))) return null;
  if (day.isBefore(DateTime(sent.year - 1, sent.month, sent.day))) return null;
  return day;
}

/// Transaksi dari foto struk bila nominalnya diketahui: dari keterangan
/// ("belanja 125rb"), dari pembacaan bot, atau dari [ocrText] di perangkat.
/// Null bila nominal belum diketahui (pengguna mengisinya sendiri).
Txn? txnFromReceipt(
  Repository r,
  PendingReceipt p, {
  String? ocrText,
  int? total,
  String? attachment,
}) {
  final fromCaption = p.caption.isEmpty
      ? null
      : parseQuick(p.caption, r.categories);
  final ocr = ocrText == null ? null : parseReceipt(ocrText);
  final amount = total ?? fromCaption?.amount ?? ocr?.total;
  if (amount == null || amount <= 0) return null;
  final merchant = p.merchant.isNotEmpty ? p.merchant : (ocr?.merchant ?? '');
  final date = p.date ?? plausibleReceiptDate(ocr?.date, p.at);
  final at = date == null
      ? p.at
      : DateTime(date.year, date.month, date.day, p.at.hour, p.at.minute);
  // Nama tokonya lebih tepat daripada kata di dalam struknya.
  final shop = parseQuick('$merchant ${p.caption} 1', r.categories);
  final guess = shop?.categoryId != null
      ? shop
      : parseQuick('${ocrText ?? ''} 1', r.categories);
  final memo = fromCaption != null && fromCaption.memo.isNotEmpty
      ? fromCaption.memo
      : merchant;
  final q = QuickParse(
    kind: fromCaption?.kind ?? TxKind.expense,
    amount: amount,
    categoryId:
        fromCaption?.categoryId ??
        (guess?.kind == TxKind.expense ? guess?.categoryId : null),
    memo: memo,
  );
  return _txn(r, inboxTxnId(p.inboxId, 0), q, at, attachment: attachment);
}
