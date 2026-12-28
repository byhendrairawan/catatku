import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../data/vault.dart';
import 'attach.dart';
import 'shrink.dart';
import 'sync_core.dart';

/// Foto struk ikut sinkron (bila dinyalakan): salinan kecilnya dienkripsi,
/// dipotong sesuai batas baris server, dan disimpan di tabel yang sama dengan
/// catatan memakai nama tabel [photoTable].
///
/// Catatannya hanya membawa nama fotonya ([Txn.photo]). Isi satu nama tidak
/// pernah berubah: foto yang diganti mendapat nama baru.
class PhotoSync {
  PhotoSync(
    this.core, {
    this.read = readReceipt,
    this.store = importReceipt,
    this.shrink = _shrink,
  });
  final SyncCore core;
  final Future<Uint8List?> Function(String ref) read;
  final Future<String?> Function(String name, List<int> bytes) store;
  final Future<Uint8List?> Function(Uint8List bytes) shrink;

  Repository get repo => core.repo;

  /// Isi satu potong. Setelah dienkripsi dan dijadikan teks panjangnya masih
  /// di bawah [SyncCore.maxBlob].
  static const chunk = 48000, maxChunks = 2;

  /// Paling banyak baris foto per akun (sekitar 40 MB), supaya foto tidak
  /// memenuhi server yang juga menyimpan catatan.
  static const maxRows = 640;

  /// Paling banyak foto yang dikirim atau diambil dalam satu putaran.
  static const perRound = 20;

  /// Tidak bisa dibaca atau belum ada di server: jangan dicoba tiap 2 menit.
  static final _failed = <String>{};

  /// Hari saat batas [maxRows] tercapai.
  static String? _fullOn;

  /// Batas penyimpanan foto tercapai, jadi foto yang lebih lama tidak ikut.
  bool get full => _fullOn == ymd(DateTime.now());

  static Future<Uint8List?> _shrink(Uint8List b) => shrinkImage(
    b,
    width: 1000,
    height: 2400,
    qualities: const [65, 50, 38, 28, 18],
    maxBytes: chunk * maxChunks,
  );

  PostgrestQueryBuilder get _table => core.db.from('vault_items');

  Future<void> run(Vault v) async {
    final s = repo.settings;
    if (!s.syncPhotos) return;
    final x = s.extra;
    if (x['photo_reset'] == true) {
      // Kata sandi sinkron diganti: yang lama tidak bisa dibuka lagi.
      core.guard();
      await core.net(_table.delete().eq('tbl', photoTable));
      x
        ..remove('photo_reset')
        ..remove('photo_day');
      await repo.saveSettings();
    }
    final today = ymd(DateTime.now());
    final daily = x['photo_day'] != today;
    final mine = [
      for (final t in repo.allTxns)
        if (t.attachment != null) t,
    ];
    final fresh = [
      for (final t in mine)
        if (t.photo == null && !_failed.contains(t.id)) t,
    ];
    if (daily || (fresh.isNotEmpty && !full)) {
      final server = await _list();
      if (daily) await _sweep(server);
      final done = await _upload(v, server, [
        ...fresh,
        if (daily)
          for (final t in mine)
            if (t.photo != null && !_complete(server[t.photo])) t,
      ]);
      if (daily && done) {
        x['photo_day'] = today;
        await repo.saveSettings();
      }
    }
    // Web menyimpan foto di dalam catatannya, jadi diambil saat diminta saja.
    if (!kIsWeb) await _download(v);
  }

  static bool _complete(Map<String, DateTime>? parts) {
    if (parts == null || parts.isEmpty) return false;
    final n = int.tryParse(parts.keys.first.split('-').last) ?? 0;
    return parts.length == n;
  }

  /// Foto di server: nama ke potongannya ("0-2" = potong pertama dari dua) dan
  /// waktu tersimpannya.
  Future<Map<String, Map<String, DateTime>>> _list() async {
    final out = <String, Map<String, DateTime>>{};
    String? after;
    while (true) {
      var q = _table.select('id,server_ts').eq('tbl', photoTable);
      if (after != null) q = q.gt('id', after);
      final rows = await core.net(q.order('id', ascending: true).limit(500));
      core.guard();
      for (final r in rows) {
        final id = r['id'] as String;
        final cut = id.lastIndexOf('/');
        if (cut < 0) continue;
        (out[id.substring(0, cut)] ??= {})[id.substring(cut + 1)] =
            DateTime.parse(r['server_ts'] as String);
      }
      if (rows.length < 500) return out;
      after = rows.last['id'] as String;
    }
  }

