import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart' show Sha256;
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../data/vault.dart';
import '../domain/duel.dart';
import '../domain/family.dart';
import 'sync_core.dart';

typedef SharedMember = ({String userId, String name, bool owner, bool me});

/// Buku bersama: satu buku yang dicatat beberapa akun.
///
/// Isinya dienkripsi dengan kunci milik buku itu (bukan kunci brankas), yang
/// berpindah lewat kode undangan. Tiap orang hanya mengirim dan mengubah
/// catatannya sendiri, jadi tidak ada ubahan yang bertabrakan. Skema server:
/// supabase/shared.sql.
class SharedBooks {
  SharedBooks(this.core, this.uid);
  final SyncCore core;

  /// Akun yang sedang masuk.
  final String uid;

  /// Pengganti layanan asli saat diuji.
  @visibleForTesting
  static SharedBooks? debugInstance;

  Repository get repo => core.repo;
  PostgrestClient get _db => core.db;

  static const _batch = 100, _page = 500;

  static final _random = Random.secure();
  static List<int> _bytes(int n) =>
      List.generate(n, (_) => _random.nextInt(256));

  /// Pesan yang jelas untuk server yang belum dipasangi shared.sql.
  Future<T> _call<T>(Future<T> f) async {
    try {
      return await core.net(f);
    } on PostgrestException catch (e) {
      if (const {'PGRST202', 'PGRST205', '42P01', '42883'}.contains(e.code)) {
        throw const SharedNotReady();
      }
      // Pesan dari aturan server sendiri (penuh, bukan pemilik).
      if (const {'54000', '42501', '28000'}.contains(e.code) &&
          !e.message.contains('policy') &&
          !e.message.contains('permission denied')) {
        throw SyncFailure(e.message);
      }
      rethrow;
    }
  }

  // ------------------------------------------------------------ keanggotaan
  /// Mulai membagikan [book]. Catatannya dikirim pada sinkron berikutnya.
  Future<void> create(Book book, String name) async {
    final key = base64Encode(_bytes(32));
    final id = const Uuid().v4();
    await _call(
      _db.rpc<void>(
        'shared_create',
        params: {
          'p_book': id,
          'p_name': await Vault.fromKey(key).encrypt(name),
        },
      ),
    );
    final live = repo.live(book);
    await repo.upsert(
      live..share = BookShare(id: id, key: key, name: name, owner: true),
    );
  }

  /// Kode undangan untuk satu orang, berlaku 24 jam. Kode sebelumnya tidak
  /// berlaku lagi.
  Future<String> invite(Book book) async {
    final s = _shareOf(book);
    final token = base64Url.encode(_bytes(18));
    final hash = await Sha256().hash(utf8.encode(token));
    await _call(
      _db.rpc<void>(
        'shared_invite',
        params: {
          'p_book': s.id,
          'p_hash': [
            for (final b in hash.bytes) b.toRadixString(16).padLeft(2, '0'),
          ].join(),
        },
      ),
    );
    return SharedInvite(s.id, s.key, token, book.name).code;
  }

  /// Bergabung dengan kode undangan dan mengembalikan bukunya.
  Future<Book> join(String code, String name) async {
    final i = SharedInvite.parse(code);
    if (i == null) {
      throw const SyncFailure(
        'Kode undangan tidak dikenali. Salin seluruhnya.',
      );
    }
    final have = repo.books.where((b) => b.share?.id == i.bookId).firstOrNull;
    if (have != null) return have;
    final ok = await _call(
      _db.rpc<bool>(
        'shared_join',
        params: {
          'p_book': i.bookId,
          'p_token': i.token,
          'p_name': await Vault.fromKey(i.key).encrypt(name),
        },
      ),
    );
    if (!ok) {
      throw const SyncFailure(
        'Kode undangan sudah dipakai atau kedaluwarsa. Minta kode baru.',
      );
    }
    // Id tetap: bergabung lagi setelah keluar memakai buku yang sama.
    final id = const Uuid().v5(Namespace.url.value, 'catatku:buku:${i.bookId}');
    final old = repo.book(id);
    final book = (old ?? Book(id: id, name: i.title, icon: 'people'))
      ..deleted = false
      ..archived = false
      ..share = BookShare(id: i.bookId, key: i.key, name: name, owner: false);
    if (book.name.isEmpty) book.name = 'Buku bersama';
    await repo.upsert(book);
    return book;
  }

