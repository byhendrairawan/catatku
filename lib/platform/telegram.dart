import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/inbox_crypto.dart';
import '../data/repository.dart';
import '../domain/bot_summary.dart';
import '../domain/errors.dart';
import '../domain/telegram_inbox.dart';
import 'attach.dart';
import 'ocr.dart';
import 'sync.dart';
import 'telegram_core.dart';

export 'telegram_core.dart' show TelegramLink, InboxResult;
export '../domain/telegram_inbox.dart' show PendingReceipt;

/// Bot Telegram: menghubungkan akun, mengambil kiriman dari bot setelah
/// setiap sinkron, dan (bila diaktifkan) mengirim ringkasan untuk perintah
/// /saldo dan pengingat. Butuh akun sinkron yang sudah terbuka.
class TelegramService extends ChangeNotifier {
  TelegramService(this.repo, this.sync) {
    sync.afterSync.add(afterSync);
    sync.onSignOut.add(_forget);
  }

  /// Keluar dari akun: tautan dan struk yang menunggu milik akun itu jangan
  /// tampil lagi di sini.
  void _forget() {
    link = null;
    pending = const [];
    lastResult = null;
    error = null;
    _lastCheck = null;
    _lastHash = null;
    _key = null;
    _keyFor = null;
    repo.settings.extra.remove('tg_linked');
    notifyListeners();
  }

  final Repository repo;
  final SyncService sync;

  static TelegramService? instance;

  TelegramLink? link;
  String? botName;
  List<PendingReceipt> pending = const [];
  InboxResult? lastResult;
  String? error;
  DateTime? _lastCheck;
  String? _lastHash;
  InboxKey? _key;
  String? _keyFor;
  bool _busy = false;

  /// Tersimpan di perangkat: akun ini pernah dihubungkan dari sini.
  bool get known => repo.settings.extra['tg_linked'] == true;

  bool get ready => sync.rest != null && sync.vaultKey != null;

  Future<TelegramCore?> core() async {
    final db = sync.rest, vk = sync.vaultKey;
    if (db == null || vk == null) return null;
    if (_key == null || _keyFor != vk) {
      _key = await InboxKey.fromVaultKey(vk);
      _keyFor = vk;
    }
    return TelegramCore(repo, db, _key!);
  }

  Future<void> _remember(bool linked) async {
    if (known == linked) return;
    if (linked) {
      repo.settings.extra['tg_linked'] = true;
    } else {
      repo.settings.extra.remove('tg_linked');
    }
    await repo.saveSettings();
  }

  /// Membaca status tautan dari server.
  Future<TelegramLink?> refresh() async {
    final c = await core();
    if (c == null) return null;
    try {
      link = await c.link();
      botName ??= await c.botUsername();
      error = null;
      await _remember(link != null);
    } catch (e) {
      error = friendlyError(e);
    }
    notifyListeners();
    return link;
  }

  Future<String> createCode() async => (await core())!.createCode();

  Future<void> setPrefs(Map<String, dynamic> p) async {
    final c = (await core())!;
    await c.update(p);
    if (p['summary_enabled'] == false) await c.clearSummary();
    link = await c.link();
    if (p['summary_enabled'] == true) {
      _lastHash = null;
      await _publish(c);
    }
    notifyListeners();
  }

  Future<void> unlink() async {
    await (await core())!.unlink();
    link = null;
    pending = const [];
    await _remember(false);
    notifyListeners();
  }

  Future<void> _publish(TelegramCore c) async {
    // Dibuat sekali: ringkasan menyisir banyak catatan.
    final data = buildBotSummary(repo, DateTime.now());
    final h = jsonEncode({...data}..remove('at'));
    if (h == _lastHash) return;
    await c.publishSummary(null, data);
    _lastHash = h;
  }

  /// Dijalankan setelah sinkron berhasil.
  Future<void> afterSync() async {
    if (_busy) return;
    // Perangkat yang belum pernah menghubungkan memeriksa paling sering sejam
    // sekali (mis. akun dihubungkan dari perangkat lain).
    if (!known) {
      final t = _lastCheck;
      if (t != null && DateTime.now().difference(t).inMinutes < 60) return;
    }
    _busy = true;
    _lastCheck = DateTime.now();
    try {
      final c = await core();
      if (c == null) return;
      final l = await refresh();
      if (l == null) return;
      await c.refreshLink(l);
      await processInbox(c);
      if (l.summary) await _publish(c);
    } catch (e) {
      debugPrint('Telegram: $e');
    } finally {
      _busy = false;
    }
  }

  Future<InboxResult> processInbox([TelegramCore? c]) async {
    c ??= (await core())!;
    final r = await c.processInbox(
      tools: ReceiptTools(
        readText: ocrSupported ? _ocr : null,
        store: (p) =>
            storeReceiptBytes(base64Decode(p.photo!), p.mime, p.inboxId),
      ),
    );
    lastResult = r;
    pending = r.pending;
    notifyListeners();
    return r;
  }

  Future<String?> _ocr(PendingReceipt p) =>
      readReceiptText(base64Decode(p.photo!), p.inboxId);

  /// Menyimpan struk yang nominalnya diisi pengguna.
  Future<void> savePending(PendingReceipt p, int amount) async {
    final c = (await core())!;
    final ref = p.photo == null
        ? null
        : await storeReceiptBytes(base64Decode(p.photo!), p.mime, p.inboxId);
    await c.savePending(p, amount: amount, attachment: ref);
    pending = pending.where((x) => x.inboxId != p.inboxId).toList();
    notifyListeners();
  }

  /// Menghapus kiriman yang tidak bisa dibuka (dienkripsi dengan kata sandi
  /// sinkron lama), supaya tidak memenuhi jatah kotak masuk.
  Future<void> dropUnreadable() async {
    final r = lastResult;
    if (r == null || r.failedIds.isEmpty) return;
    final c = (await core())!;
    for (final id in [...r.failedIds]) {
      await c.deleteInbox(id);
      r.failedIds.remove(id);
      r.failed--;
    }
    notifyListeners();
  }

  Future<void> dropPending(PendingReceipt p) async {
    await (await core())!.deleteInbox(p.inboxId);
    pending = pending.where((x) => x.inboxId != p.inboxId).toList();
    notifyListeners();
  }
}

/// Teks status untuk daftar Pengaturan.
String telegramLabel(TelegramService? t) {
  if (t == null || !t.ready) return 'Perlu masuk Sinkronisasi dulu';
  if (t.link != null || t.known) {
    final n = t.pending.length;
    return n > 0 ? 'Terhubung · $n struk perlu diisi' : 'Terhubung';
  }
  return 'Catat lewat chat, cek saldo, pengingat';
}
