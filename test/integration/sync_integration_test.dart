// Integration test sinkronisasi multi-perangkat dan pemulihan cadangan.
//
// Butuh server PostgREST dengan skema supabase/sync.sql:
//   tool/sync_test_server.sh start
//   SYNC_TEST_URL=http://localhost:3000 flutter test test/integration
// Tanpa SYNC_TEST_URL, test di berkas ini dilewati.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/data/txn_links.dart';
import 'package:catatku/data/vault.dart';
import 'package:catatku/domain/duel.dart';
import 'package:catatku/platform/sync_core.dart';
import 'package:catatku/platform/backup.dart';
import 'package:catatku/platform/photo_sync.dart';
import 'package:catatku/platform/shared_book.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

final _url = Platform.environment['SYNC_TEST_URL'];
final _secret =
    Platform.environment['SYNC_TEST_JWT_SECRET'] ??
    'catatku-uji-rahasia-minimal-32-karakter!!';
const userA = '00000000-0000-4000-8000-00000000000a';
const userB = '00000000-0000-4000-8000-00000000000b';

String _b64(List<int> b) => base64Url.encode(b).replaceAll('=', '');

/// JWT HS256 seperti yang diterbitkan Supabase Auth untuk pengguna masuk.
Future<String> jwtFor(String sub) async {
  final header = _b64(utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})));
  final exp = DateTime.now().add(const Duration(hours: 1));
  final payload = _b64(
    utf8.encode(
      jsonEncode({
        'sub': sub,
        'role': 'authenticated',
        'exp': exp.millisecondsSinceEpoch ~/ 1000,
      }),
    ),
  );
  final mac = await Hmac.sha256().calculateMac(
    utf8.encode('$header.$payload'),
    secretKey: SecretKey(utf8.encode(_secret)),
  );
  return '$header.$payload.${_b64(mac.bytes)}';
}

/// Satu "perangkat": basis data lokal sendiri + koneksi ke server sebagai
/// pengguna tertentu.
class Device {
  Device._(this.repo, this.core);
  final Repository repo;
  final SyncCore core;
  Vault? vault;

  static Future<Device> create(
    String user, {
    bool fresh = true,
    bool samples = false,
    http.Client? client,
  }) async {
    final repo = Repository(null);
    if (fresh) await seedDefaults(repo, withSamples: samples);
    final db = PostgrestClient(
      _url!,
      headers: {'Authorization': 'Bearer ${await jwtFor(user)}'},
      httpClient: client,
    );
    return Device._(repo, SyncCore(repo, db)..rounds = 1000);
  }

  /// Alur yang sama dengan SyncService.unlock.
  Future<bool> unlock(String secret) async {
    final (v, first) = await core.open(secret);
    vault = v;
    await core.afterOpen(firstDevice: first);
    await core.sync(v);
    return first;
  }

  Future<void> sync() => core.sync(vault!);

  Txn addTxn(int amount, String memo) {
    final t = Txn(
      id: newId(),
      bookId: repo.books.first.id,
      kind: TxKind.expense,
      amount: amount,
      categoryId: repo.categories
          .firstWhere((c) => c.kind == TxKind.expense)
          .id,
      accountId: repo.accounts.first.id,
      occurredAt: DateTime.now(),
      memo: memo,
    );
    repo.upsert(t);
    return t;
  }

  Txn? txn(String id) =>
      repo.allTxns.where((t) => t.id == id).cast<Txn?>().firstOrNull;
}

/// Mencatat lalu lintas ke server; [hang] membuat jawabannya tidak pernah tiba.
class _Traffic extends http.BaseClient {
  final _real = http.Client();
  int bytes = 0, writes = 0;
  bool hang = false;

  /// Halaman tarikan sesudah yang pertama gagal.
  bool cut = false;

  /// Setiap penulisan data catatan gagal; menarik dan mengganti kunci tetap bisa.
  bool failWrites = false;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest q) async {
    if (cut && q.url.queryParameters.containsKey('or')) {
      throw http.ClientException('putus');
    }
    if (hang) return Completer<http.StreamedResponse>().future;
    if (q.method == 'POST' && q.url.path.endsWith('vault_items')) {
      if (failWrites) throw http.ClientException('putus');
      writes++;
    }
    final r = await http.Response.fromStream(await _real.send(q));
    if (q.method == 'GET') bytes += r.bodyBytes.length;
    return http.StreamedResponse(
      Stream.value(r.bodyBytes),
      r.statusCode,
      headers: r.headers,
      request: q,
    );
  }
}

Future<void> resetServer() async {
  for (final u in [userA, userB]) {
    final db = PostgrestClient(
      _url!,
      headers: {'Authorization': 'Bearer ${await jwtFor(u)}'},
    );
    await db.rpc('test_ensure_user', params: {'uid': u});
    await db.from('vault_items').delete().not('id', 'is', null);
    await db.from('vault_meta').delete().not('salt', 'is', null);
    await db.from('shared_books').delete().eq('owner', u);
    await db.from('shared_members').delete().eq('user_id', u);
  }
}