  Future<List<SharedMember>> members(Book book) async {
    final s = _shareOf(book);
    final v = Vault.fromKey(s.key);
    final owner = await _call(
      _db.from('shared_books').select('owner').eq('id', s.id).maybeSingle(),
    );
    final rows = await _call(
      _db
          .from('shared_members')
          .select('user_id,name_blob')
          .eq('book_id', s.id)
          .order('joined_at', ascending: true),
    );
    final out = <SharedMember>[];
    for (final r in rows) {
      String name;
      try {
        name = await v.decrypt(r['name_blob'] as String);
      } catch (_) {
        name = 'Anggota';
      }
      final id = r['user_id'] as String;
      out.add((
        userId: id,
        name: name,
        owner: id == owner?['owner'],
        me: id == uid,
      ));
    }
    return out;
  }

  Future<void> removeMember(Book book, String userId) => _call(
    _db
        .from('shared_members')
        .delete()
        .eq('book_id', _shareOf(book).id)
        .eq('user_id', userId),
  );

  /// Pemilik berhenti berbagi (buku di server dihapus), atau anggota keluar.
  /// Catatan yang sudah ada di perangkat masing-masing tidak hilang.
  Future<void> leave(Book book) async {
    final s = _shareOf(book);
    s.owner
        ? await _call(_db.from('shared_books').delete().eq('id', s.id))
        : await removeMember(book, uid);
    await _end(book);
  }

  BookShare _shareOf(Book b) =>
      repo.live(b).share ??
      (throw const SyncFailure('Buku ini tidak dibagikan'));

  Future<void> _end(Book book) async {
    final s = book.share;
    if (s != null) _cursors.remove(s.id);
    final live = repo.live(book);
    await repo.upsert(live..share = null);
    await repo.saveSettings();
  }

  // ------------------------------------------------------------ sinkron
  /// Status tarikan per buku. Hanya untuk perangkat ini.
  Map<String, Object?> get _cursors {
    final x = repo.settings.extra;
    final m = x['share_cur'];
    if (m is Map<String, Object?>) return m;
    return x['share_cur'] = m is Map
        ? Map<String, Object?>.from(m)
        : <String, Object?>{};
  }

  Future<void> run() async {
    final books = [
      for (final b in repo.books)
        if (b.share != null) b,
    ];
    if (books.isEmpty) return;
    final rows = await _call(_db.from('shared_books').select('id'));
    core.guard();
    final open = {for (final r in rows) r['id'] as String};
    for (final b in books) {
      final s = b.share!;
      if (!open.contains(s.id)) {
        // Pemiliknya berhenti berbagi, atau kita dikeluarkan.
        await _end(b);
        continue;
      }
      final v = Vault.fromKey(s.key);
      await _push(b, s, v, open);
      await _pushDuel(b, s, v);
      await _pull(b, s, v);
    }
  }

  Future<void> _push(
    Book book,
    BookShare s,
    Vault v,
    Set<String> shared,
  ) async {
    final todo = <(Txn, String?, Json)>[];
    for (final t in repo.allOf(tTxns).cast<Txn>()) {
      if (t.foreign) continue;
      final sent = t.sharedAs;
      if (sharable(t, book)) {
        // Pindahan dari buku bersama lain: dihapus dulu di sana.
        final from = sent?.split('|').first;
        if (from != null && from != s.id && shared.contains(from)) {
          final old = repo.books.any((b) => b.share?.id == from);
          if (old) continue;
        }
        final j = sharedJson(repo, t, s.name);
        final mark = sharedMark(s.id, j);
        if (sent != mark) todo.add((t, mark, j));
      } else if (sent != null && sent.startsWith('${s.id}|')) {
        // Dihapus, dipindah ke buku lain, atau menjadi urusan pribadi.
        todo.add((t, null, {'id': t.id, 'deleted': true}));
      }
    }
    for (var i = 0; i < todo.length; i += _batch) {
      final part = todo.sublist(i, min(i + _batch, todo.length));
      final rows = [
        for (final (t, _, j) in part)
          {
            'book_id': s.id,
            'id': t.id,
            'blob': await v.encrypt(jsonEncode(j)),
            // Tanda hapus terlihat server: batas 20.000 catatan hanya
            // menghitung yang masih ada.
            'gone': j['deleted'] == true,
          },
      ];
      core.guard();
      await _call(
        _db.from('shared_items').upsert(rows, onConflict: 'book_id,author,id'),
      );
      core.guard();
      await repo.upsertAll([
        for (final (t, mark, _) in part)
          if (repo.txn(t.id) case final live?) live..sharedAs = mark,
      ]);
    }
  }