  /// Membuang foto yang catatannya sudah dihapus permanen atau fotonya sudah
  /// diganti. Yang baru dibiarkan: catatannya mungkin belum sampai ke sini.
  Future<void> _sweep(
    Map<String, Map<String, DateTime>> server, [
    Duration age = const Duration(days: 3),
  ]) async {
    final used = {
      for (final t in repo.allOf(tTxns).cast<Txn>())
        if (!t.purged) ?t.photo,
    };
    final old = DateTime.now().subtract(age);
    final gone = [
      for (final MapEntry(key: name, value: parts) in server.entries)
        if (!used.contains(name) && parts.values.every((d) => d.isBefore(old)))
          name,
    ];
    for (final name in gone) {
      core.guard();
      await core.net(
        _table.delete().eq('tbl', photoTable).inFilter('id', [
          for (final p in server[name]!.keys) '$name/$p',
        ]),
      );
      server.remove(name);
    }
  }

  /// Membersihkan foto tanpa catatan yang lebih lama dari [age].
  @visibleForTesting
  Future<void> sweepOlderThan(Duration age) async => _sweep(await _list(), age);

  /// False bila masih ada yang belum terkirim (dilanjutkan putaran berikutnya).
  Future<bool> _upload(
    Vault v,
    Map<String, Map<String, DateTime>> server,
    List<Txn> list,
  ) async {
    var rows = server.values.fold(0, (a, p) => a + p.length);
    var sent = 0;
    for (final t in list) {
      if (sent >= perRound) return false;
      final ref = t.attachment;
      if (ref == null) continue;
      Uint8List? small;
      try {
        final b = await read(ref);
        small = b == null ? null : await shrink(b);
      } catch (e) {
        debugPrint('Foto struk tidak bisa disiapkan: ${e.runtimeType}');
      }
      if (small == null) {
        _failed.add(t.id);
        continue;
      }
      final n = (small.length / chunk).ceil();
      if (rows + n > maxRows) {
        _fullOn = ymd(DateTime.now());
        return true;
      }
      final name = t.photo ?? _newName(t.id);
      for (var i = 0; i < n; i++) {
        final id = '$name/$i-$n';
        final part = small.sublist(
          i * chunk,
          min(small.length, (i + 1) * chunk),
        );
        final blob = await v.encryptBytes([...utf8.encode('$id\n'), ...part]);
        core.guard();
        await core.net(
          _table.upsert({
            'tbl': photoTable,
            'id': id,
            'blob': blob,
            'client_updated_at': DateTime.now().toUtc().toIso8601String(),
          }, onConflict: 'user_id,tbl,id'),
        );
      }
      core.guard();
      rows += n;
      sent++;
      // Fotonya bisa diganti selagi dikirim: yang baru menyusul.
      final live = repo.txn(t.id);
      if (live != null && live.attachment == ref && live.photo != name) {
        await repo.upsert(live..extra['foto'] = name);
      }
    }
    return true;
  }

  static String _newName(String id) {
    final safe = id.replaceAll(RegExp('[^A-Za-z0-9_-]'), '_');
    return '${safe.length > 60 ? safe.substring(0, 60) : safe}'
        '-${DateTime.now().millisecondsSinceEpoch}.jpg';
  }

  Future<void> _download(Vault v) async {
    var n = 0;
    for (final t in repo.allTxns) {
      final name = t.photo;
      if (name == null || t.attachment != null || _failed.contains(name)) {
        continue;
      }
      if (n++ >= perRound) return;
      if (!await fetch(v, t)) _failed.add(name);
    }
  }

  /// Mengambil foto [t] ke perangkat ini. False bila belum ada di server atau
  /// tidak bisa dibuka.
  Future<bool> fetch(Vault v, Txn t) async {
    final name = t.photo;
    if (name == null) return false;
    final rows = await core.net(
      _table.select('id,blob').eq('tbl', photoTable).inFilter('id', [
        for (var n = 1; n <= maxChunks; n++)
          for (var i = 0; i < n; i++) '$name/$i-$n',
      ]),
    );
    core.guard();
    final parts = <String, List<int>>{};
    try {
      for (final r in rows) {
        final id = r['id'] as String;
        final plain = await v.decryptBytes(r['blob'] as String);
        final head = utf8.encode('$id\n');
        // Potongan harus milik foto itu sendiri; server tidak boleh menukarnya.
        if (plain.length <= head.length ||
            !listEquals(plain.sublist(0, head.length), head)) {
          return false;
        }
        parts[id.substring(name.length + 1)] = plain.sublist(head.length);
      }
    } catch (e) {
      debugPrint('Foto struk tidak bisa dibuka: ${e.runtimeType}');
      return false;
    }
    for (var n = 1; n <= maxChunks; n++) {
      final all = [for (var i = 0; i < n; i++) parts['$i-$n']];
      if (all.contains(null)) continue;
      final ref = await store(name, [for (final p in all) ...p!]);
      core.guard();
      final live = repo.txn(t.id);
      if (ref == null || live == null || live.photo != name) return false;
      await repo.keepPhoto(live, ref);
      return true;
    }
    return false;
  }

  /// Lupakan kegagalan sebelumnya, mis. saat diminta sinkron lagi.
  static void retry() {
    _failed.clear();
    _fullOn = null;
  }
}
