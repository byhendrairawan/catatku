import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/inbox_crypto.dart';
import '../data/repository.dart';
import '../domain/bot_summary.dart';
import '../domain/telegram_inbox.dart';

/// Tautan akun ke Telegram beserta pengaturan pengingatnya.
class TelegramLink {
  TelegramLink(this.j);
  final Map<String, dynamic> j;
  String get name => j['tg_name'] as String? ?? '';
  String get pubkey => j['inbox_pubkey'] as String? ?? '';
  bool get summary => j['summary_enabled'] == true;
  bool get daily => j['daily'] != false;
  int get dailyHour => (j['daily_hour'] as num?)?.toInt() ?? 20;
  bool get weekly => j['weekly'] != false;
  bool get budgetAlert => j['budget_alert'] != false;
  bool get billAlert => j['bill_alert'] != false;
  int get tzOffset => (j['tz_offset_min'] as num?)?.toInt() ?? 420;
}

/// Hasil memproses kotak masuk.
class InboxResult {
  int saved = 0, failed = 0;

  /// Kiriman yang tidak bisa dibuka. Tetap memakai jatah kotak masuk sampai
  /// dihapus.
  final failedIds = <String>[];
  final pending = <PendingReceipt>[];
}

/// Fungsi perangkat untuk foto struk: OCR (null bila tidak didukung) dan
/// menyimpan foto sebagai lampiran.
class ReceiptTools {
  const ReceiptTools({this.readText, required this.store});
  final Future<String?> Function(PendingReceipt p)? readText;
  final Future<String?> Function(PendingReceipt p) store;
}

/// Inti bot Telegram di aplikasi: tautan, kotak masuk, dan ringkasan.
/// Memakai PostgREST langsung supaya bisa diuji dengan server lokal.
class TelegramCore {
  TelegramCore(this.repo, this.db, this.key);
  final Repository repo;
  final PostgrestClient db;
  final InboxKey key;

  /// Struk yang sudah dicoba dibaca OCR di sesi ini (tidak diulang tiap sinkron).
  static final _ocrTried = <String>{};

  static int get tzOffsetNow => DateTime.now().timeZoneOffset.inMinutes;

  Future<TelegramLink?> link() async {
    final j = await db.from('telegram_links').select().maybeSingle();
    return j == null ? null : TelegramLink(j);
  }

  /// Nama pengguna bot (tanpa @), atau null bila server belum disiapkan.
  Future<String?> botUsername() async {
    try {
      final j = await db.from('telegram_bot').select('username').maybeSingle();
      return j?['username'] as String?;
    } catch (_) {
      return null;
    }
  }

  /// Kode sekali pakai untuk dikirim ke bot (berlaku 15 menit).
  Future<String> createCode() async {
    final c = await db.rpc(
      'telegram_link_code',
      params: {'pubkey': key.publicKey, 'tz_offset': tzOffsetNow},
    );
    return c as String;
  }

  Future<void> update(Map<String, dynamic> prefs) =>
      db.from('telegram_links').update(prefs).not('user_id', 'is', null);

  Future<void> unlink() async {
    await db.from('telegram_links').delete().not('user_id', 'is', null);
    await clearSummary();
  }

  /// Menyamakan kunci publik dan zona waktu (mis. setelah kata sandi sinkron
  /// diganti atau pindah zona).
  Future<void> refreshLink(TelegramLink l) async {
    final p = <String, dynamic>{
      if (l.pubkey != key.publicKey) 'inbox_pubkey': key.publicKey,
      if (l.tzOffset != tzOffsetNow) 'tz_offset_min': tzOffsetNow,
    };
    if (p.isNotEmpty) await update(p);
  }

  Future<void> publishSummary([
    DateTime? now,
    Map<String, dynamic>? data,
  ]) async {
    await db.from('telegram_summary').upsert({
      'data': data ?? buildBotSummary(repo, now ?? DateTime.now()),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'user_id');
  }

  Future<void> clearSummary() =>
      db.from('telegram_summary').delete().not('user_id', 'is', null);

  Future<void> deleteInbox(String id) =>
      db.from('telegram_inbox').delete().eq('id', id);

  /// Mengambil kiriman bot, mencatatnya, lalu menghapusnya dari server.
  /// Foto struk yang nominalnya belum diketahui tetap di server dan
  /// dikembalikan di [InboxResult.pending].
  Future<InboxResult> processInbox({ReceiptTools? tools}) async {
    final res = InboxResult();
    // Per halaman. Kiriman yang tertinggal di server (struk tanpa nominal,
    // kiriman berkunci lama) dilewati dengan offset, supaya kiriman baru di
    // belakangnya tetap terambil walau yang tertinggal sudah banyak.
    const page = 200;
    var kept = 0;
    for (var round = 0; round < 10; round++) {
      final rows = await db
          .from('telegram_inbox')
          .select('id,kind,blob,created_at')
          .order('created_at', ascending: true)
          .order('id', ascending: true)
          .range(kept, kept + page - 1);
      kept += await _processRows(rows, res, tools);
      if (rows.length < page) break;
    }
    return res;
  }

  /// Memproses satu halaman; mengembalikan jumlah kiriman yang tetap di server.
  Future<int> _processRows(
    List<Map<String, dynamic>> rows,
    InboxResult res,
    ReceiptTools? tools,
  ) async {
    var kept = 0;
    for (final row in rows) {
      final id = row['id'] as String;
      final Map<String, dynamic> j;
      try {
        j = Map<String, dynamic>.from(
          jsonDecode(await key.open(row['blob'] as String)),
        );
      } catch (e) {
        // Dienkripsi dengan kunci lama (kata sandi sinkron sudah diganti).
        debugPrint('Kiriman Telegram $id tidak bisa dibuka: $e');
        res.failed++;
        res.failedIds.add(id);
        kept++;
        continue;
      }
      if (j['t'] == 'text') {
        final list = txnsFromText(
          repo,
          id,
          j,
        ).where((t) => repo.byId(tTxns, t.id) == null).toList();
        if (list.isNotEmpty) await repo.upsertAll(list);
        res.saved += list.length;
        await deleteInbox(id);
        continue;
      }
      final p = pendingFrom(id, j);
      if (repo.byId(tTxns, inboxTxnId(id, 0)) != null) {
        await deleteInbox(id);
        continue;
      }
      final total = (j['total'] as num?)?.toInt();
      String? text;
      final read = tools?.readText;
      if (read != null &&
          p.photo != null &&
          txnFromReceipt(repo, p, total: total) == null &&
          _ocrTried.add(id)) {
        try {
          text = await read(p);
        } catch (e) {
          debugPrint('Struk Telegram $id: $e');
        }
      }
      final t = txnFromReceipt(repo, p, total: total, ocrText: text);
      if (t != null && p.photo != null && tools != null) {
        try {
          final ref = await tools.store(p);
          if (ref != null) t.extra['attachment'] = ref;
        } catch (e) {
          debugPrint('Foto struk Telegram $id: $e');
        }
      }
      if (t == null) {
        res.pending.add(p);
        kept++;
        continue;
      }
      await repo.upsert(t);
      res.saved++;
      await deleteInbox(id);
    }
    return kept;
  }

  /// Menyimpan foto struk yang nominalnya diisi pengguna.
  Future<void> savePending(
    PendingReceipt p, {
    required int amount,
    String? attachment,
  }) async {
    final t = txnFromReceipt(repo, p, total: amount, attachment: attachment)!;
    await repo.upsert(t);
    await deleteInbox(p.inboxId);
  }
}
