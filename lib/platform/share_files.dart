/// Membagikan berkas dan pesan: terpisah dari pembuat PDF supaya paket PDF
/// baru dimuat saat benar-benar dipakai (versi web jadi lebih cepat dibuka).
library;

import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'files.dart';

/// Bisa membagikan file lewat menu bagikan sistem (WhatsApp, dll.)?
bool get canShareFiles =>
    !kIsWeb && defaultTargetPlatform != TargetPlatform.linux;

/// Membagikan PDF nota (Android/iOS/macOS/Windows) atau menyimpannya (web/Linux).
Future<bool> shareInvoicePdf(
  Uint8List bytes,
  String fileName,
  String text,
) async {
  if (canShareFiles) {
    final res = await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(bytes, name: fileName, mimeType: 'application/pdf'),
        ],
        fileNameOverrides: [fileName],
        text: text,
      ),
    );
    return res.status != ShareResultStatus.unavailable;
  }
  return saveFile(fileName, bytes, mime: 'application/pdf');
}

/// Membagikan gambar PNG, atau menyimpannya di web dan Linux.
Future<bool> sharePng(Uint8List bytes, String fileName, String text) async {
  if (!canShareFiles) return saveFile(fileName, bytes, mime: 'image/png');
  final res = await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, name: fileName, mimeType: 'image/png')],
      fileNameOverrides: [fileName],
      text: text,
    ),
  );
  return res.status != ShareResultStatus.unavailable;
}

/// Nomor Indonesia ke format wa.me (08xx → 628xx).
String waNumber(String phone) {
  var p = phone.replaceAll(RegExp(r'[^0-9+]'), '');
  if (p.startsWith('+')) p = p.substring(1);
  if (p.startsWith('00')) p = p.substring(2);
  if (p.startsWith('620')) p = '62${p.substring(3)}'; // +62 0812…
  if (p.startsWith('0')) p = '62${p.substring(1)}';
  if (p.startsWith('8') && !phone.trim().startsWith('+')) p = '62$p';
  return p;
}

/// Membuka WhatsApp dengan pesan ringkasan nota.
Future<bool> openWhatsApp(String phone, String text) => launchUrl(
  Uri.parse(
    'https://wa.me/${waNumber(phone)}?text=${Uri.encodeComponent(text)}',
  ),
  mode: LaunchMode.externalApplication,
);

/// Ringkasan teks nota untuk WhatsApp.
String invoiceText(Repository r, Invoice inv) {
  final m = Money(r.settings);
  final book = r.book(inv.bookId);
  final c = r.contact(inv.contactId);
  final b = StringBuffer()
    ..writeln('*${book?.shopName ?? 'Nota'}*')
    ..writeln('Nota ${inv.number} · ${fdate(inv.date)}');
  if (c != null) b.writeln('Kepada: ${c.name}');
  b.writeln();
  for (final l in inv.lines) {
    final q = l.qty == l.qty.roundToDouble() ? '${l.qty.round()}' : '${l.qty}';
    b.writeln('• ${l.name} $q × ${m.plain(l.price)} = ${m.plain(l.total)}');
  }
  if (inv.discount > 0) b.writeln('Diskon: -${m.plain(inv.discount)}');
  if (inv.shipping > 0) b.writeln('Ongkir: ${m.plain(inv.shipping)}');
  b.writeln('*Total: ${m.plain(inv.total)}*');
  if (inv.settled) {
    b.writeln('Status: LUNAS');
  } else {
    b.writeln('Sisa tagihan: ${m.plain(inv.remaining)}');
    if (inv.due != null) b.writeln('Jatuh tempo: ${fdate(inv.due!)}');
  }
  if ((book?.invoiceNote ?? '').isNotEmpty) {
    b
      ..writeln()
      ..writeln(book!.invoiceNote);
  }
  b
    ..writeln()
    ..write('Terima kasih 🙏');
  return b.toString();
}
