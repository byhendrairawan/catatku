import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';
import 'repository.dart';
import 'seed.dart';

enum SyncState { off, signedOut, idle, syncing, error }

/// Sinkronisasi dua arah dengan Supabase:
/// 1. push: kirim baris lokal yang `dirty` (upsert),
/// 2. pull: tarik baris yang `updated_at`-nya lebih baru dari tarikan terakhir,
/// 3. realtime: terima perubahan dari perangkat lain secara langsung.
class SyncService {
  SyncService(this.repo, this.client) {
    repo.onLocalChange = _schedule;
    client?.auth.onAuthStateChange.listen((s) {
      if (s.event == AuthChangeEvent.signedIn || s.event == AuthChangeEvent.initialSession) {
        if (s.session != null) _startRealtime().then((_) => syncNow());
      } else if (s.event == AuthChangeEvent.signedOut) {
        _channel?.unsubscribe();
        _channel = null;
        _set(SyncState.signedOut);
      }
    });
    _set(client == null ? SyncState.off : (client!.auth.currentSession == null ? SyncState.signedOut : SyncState.idle));
  }

  final Repository repo;
  final SupabaseClient? client;
  final state = StreamController<SyncState>.broadcast();
  SyncState current = SyncState.off;
  String? lastError;
  DateTime? lastSynced;
  Timer? _debounce;
  RealtimeChannel? _channel;
  bool _running = false;
  bool _again = false;

  bool get configured => client != null;
  User? get user => client?.auth.currentUser;

  void _set(SyncState s) {
    current = s;
    state.add(s);
    repo.notifyRemote();
  }

  void _schedule() {
    if (user == null) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), syncNow);
  }

  // ---------- akun
  Future<void> sendCode(String email) => client!.auth.signInWithOtp(email: email, shouldCreateUser: true);

  /// Verifikasi kode OTP email. Perangkat baru tanpa catatan buatan pengguna
  /// dikosongkan dulu agar data bawaan tidak terduplikasi dengan data akun.
  Future<void> verifyCode(String email, String code) async {
    final pristine = repo.isPristine;
    if (pristine) await repo.clearAll();
    await client!.auth.verifyOTP(email: email, token: code, type: OtpType.email);
    await syncNow();
    if (pristine && repo.books.isEmpty) {
      await seedDefaults(repo);
      await syncNow();
    }
  }

  Future<void> signOut() => client!.auth.signOut();

  // ---------- sinkron
  Future<void> syncNow() async {
    if (user == null) return;
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    _set(SyncState.syncing);
    try {
      do {
        _again = false;
        await _push();
        await _pull();
      } while (_again);
      lastError = null;
      lastSynced = DateTime.now();
      _set(SyncState.idle);
    } catch (e) {
      lastError = '$e';
      _set(SyncState.error);
    } finally {
      _running = false;
    }
  }

  Future<void> _push() async {
    for (final t in syncTables) {
      final dirty = repo.dirtyOf(t).toList();
      if (dirty.isEmpty) continue;
      final sent = {for (final e in dirty) e.id: e.updatedAt};
      for (var i = 0; i < dirty.length; i += 200) {
        final chunk = dirty.sublist(i, i + 200 > dirty.length ? dirty.length : i + 200);
        final rows = await client!.from(t).upsert(chunk.map((e) => e.toRow()).toList()).select('id,updated_at');
        for (final r in rows) {
          await repo.markClean(t, r['id'], DateTime.parse(r['updated_at']).toUtc(), sent[r['id']]!);
        }
      }
    }
  }

  Future<void> _pull() async {
    var changed = false;
    for (final t in syncTables) {
      final since = repo.settings.lastPull[t];
      var q = client!.from(t).select();
      if (since != null) q = q.gt('updated_at', since);
      final rows = await q.order('updated_at').limit(5000);
      for (final r in rows) {
        changed |= await repo.applyRemote(t, Map<String, dynamic>.from(r));
      }
      if (rows.isNotEmpty) repo.settings.lastPull[t] = rows.last['updated_at'] as String;
    }
    await repo.saveSettings();
    if (changed) repo.notifyRemote();
  }

  Future<void> _startRealtime() async {
    if (_channel != null) return;
    var ch = client!.channel('catatku-sync');
    for (final t in syncTables) {
      ch = ch.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: t,
        callback: (p) async {
          final row = p.newRecord;
          if (row.isEmpty) return;
          if (await repo.applyRemote(t, Map<String, dynamic>.from(row))) repo.notifyRemote();
        },
      );
    }
    _channel = ch..subscribe();
  }

  Json debugInfo() => {'state': current.name, 'user': user?.email, 'lastSynced': lastSynced?.toIso8601String(), 'error': lastError};
}
