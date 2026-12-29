import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/calc.dart';
import '../../domain/errors.dart';
import '../../platform/files.dart';
import '../widgets/common.dart';

String exportCsv(Repository r) {
  final rows = [
    [
      'Tanggal',
      'Jam',
      'Jenis',
      'Kategori',
      'Akun',
      'Ke akun',
      'Jumlah',
      'Buku',
      'Catatan',
    ],
  ];
  final list = [...r.allTxns]
    ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
  for (final t in list) {
    // Satu baris per kategori bila dibagi, sama seperti di Excel, supaya
    // jumlah per kategorinya benar.
    final parts = t.kind == TxKind.transfer
        ? [(t.categoryId, t.amount)]
        : t.parts;
    for (final (cat, amount) in parts) {
      rows.add([
        ymd(t.occurredAt),
        ftime(t.occurredAt),
        {
          TxKind.expense: 'Pengeluaran',
          TxKind.income: 'Pemasukan',
          TxKind.transfer: 'Transfer',
        }[t.kind]!,
        _catPath(r, cat),
        r.account(t.accountId)?.name ?? '',
        r.account(t.toAccountId)?.name ?? '',
        '$amount',
        r.book(t.bookId)?.name ?? '',
        t.memo,
      ]);
    }
  }
  return rows.map((x) => x.map(csvEscape).join(',')).join('\n');
}

/// "Induk/Sub" supaya bisa dibaca lagi oleh impor CSV.
String _catPath(Repository r, String? id) {
  final c = r.category(id);
  if (c == null) return '';
  final p = r.category(c.parentId);
  return p == null || p.deleted ? c.name : '${p.name}/${c.name}';
}

/// Membuat lalu menyimpan berkas ekspor. Kegagalan (penyimpanan penuh, izin
/// ditolak) disampaikan, tidak diam saja.
Future<bool> saveAndTell(
  BuildContext context,
  String name,
  Uint8List Function() bytes, {
  required String mime,
}) async {
  try {
    return await saveFile(name, bytes(), mime: mime);
  } catch (e) {
    if (context.mounted) {
      toast(context, 'Berkas belum tersimpan. ${friendlyError(e)}');
    }
    return false;
  }
}

String fileStamp() {
  final n = DateTime.now();
  return '${n.year}${two(n.month)}${two(n.day)}';
}