  /// Tantangan buatan sendiri, satu baris per anggota.
  Future<void> _pushDuel(Book book, BookShare s, Vault v) async {
    final j = duelToSend(repo.live(book), s.name);
    if (j == null) return;
    final blob = await v.encrypt(jsonEncode(j));
    core.guard();
    await _call(
      _db.from('shared_items').upsert([
        {'book_id': s.id, 'id': Duel.id, 'blob': blob, 'gone': false},
      ], onConflict: 'book_id,author,id'),
    );
    core.guard();
    final live = repo.live(book);
    markDuelSent(live, j);
    await repo.upsert(live);
  }

  Future<void> _pull(Book book, BookShare s, Vault v) async {
    final was = _cursors[s.id];
    final saved = was is Map ? was['ts'] as String? : null;
    final seen = was is Map ? DateTime.tryParse('${was['at']}') : null;
    final now = DateTime.now();
    // Baris yang ditulis bersamaan bisa menyusul dengan waktu sedikit lebih
    // awal, jadi beberapa menit terakhir dibaca ulang sampai kursornya diam.
    final still =
        seen != null &&
        !seen.isAfter(now) &&
        now.difference(seen) > core.settle * 3;
    final from = saved == null || still
        ? saved
        : DateTime.parse(saved)
              .subtract(core.settle * 2)
              .toUtc()
              .toIso8601String();
    (String, String, String)? after;
    var last = saved;
    while (true) {
      var q = _db
          .from('shared_items')
          .select('id,author,blob,server_ts')
          .eq('book_id', s.id)
          .neq('author', uid);
      if (after case (final ts, final author, final id)?) {
        q = q.or(
          'server_ts.gt."$ts",'
          'and(server_ts.eq."$ts",author.gt."$author"),'
          'and(server_ts.eq."$ts",author.eq."$author",id.gt."$id")',
        );
      } else if (from != null) {
        q = still ? q.gt('server_ts', from) : q.gte('server_ts', from);
      }
      final rows = await _call(
        q
            .order('server_ts', ascending: true)
            .order('author', ascending: true)
            .order('id', ascending: true)
            .limit(_page),
      );
      core.guard();
      final got = <Txn>[];
      for (final r in rows) {
        try {
          final j = Json.from(
            jsonDecode(await v.decrypt(r['blob'] as String)) as Map,
          );
          // Isi harus milik baris itu sendiri; server tidak boleh menukarnya.
          if (j['id'] != r['id']) throw const FormatException('Id tidak cocok');
          if (r['id'] == Duel.id) {
            final live = repo.live(book);
            if (takeDuel(live, r['author'] as String, j, now)) {
              await repo.upsert(live);
            }
            continue;
          }
          final t = foreignTxn(repo, book, r['author'] as String, j);
          final have = repo.txn(t.id);
          if (have == null ? t.deleted : have.sharedAs == t.sharedAs) continue;
          // Sudah dipindah pembuatnya ke buku bersama lain.
          if (t.deleted && have?.bookId != book.id) continue;
          got.add(t);
        } catch (e) {
          debugPrint('Catatan bersama tidak bisa dibuka: ${e.runtimeType}');
        }
      }
      core.guard();
      await repo.putForeign(got);
      if (rows.isEmpty) break;
      final e = rows.last;
      after = (
        e['server_ts'] as String,
        e['author'] as String,
        e['id'] as String,
      );
      last = after.$1;
      if (rows.length < _page) break;
    }
    if (last != null && last != saved) {
      _cursors[s.id] = {'ts': last, 'at': now.toIso8601String()};
      await repo.saveSettings();
    }
  }
}

/// Server sinkron belum dipasangi skema buku bersama.
class SharedNotReady extends SyncFailure {
  const SharedNotReady()
    : super(
        'Server sinkron belum siap untuk buku bersama. Jalankan '
        'supabase/shared.sql di server dulu.',
      );
}