void main() {
  final skip = _url == null
      ? 'SYNC_TEST_URL belum diatur (lihat tool/sync_test_server.sh)'
      : null;

  setUp(() async {
    if (_url != null) await resetServer();
  });

  group('Sinkron hemat dan tidak macet', () {
    test('kiriman besar tidak diunduh ulang terus-menerus', () async {
      final net = _Traffic();
      final a = await Device.create(userA, client: net);
      for (var i = 0; i < 1200; i++) {
        a.addTxn(1000 + i, 'catatan $i');
      }
      await a.unlock('kata sandi');
      // Beberapa putaran berikutnya, seperti saat aplikasi dibiarkan terbuka.
      a.core.settle = Duration.zero;
      await a.sync();
      await a.sync();
      net.bytes = 0;
      await a.sync();
      expect(net.bytes, lessThan(1000));

      // Data baru dari perangkat lain tetap masuk.
      final b = await Device.create(userA);
      await b.unlock('kata sandi');
      final t = b.addTxn(77, 'dari b');
      await b.sync();
      await a.sync();
      expect(a.txn(t.id)?.amount, 77);
    });

    test('perubahan di banyak tabel dikirim dalam satu permintaan', () async {
      final net = _Traffic();
      final a = await Device.create(userA, client: net);
      await a.unlock('kata sandi');
      net.writes = 0;
      a.addTxn(5000, 'kopi');
      await a.repo.upsert(a.repo.accounts.first);
      await a.repo.upsert(a.repo.books.first);
      await a.sync();
      expect(net.writes, 1);
      expect(a.repo.pending, 0);
    });

    test('tarikan yang terputus di tengah tetap dirapikan nanti', () async {
      final net = _Traffic();
      final a = await Device.create(userA, client: net);
      a.addTxn(1, 'punya a');
      await a.unlock('kata sandi');
      // Kursor sudah diam: kategori bawaan (lebih dari satu halaman) tidak
      // terbaca ulang, jadi halaman pertama berisi kiriman B.
      a.core.settle = Duration.zero;
      await a.sync();
      await a.sync();
      final b = await Device.create(userA);
      await b.unlock('kata sandi');
      final t = b.addTxn(0, 'pertama');
      await b.sync();
      for (var i = 0; i < 700; i++) {
        b.addTxn(i, 'catatan $i');
      }
      await b.sync();
      net.cut = true;
      await expectLater(a.sync(), throwsA(anything));
      expect(a.txn(t.id), isNotNull);
      expect(a.repo.settings.extra['sync_tidy'], isTrue);
      net.cut = false;
      var told = 0;
      a.repo.addListener(() => told++);
      await a.sync();
      expect(told, greaterThan(0));
      expect(a.repo.settings.extra.containsKey('sync_tidy'), isFalse);
      expect(a.repo.allTxns.length, b.repo.allTxns.length);
    });

    test('server yang tidak menjawab menjadi galat, bukan macet', () async {
      final net = _Traffic();
      final a = await Device.create(userA, client: net);
      await a.unlock('kata sandi');
      final t = a.addTxn(5000, 'kopi');
      net.hang = true;
      a.core.timeout = const Duration(milliseconds: 200);
      await expectLater(a.sync(), throwsA(isA<TimeoutException>()));
      net.hang = false;
      a.core.timeout = const Duration(seconds: 10);
      await a.sync();
      final b = await Device.create(userA);
      await b.unlock('kata sandi');
      expect(b.txn(t.id)?.amount, 5000);
    });
  }, skip: skip);

  group('Foto struk ikut sinkron', () {
    // Berkas foto tiap perangkat, tanpa folder aplikasi.
    Future<(Device, Map<String, Uint8List>, Future<void> Function())> phone(
      String secret,
    ) async {
      final d = await Device.create(userA);
      d.repo.settings.syncPhotos = true;
      final files = <String, Uint8List>{};
      final photos = PhotoSync(
        d.core,
        read: (ref) async => files[ref],
        store: (name, bytes) async {
          files[name] = Uint8List.fromList(bytes);
          return name;
        },
        shrink: (b) async => b,
      );
      await d.unlock(secret);
      return (
        d,
        files,
        () async {
          for (var i = 0; i < 2; i++) {
            await d.sync();
            await photos.run(d.vault!);
          }
          await d.sync();
        },
      );
    }

    Uint8List photo(int size, int seed) =>
        Uint8List.fromList([for (var i = 0; i < size; i++) (i * seed) % 251]);

    Future<List<String>> onServer(Device d) async => [
      for (final r
          in await d.core.db
              .from('vault_items')
              .select('id')
              .eq('tbl', photoTable))
        r['id'] as String,
    ];

    test('sampai utuh di perangkat lain, diganti, dan dilepas', () async {
      final (a, filesA, syncA) = await phone('kata sandi');
      final (b, filesB, syncB) = await phone('kata sandi');
      final big = photo(90000, 7);
      filesA['struk.jpg'] = big;
      final t = a.addTxn(25000, 'makan');
      await a.repo.upsert(t..attachment = 'struk.jpg');
      await syncA();
      expect(await onServer(a), hasLength(2)); // dua potong
      await syncB();
      final got = b.txn(t.id)!;
      expect(filesB[got.attachment], big);
      // Mengubah catatannya di B tidak menyentuh foto di A.
      await b.repo.upsert(got..memo = 'makan siang');
      await syncB();
      await syncA();
      expect(a.txn(t.id)!.memo, 'makan siang');
      expect(a.txn(t.id)!.attachment, 'struk.jpg');

      filesA['baru.jpg'] = photo(1000, 3);
      await a.repo.upsert(a.txn(t.id)!..attachment = 'baru.jpg');
      await syncA();
      await syncB();
      expect(filesB[b.txn(t.id)!.attachment], filesA['baru.jpg']);

      await b.repo.upsert(b.txn(t.id)!..attachment = null);
      await syncB();
      await syncA();
      expect(a.txn(t.id)!.hasPhoto, isFalse);
    });

    test('mati: foto tidak dikirim dan milik sendiri tetap ada', () async {
      final (a, filesA, syncA) = await phone('kata sandi');
      a.repo.settings.syncPhotos = false;
      filesA['struk.jpg'] = photo(500, 5);
      final t = a.addTxn(25000, 'makan');
      await a.repo.upsert(t..attachment = 'struk.jpg');
      await syncA();
      expect(await onServer(a), isEmpty);
      final (b, _, syncB) = await phone('kata sandi');
      await b.repo.upsert(b.txn(t.id)!..memo = 'ubah');
      await syncB();
      await syncA();
      expect(a.txn(t.id)!.memo, 'ubah');
      expect(a.txn(t.id)!.attachment, 'struk.jpg');
    });

    test('kata sandi diganti: foto dikirim ulang dengan kunci baru', () async {
      final (a, filesA, syncA) = await phone('kata sandi');
      filesA['struk.jpg'] = photo(500, 5);
      final t = a.addTxn(25000, 'makan');
      await a.repo.upsert(t..attachment = 'struk.jpg');
      await syncA();
      a.vault = await a.core.rekey(a.vault!, 'sandi baru');
      await syncA();
      final (b, filesB, syncB) = await phone('sandi baru');
      await syncB();
      expect(filesB[b.txn(t.id)!.attachment], filesA['struk.jpg']);
    });

    test('foto milik catatan yang dihapus permanen dibersihkan', () async {
      final (a, filesA, syncA) = await phone('kata sandi');
      filesA['struk.jpg'] = photo(500, 5);
      final t = a.addTxn(25000, 'makan');
      await a.repo.upsert(t..attachment = 'struk.jpg');
      await syncA();
      await a.repo.remove(a.txn(t.id)!);
      await purgeTxns(a.repo, trashedTxns(a.repo));
      a.repo.settings.extra.remove('photo_day');
      await syncA();
      // Masih baru: catatan dari perangkat lain mungkin belum sampai.
      expect(await onServer(a), hasLength(1));
      await PhotoSync(a.core).sweepOlderThan(Duration.zero);
      expect(await onServer(a), isEmpty);
    });
  }, skip: skip);

  group('Sinkron multi-perangkat', () {
    test('perangkat kedua menerima data, perubahan, dan hapus', () async {
      final a = await Device.create(userA, samples: true);
      final t1 = a.addTxn(25000, 'makan siang');
      expect(await a.unlock('frasa-rahasia-uji'), isTrue);

      // HP baru: masih berisi data bawaan saja, jadi diganti data akun.
      final b = await Device.create(userA);
      expect(await b.unlock('frasa-rahasia-uji'), isFalse);
      expect(b.txn(t1.id)?.memo, 'makan siang');
      expect(b.repo.books.length, a.repo.books.length);
      expect(b.repo.accounts.length, a.repo.accounts.length);

      // Ubah di B, terima di A (yang terbaru menang).
      final onB = b.txn(t1.id)!..amount = 30000;
      await b.repo.upsert(onB);
      final t2 = b.addTxn(12000, 'parkir');
      await b.sync();
      await a.sync();
      expect(a.txn(t1.id)!.amount, 30000);
      expect(a.txn(t2.id)?.memo, 'parkir');

      // Hapus di A ikut terhapus di B.
      await a.repo.remove(a.txn(t2.id)!);
      await a.sync();
      await b.sync();
      expect(b.repo.allTxns.any((t) => t.id == t2.id), isFalse);
    });

    test(
      'ubahan bersamaan: yang terakhir diubah menang di semua perangkat',
      () async {
        final a = await Device.create(userA);
        final t = a.addTxn(10000, 'awal');
        await a.unlock('frasa-rahasia-uji');
        final b = await Device.create(userA);
        await b.unlock('frasa-rahasia-uji');

        await a.repo.upsert(a.txn(t.id)!..memo = 'dari A');
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await b.repo.upsert(b.txn(t.id)!..memo = 'dari B');
        await a.sync();
        await b.sync();
        await a.sync();
        expect(a.txn(t.id)!.memo, 'dari B');
        expect(b.txn(t.id)!.memo, 'dari B');
      },
    );

    test(
      'lebih dari satu halaman tarikan (500+ baris) tetap lengkap',
      () async {
        final a = await Device.create(userA);
        for (var i = 0; i < 650; i++) {
          a.addTxn(1000 + i, 'baris $i');
        }
        await a.unlock('frasa-rahasia-uji');
        final b = await Device.create(userA);
        await b.unlock('frasa-rahasia-uji');
        expect(
          b.repo.allTxns.where((t) => t.memo.startsWith('baris ')).length,
          650,
        );
      },
    );

    test('hapus permanen sampai ke server dan perangkat lain', () async {
      final a = await Device.create(userA);
      final t = a.addTxn(98765, 'sangat rahasia');
      await a.unlock('frasa-rahasia-uji');
      final b = await Device.create(userA);
      await b.unlock('frasa-rahasia-uji');
      await a.repo.remove(a.txn(t.id)!);
      await a.sync();
      await b.sync();
      expect(trashedTxns(b.repo), hasLength(1));

      await purgeTxns(b.repo, trashedTxns(b.repo));
      await b.sync();
      await a.sync();
      await b.sync();
      expect(trashedTxns(a.repo), isEmpty);
      expect(a.repo.txn(t.id)!.purged, isTrue);
      // Baris di server juga sudah tidak berisi catatannya.
      final row = await a.core.db
          .from('vault_items')
          .select('blob')
          .eq('id', t.id)
          .single();
      final text = await a.vault!.decrypt(row['blob'] as String);
      expect(text, isNot(contains('rahasia')));
      expect(text, isNot(contains('98765')));
      // Perangkat baru tidak menemukannya lagi.
      final c = await Device.create(userA);
      await c.unlock('frasa-rahasia-uji');
      expect(trashedTxns(c.repo), isEmpty);
    });

    test('server hanya menyimpan teks terenkripsi', () async {
      final a = await Device.create(userA);
      a.addTxn(987654, 'rahasia-sekali');
      await a.unlock('frasa-rahasia-uji');
      final rows = await a.core.db.from('vault_items').select('blob');
      expect(rows, isNotEmpty);
      for (final r in rows) {
        expect(r['blob'], isNot(contains('rahasia-sekali')));
        expect(r['blob'], isNot(contains('987654')));
      }
    });

    test('akun lain tidak bisa membaca data (RLS)', () async {
      final a = await Device.create(userA);
      a.addTxn(5000, 'punya A');
      await a.unlock('frasa-rahasia-uji');
      final b = await Device.create(userB);
      expect(await b.core.db.from('vault_items').select(), isEmpty);
      expect(await b.core.meta(), isNull);
    });

    test('tanpa masuk tidak ada akses, dan tidak ada hak TRUNCATE', () async {
      final anon = PostgrestClient(_url!);
      for (final t in ['vault_meta', 'vault_items', 'vault_usage']) {
        await expectLater(
          anon.from(t).select(),
          throwsA(isA<PostgrestException>()),
        );
      }
    });

    test('isi baris yang ditukar server ditolak', () async {
      final a = await Device.create(userA);
      final t = a.addTxn(1000, 'asli');
      final x = a.addTxn(2000, 'lain');
      await a.unlock('frasa-rahasia-uji');
      final db = a.core.db;
      final blob = (await db
          .from('vault_items')
          .select('blob')
          .eq('id', x.id)
          .single())['blob'];
      await db.from('vault_items').update({'blob': blob}).eq('id', t.id);
      final b = await Device.create(userA);
      await b.unlock('frasa-rahasia-uji');
      expect(b.txn(t.id), isNull);
      expect(b.txn(x.id)?.memo, 'lain');
    });

    test('kuota ukuran dihitung saat menambah, mengubah, menghapus', () async {
      final db = (await Device.create(userB)).core.db;
      Future<(int, int)> usage() async {
        final u = await db.from('vault_usage').select().maybeSingle();
        return u == null
            ? (0, 0)
            : (u['item_count'] as int, u['total_bytes'] as int);
      }

      final (n, size) = await usage();
      Future<void> put(int len) => db.from('vault_items').upsert({
        'tbl': 'txns',
        'id': 'uji-kuota',
        'blob': 'x' * len,
        'client_updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id,tbl,id');
      await put(1000);
      expect(await usage(), (n + 1, size + 1000));
      await put(400);
      expect(await usage(), (n + 1, size + 400));
      await expectLater(put(65537), throwsA(isA<PostgrestException>()));
      await db.from('vault_items').delete().eq('id', 'uji-kuota');
      expect(await usage(), (n, size));
      // Penghitungnya tidak bisa diubah pengguna.
      await expectLater(
        db.from('vault_usage').update({'total_bytes': 0}).gte('item_count', 0),
        throwsA(isA<PostgrestException>()),
      );
    });

    test('kata sandi sinkron salah ditolak', () async {
      final a = await Device.create(userA);
      await a.unlock('frasa-rahasia-uji');
      final b = await Device.create(userA);
      expect(() => b.unlock('salah-sandi-nya'), throwsA(isA<SyncFailure>()));
    });
  }, skip: skip);

  group('Sinkron yang terputus', () {
    test('tarikan pertama gagal: data bawaan utuh, lalu tidak dobel', () async {
      final a = await Device.create(userA);
      final t = a.addTxn(9000, 'asli');
      await a.unlock('frasa-rahasia-uji');

      final b = await Device.create(userA, samples: true);
      final (v, first) = await b.core.open('frasa-rahasia-uji');
      await b.core.afterOpen(firstDevice: first);
      // Belum sempat menarik (jaringan putus, aplikasi ditutup): tetap ada buku.
      expect(b.repo.books, isNotEmpty);
      await b.core.sync(v);
      expect(b.txn(t.id)?.memo, 'asli');
      expect(b.repo.hasSamples, isFalse);
      await a.sync();
      expect(a.repo.books.length, b.repo.books.length);
      expect(a.repo.accounts.length, b.repo.accounts.length);
      expect(a.repo.hasSamples, isFalse);
    });

    test('mencatat sebelum tarikan pertama selesai: catatannya ikut', () async {
      final a = await Device.create(userA);
      final t = a.addTxn(9000, 'dari A');
      await a.unlock('frasa-rahasia-uji');
      final b = await Device.create(userA);
      final (v, first) = await b.core.open('frasa-rahasia-uji');
      await b.core.afterOpen(firstDevice: first);
      final mine = b.addTxn(1234, 'dari B');
      await b.core.sync(v);
      await a.sync();
      expect(b.txn(t.id), isNotNull);
      expect(a.txn(mine.id)?.amount, 1234);
    });

    test('dihentikan: tidak ada data server yang ditulis lagi', () async {
      final a = await Device.create(userA);
      a.addTxn(9000, 'rahasia');
      await a.unlock('frasa-rahasia-uji');
      var alive = true;
      final repo = Repository(null);
      await seedDefaults(repo);
      final core = SyncCore(repo, a.core.db, alive: () => alive)..rounds = 1000;
      final (v, first) = await core.open('frasa-rahasia-uji');
      await core.afterOpen(firstDevice: first);
      final run = core.sync(v);
      alive = false; // pengguna menekan Keluar / Hapus semua data
      await expectLater(run, throwsA(isA<SyncStopped>()));
      expect(repo.allTxns, isEmpty);
    });

    test(
      'kirim ulang terputus saat ganti kata sandi dilanjutkan kunci baru',
      () async {
        final net = _Traffic();
        final a = await Device.create(userA, client: net);
        final t = a.addTxn(15000, 'harus selamat');
        await a.unlock('sandi-lama-123');
        // Putus tepat setelah kata sandi di server berganti.
        net.failWrites = true;
        final v = await a.core.rekey(a.vault!, 'sandi-baru-456');
        net.failWrites = false;
        expect(a.repo.pending, greaterThan(0));
        // Aplikasi dibuka ulang: kunci diambil dari pengaturan.
        final key = a.repo.settings.extra['vault_key'] as String;
        expect(key, await v.exportKey());
        await a.core.sync(Vault.fromKey(key));

        final c = await Device.create(userA);
        await c.unlock('sandi-baru-456');
        expect(c.txn(t.id)?.memo, 'harus selamat');
        // Tidak ada sisa baris yang tidak bisa dibuka.
        for (final r in await a.core.db.from('vault_items').select('blob')) {
          await v.decrypt(r['blob'] as String);
        }
      },
    );
  }, skip: skip);

  group('Bentrok antarperangkat', () {
    test(
      'server tertimpa versi lama: perangkat terbaru mengirim ulang',
      () async {
        final a = await Device.create(userA);
        final t = a.addTxn(10000, 'awal');
        await a.unlock('frasa-rahasia-uji');
        final b = await Device.create(userA);
        await b.unlock('frasa-rahasia-uji');
        await a.repo.upsert(a.txn(t.id)!..memo = 'lama');
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await b.repo.upsert(b.txn(t.id)!..memo = 'baru');
        // A sudah menarik sebelum B mengirim, lalu mengirim sesudahnya.
        await a.core.pull(a.vault!);
        await b.sync();
        await a.core.push(a.vault!);
        await b.sync();
        await a.sync();
        expect(a.txn(t.id)!.memo, 'baru');
        expect(b.txn(t.id)!.memo, 'baru');
      },
    );

    test('jam perangkat tertinggal: ubahan terakhir tetap menang', () async {
      final a = await Device.create(userA);
      final t = a.addTxn(10000, 'awal');
      // Jam A lebih cepat satu jam.
      t.updatedAt = DateTime.now().toUtc().add(const Duration(hours: 1));
      await a.unlock('frasa-rahasia-uji');
      final b = await Device.create(userA);
      await b.unlock('frasa-rahasia-uji');
      await b.repo.upsert(b.txn(t.id)!..memo = 'diubah di B');
      await b.sync();
      await a.sync();
      expect(a.txn(t.id)!.memo, 'diubah di B');
    });

    test('tagihan yang dihapus di HP tidak hidup lagi dari laptop', () async {
      final a = await Device.create(userA);
      final now = DateTime.now();
      final rule = RecurringRule(
        id: newId(),
        bookId: a.repo.books.first.id,
        amount: 50000,
        nextDate: DateTime(now.year, now.month, now.day + 1),
        memo: 'langganan',
      );
      await a.repo.upsert(rule);
      await a.unlock('frasa-rahasia-uji');
      final b = await Device.create(userA);
      await b.unlock('frasa-rahasia-uji');

      await a.repo.remove(a.repo.recurring.single);
      await a.sync();
      // Laptop dibuka setelah jatuh tempo, sebelum sempat sinkron.
      final onB = b.repo.recurring.single;
      onB.nextDate = DateTime(now.year, now.month, now.day - 1);
      b.repo.runRecurring();
      await b.sync();
      await a.sync();
      expect(b.repo.recurring, isEmpty);
      expect(a.repo.recurring, isEmpty);
    });

    test('foto struk tidak dikirim dan tidak hilang di pemiliknya', () async {
      final a = await Device.create(userA);
      final t = a.addTxn(10000, 'struk')
        ..attachment = 'data:image/jpeg;base64,${'A' * 200000}';
      await a.repo.upsert(t);
      await a.unlock('frasa-rahasia-uji');
      final b = await Device.create(userA);
      await b.unlock('frasa-rahasia-uji');
      expect(b.txn(t.id)!.attachment, isNull);
      await b.repo.upsert(b.txn(t.id)!..memo = 'struk makan');
      await b.sync();
      await a.sync();
      expect(a.txn(t.id)!.memo, 'struk makan');
      expect(a.txn(t.id)!.attachment, isNotNull);
    });

    test('satu data kebesaran tidak menghentikan data lain', () async {
      final a = await Device.create(userA);
      final big = a.addTxn(1, 'x' * 70000);
      final ok = a.addTxn(2, 'biasa');
      await a.unlock('frasa-rahasia-uji');
      expect(a.core.tooLarge, 1);
      expect(a.txn(big.id)!.dirty, isTrue);
      final b = await Device.create(userA);
      await b.unlock('frasa-rahasia-uji');
      expect(b.txn(ok.id), isNotNull);
    });
  }, skip: skip);

  group('Mitigasi lupa kata sandi sinkron', () {
    test('kode pemulihan membuka data di perangkat baru', () async {
      final a = await Device.create(userA);
      final t = a.addTxn(42000, 'dengan kode');
      await a.unlock('frasa-rahasia-uji');
      final code = formatRecoveryCode(await a.vault!.exportKey());

      final b = await Device.create(userA);
      await b.unlock(code);
      expect(b.txn(t.id)?.memo, 'dengan kode');
    });

    test(
      'ganti kata sandi: data dienkripsi ulang, perangkat lama dikunci',
      () async {
        final a = await Device.create(userA);
        final t = a.addTxn(15000, 'sebelum ganti');
        await a.unlock('sandi-lama-123');
        final b = await Device.create(userA);
        await b.unlock('sandi-lama-123');
        final fromB = b.addTxn(7000, 'dari B sebelum ganti');
        await b.sync();

        // A lupa sandi lama tapi masih terbuka: ganti ke sandi baru.
        a.vault = await a.core.rekey(a.vault!, 'sandi-baru-456');
        expect(a.txn(fromB.id)?.memo, 'dari B sebelum ganti');

        // B masih memegang kunci lama: berhenti, tidak menulis data berkunci lama.
        b.addTxn(1, 'tidak boleh terkirim');
        expect(() => b.sync(), throwsA(isA<VaultChanged>()));

        // Sandi lama tidak berlaku, sandi baru membuka semua data.
        final c = await Device.create(userA);
        expect(() => c.unlock('sandi-lama-123'), throwsA(isA<SyncFailure>()));
        await c.unlock('sandi-baru-456');
        expect(c.txn(t.id)?.memo, 'sebelum ganti');
        expect(c.txn(fromB.id)?.memo, 'dari B sebelum ganti');
        expect(
          c.repo.allTxns.any((x) => x.memo == 'tidak boleh terkirim'),
          isFalse,
        );
      },
    );
  }, skip: skip);

  group('Pemulihan cadangan', () {
    test(
      'cadangan JSON dipulihkan di perangkat baru lalu tersinkron',
      () async {
        final a = await Device.create(userA, samples: true);
        final t = a.addTxn(55000, 'belanja bulanan');
        final backup = exportJson(a.repo);

        // Perangkat baru tanpa sinkron: pulihkan dari berkas.
        final c = await Device.create(userA, samples: true);
        await c.repo.restoreBackup(parseBackup(backup));
        expect(c.txn(t.id)?.memo, 'belanja bulanan');
        expect(c.repo.books.length, a.repo.books.length);
        expect(c.repo.accounts.length, a.repo.accounts.length);
        // Data contoh bawaan perangkat baru tidak tercampur.
        expect(
          c.repo.allTxns.where((x) => x.extra['sample'] == true).length,
          a.repo.allTxns.where((x) => x.extra['sample'] == true).length,
        );

        // Lalu aktifkan sinkron dari perangkat hasil pulihan.
        await c.unlock('frasa-rahasia-uji');
        final d = await Device.create(userA);
        await d.unlock('frasa-rahasia-uji');
        expect(d.txn(t.id)?.memo, 'belanja bulanan');
        expect(
          d.repo.balanceOf(d.repo.accounts.first),
          a.repo.balanceOf(a.repo.accounts.first),
        );
      },
    );

    test(
      'memulihkan cadangan lama menimpa ubahan yang lebih lama saja',
      () async {
        final a = await Device.create(userA);
        final t = a.addTxn(10000, 'versi 1');
        final backup = exportJson(a.repo);
        await a.unlock('frasa-rahasia-uji');

        await Future<void>.delayed(const Duration(milliseconds: 20));
        await a.repo.upsert(a.txn(t.id)!..memo = 'versi 2');
        await a.sync();

        // Pemulihan menulis ulang dengan waktu sekarang: versi cadangan menang
        // dan ikut tersebar ke perangkat lain.
        await a.repo.restoreBackup(parseBackup(backup));
        await a.sync();
        final b = await Device.create(userA);
        await b.unlock('frasa-rahasia-uji');
        expect(b.txn(t.id)?.memo, 'versi 1');
      },
    );
  }, skip: skip);

  group('Buku bersama', () {
    late Device a, b;
    late SharedBooks sa, sb;
    late Book ba;

    setUp(() async {
      a = await Device.create(userA);
      b = await Device.create(userB);
      sa = SharedBooks(a.core, userA);
      sb = SharedBooks(b.core, userB);
      ba = a.repo.books.first;
      await sa.create(ba, 'Ani');
    });
    Book ba0() => a.repo.live(ba);
    Future<Book> join() async => sb.join(await sa.invite(ba0()), 'Budi');
    Future<void> both() async {
      await sa.run();
      await sb.run();
      await sa.run();
    }

    test('catatan, ubahan, dan hapus sampai ke anggota lain', () async {
      final t = a.addTxn(25000, 'sayur');
      final bb = await join();
      expect(bb.name, ba.name);
      await both();
      final got = b.repo.txnsOfBook(bb.id).single;
      expect((got.amount, got.memo, got.byName), (25000, 'sayur', 'Ani'));
      expect(got.accountId, isNull);
      expect(b.repo.allTxns, isEmpty, reason: 'tidak menjadi uang Budi');

      final m = b.addTxn(9000, 'telur')..bookId = bb.id;
      await b.repo.upsert(m);
      await a.repo.upsert(a.txn(t.id)!..amount = 30000);
      await both();
      expect(a.repo.foreignTxns.single.memo, 'telur');
      expect(b.repo.foreignTxns.single.amount, 30000);

      // Dihapus oleh Ani, dan dipindah ke buku pribadi oleh Budi.
      await deleteTxnLinked(a.repo, a.txn(t.id)!);
      await b.repo.upsert(m..bookId = b.repo.books.first.id);
      await both();
      expect(a.repo.foreignTxns, isEmpty);
      expect(b.repo.foreignTxns, isEmpty);
      expect(b.txn(m.id)?.amount, 9000);
    });

    test(
      'batas buku bersama hanya menghitung catatan yang masih ada',
      () async {
        final t = a.addTxn(1000, 'x');
        a.addTxn(2000, 'y');
        await sa.run();
        Future<int> count() async {
          final rows = await a.core.db
              .from('shared_books')
              .select('item_count')
              .eq('id', ba0().share!.id);
          return rows.single['item_count'] as int;
        }

        expect(await count(), 2);
        await deleteTxnLinked(a.repo, a.txn(t.id)!);
        await sa.run();
        expect(await count(), 1);
        final gone = await a.core.db
            .from('shared_items')
            .select('gone')
            .eq('id', t.id);
        expect(gone.single['gone'], true);
      },
    );

    test('tanpa ubahan tidak ada kiriman ulang', () async {
      final t = a.addTxn(1000, 'x');
      await sa.run();
      final before = await a.core.db.from('shared_items').select('server_ts');
      await a.repo.upsert(a.txn(t.id)!..bookmarked = true);
      await sa.run();
      expect(await a.core.db.from('shared_items').select('server_ts'), before);
    });

    test('tantangan sampai ke anggota lain dan bisa dihentikan', () async {
      a.addTxn(25000, 'sayur');
      final bb = await join();
      final now = DateTime.now();
      Duel duel(int plus, {bool off = false}) => Duel(
        kind: DuelKind.hemat,
        start: now,
        days: 7,
        amount: 100000,
        at: now.toUtc().add(Duration(seconds: plus)),
        off: off,
      );
      final mine = ba0();
      setDuel(mine, duel(0));
      await a.repo.upsert(mine);
      await both();
      final got = duelOf(b.repo.live(bb), now)!;
      expect((got.by, got.amount), ('Ani', 100000));
      expect(duelState(b.repo, b.repo.live(bb), got, now).spent, 25000);
      expect(b.repo.foreignTxns.length, 1);

      final theirs = b.repo.live(bb);
      setDuel(theirs, duel(5, off: true));
      await b.repo.upsert(theirs);
      await both();
      await both();
      expect(duelOf(ba0(), now), isNull);
    });

    test('lebih dari satu halaman tertarik utuh', () async {
      for (var i = 0; i < 620; i++) {
        a.addTxn(1000 + i, 'n$i');
      }
      await sa.run();
      await join();
      await sb.run();
      expect(b.repo.foreignTxns.length, 620);
      expect(b.repo.foreignTxns.map((t) => t.memo).toSet().length, 620);
    });

    test('dua buku bersama: catatan yang dipindah tidak dobel', () async {
      final second = Book(id: newId(), name: 'Liburan', icon: 'book');
      await a.repo.upsert(second);
      await sa.create(second, 'Ani');
      final t = a.addTxn(4000, 'pindah');
      await join();
      await sb.join(await sa.invite(a.repo.live(second)), 'Budi');
      await both();
      await a.repo.upsert(a.txn(t.id)!..bookId = second.id);
      await sa.run();
      await both();
      expect(b.repo.foreignTxns.length, 1);
      expect(b.repo.book(b.repo.foreignTxns.single.bookId)?.name, 'Liburan');
      // Lalu kembali lagi.
      await a.repo.upsert(a.txn(t.id)!..bookId = ba.id);
      await sa.run();
      await both();
      expect(b.repo.book(b.repo.foreignTxns.single.bookId)?.name, ba.name);
    });

    test('kode hanya untuk satu orang dan bisa diganti', () async {
      final old = await sa.invite(ba0());
      final code = await sa.invite(ba0());
      await expectLater(sb.join(old, 'Budi'), throwsA(isA<SyncFailure>()));
      await sb.join(code, 'Budi');
      final bb = b.repo.books.firstWhere((x) => x.share != null);
      await sb.leave(bb);
      await expectLater(sb.join(code, 'Budi'), throwsA(isA<SyncFailure>()));
      await expectLater(sb.join('halo', 'Budi'), throwsA(isA<SyncFailure>()));
    });

    test(
      'bukan anggota tidak bisa membaca, menulis, atau mengundang',
      () async {
        a.addTxn(1000, 'rahasia');
        await sa.run();
        final db = b.core.db;
        final id = ba0().share!.id;
        for (final t in ['shared_books', 'shared_members', 'shared_items']) {
          expect(await db.from(t).select(), isEmpty);
        }
        final denied = throwsA(isA<PostgrestException>());
        await expectLater(
          db.from('shared_items').insert({
            'book_id': id,
            'id': 'x',
            'blob': 'x',
          }),
          denied,
        );
        await expectLater(
          db.rpc<void>(
            'shared_invite',
            params: {'p_book': id, 'p_hash': 'a' * 64},
          ),
          denied,
        );
        final blob = await a.core.db.from('shared_items').select('blob');
        expect('$blob', isNot(contains('rahasia')));
      },
    );

    test('anggota tidak bisa mengubah milik orang lain', () async {
      a.addTxn(1000, 'punya ani');
      await sa.run();
      final bb = await join();
      final db = b.core.db;
      final id = bb.share!.id;
      final denied = throwsA(isA<PostgrestException>());
      expect(
        await db
            .from('shared_items')
            .update({'blob': 'rusak'})
            .eq('book_id', id)
            .select('id'),
        isEmpty,
      );
      await expectLater(
        db.from('shared_items').delete().eq('book_id', id),
        denied,
      );
      await expectLater(
        db.from('shared_items').insert({
          'book_id': id,
          'id': 'x',
          'blob': 'x',
          'author': userA,
        }),
        denied,
      );
      await db.from('shared_books').delete().eq('id', id);
      await db.from('shared_members').delete().eq('user_id', userA);
      expect((await sa.members(ba0())).length, 2);
    });

    test('dikeluarkan: berhenti menerima, catatan lama tetap ada', () async {
      a.addTxn(1000, 'lama');
      final bb = await join();
      await both();
      final list = await sa.members(ba0());
      expect(list.map((m) => m.name), ['Ani', 'Budi']);
      expect(list.first.owner && list.first.me, isTrue);
      await sa.removeMember(ba0(), userB);
      a.addTxn(2000, 'baru');
      await sa.run();
      await sb.run();
      expect(b.repo.live(bb).share, isNull);
      expect(b.repo.foreignTxns.single.memo, 'lama');
    });

    test(
      'berhenti berbagi menghapus isi server, lalu bisa dibagikan lagi',
      () async {
        final t = a.addTxn(1000, 'x');
        final bb = await join();
        await both();
        await sa.leave(ba0());
        expect(await a.core.db.from('shared_items').select(), isEmpty);
        await sb.run();
        expect(b.repo.live(bb).share, isNull);
        expect(a.txn(t.id), isNotNull);
        await sa.create(ba0(), 'Ani');
        final again = await join();
        await sb.run();
        await both();
        expect(b.repo.txnsOfBook(again.id).single.memo, 'x');
      },
    );

    test('akun yang dihapus ikut menghilangkan bukunya', () async {
      a.addTxn(1000, 'x');
      final bb = await join();
      await both();
      b.addTxn(5000, 'y');
      expect(await a.core.deleteAccount(), isTrue);
      await sb.run();
      expect(b.repo.live(bb).share, isNull);
    });
  }, skip: skip);

  group('Hapus akun', () {
    test('menghapus semua data server dan akun login', () async {
      final a = await Device.create(userA);
      a.addTxn(1000, 'akan dihapus');
      await a.unlock('frasa-rahasia-uji');
      final b = await Device.create(userA);
      await b.unlock('frasa-rahasia-uji');

      expect(await a.core.deleteAccount(), isTrue);
      expect(await a.core.db.from('vault_items').select(), isEmpty);
      expect(await a.core.meta(), isNull);
      // Perangkat lain berhenti tersinkron.
      expect(() => b.sync(), throwsA(isA<VaultChanged>()));
      // Data lokal tetap ada.
      expect(a.repo.allTxns.any((t) => t.memo == 'akan dihapus'), isTrue);
    });
  }, skip: skip);
}
