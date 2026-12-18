// Integration test bot Telegram: supabase/telegram.sql + RLS + aplikasi.
//   tool/sync_test_server.sh start
//   SYNC_TEST_URL=http://localhost:3000 flutter test test/integration
// Tanpa SYNC_TEST_URL, test di berkas ini dilewati.
import 'dart:convert';
import 'dart:io';

import 'package:catatku/data/inbox_crypto.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/platform/telegram_core.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _url = Platform.environment['SYNC_TEST_URL'];
final _secret =
    Platform.environment['SYNC_TEST_JWT_SECRET'] ??
    'catatku-uji-rahasia-minimal-32-karakter!!';
const userA = '00000000-0000-4000-8000-00000000000a';
const userB = '00000000-0000-4000-8000-00000000000b';

String _b64(List<int> b) => base64Url.encode(b).replaceAll('=', '');

Future<String> jwt(Map<String, Object> claims) async {
  final header = _b64(utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})));
  final exp = DateTime.now().add(const Duration(hours: 1));
  final payload = _b64(
    utf8.encode(
      jsonEncode({...claims, 'exp': exp.millisecondsSinceEpoch ~/ 1000}),
    ),
  );
  final mac = await Hmac.sha256().calculateMac(
    utf8.encode('$header.$payload'),
    secretKey: SecretKey(utf8.encode(_secret)),
  );
  return '$header.$payload.${_b64(mac.bytes)}';
}

Future<PostgrestClient> client(Map<String, Object> claims) async =>
    PostgrestClient(
      _url!,
      headers: {'Authorization': 'Bearer ${await jwt(claims)}'},
    );

Future<PostgrestClient> asUser(String id) =>
    client({'sub': id, 'role': 'authenticated'});

void main() {
  final skip = _url == null ? 'SYNC_TEST_URL belum diisi' : null;

  test('hubungkan, kirim, proses kotak masuk, ringkasan, putus', () async {
    final service = await client({'role': 'service_role'});
    // Bersihkan sisa uji sebelumnya.
    await service.from('telegram_links').delete().not('user_id', 'is', null);
    await service.from('telegram_inbox').delete().not('id', 'is', null);
    await service.from('telegram_summary').delete().not('user_id', 'is', null);

    final repo = Repository(null);
    await seedDefaults(repo);
    final key = await InboxKey.fromVaultKey(
      base64Encode(List.generate(32, (i) => i)),
    );
    final a = TelegramCore(repo, await asUser(userA), key);
    final b = TelegramCore(Repository(null), await asUser(userB), key);

    expect(await a.link(), isNull);
    final code = await a.createCode();
    expect(code, matches(RegExp(r'^[A-HJ-NP-Z2-9]{8}$')));
    // Kode baru menggantikan yang lama.
    final code2 = await a.createCode();
    expect(
      await service.rpc(
        'telegram_redeem',
        params: {'p_code': code, 'p_chat_id': 555, 'p_name': '@a'},
      ),
      isNull,
    );
    // Pengguna biasa tidak boleh menukar kode.
    await expectLater(
      (await asUser(userB)).rpc(
        'telegram_redeem',
        params: {'p_code': code2, 'p_chat_id': 666, 'p_name': 'x'},
      ),
      throwsA(isA<PostgrestException>()),
    );
    expect(
      await service.rpc(
        'telegram_redeem',
        params: {
          'p_code': code2.toLowerCase(),
          'p_chat_id': 555,
          'p_name': '@a',
        },
      ),
      userA,
    );
    // Kode sekali pakai.
    expect(
      await service.rpc(
        'telegram_redeem',
        params: {'p_code': code2, 'p_chat_id': 555, 'p_name': '@a'},
      ),
      isNull,
    );

    final l = (await a.link())!;
    expect(
      [l.name, l.pubkey, l.summary, l.dailyHour],
      ['@a', key.publicKey, false, 20],
    );
    expect(await b.link(), isNull);

    // Pengguna tidak bisa mengubah chat_id (hanya pengaturan).
    await expectLater(
      a.update({'chat_id': 999}),
      throwsA(isA<PostgrestException>()),
    );
    await a.update({'daily_hour': 21, 'summary_enabled': true});
    expect((await a.link())!.dailyHour, 21);

    // Bot menaruh kiriman terenkripsi.
    final at = DateTime.utc(2026, 12, 8, 5).toIso8601String();
    await service.from('telegram_inbox').insert([
      {
        'user_id': userA,
        'kind': 'text',
        'blob': await InboxKey.seal(
          jsonEncode({'t': 'text', 'text': 'makan 25rb, parkir 2rb', 'at': at}),
          key.publicKey,
        ),
      },
      {
        'user_id': userA,
        'kind': 'receipt',
        'blob': await InboxKey.seal(
          jsonEncode({'t': 'receipt', 'at': at, 'caption': '', 'total': null}),
          key.publicKey,
        ),
      },
      {
        'user_id': userA,
        'kind': 'text',
        'blob': await InboxKey.seal(
          '{"t":"text","text":"x 1rb"}',
          (await InboxKey.fromVaultKey(base64Encode(List.filled(32, 1))))
              .publicKey,
        ),
      },
    ]);
    expect(await b.db.from('telegram_inbox').select(), isEmpty);

    final before = repo.txns.length;
    final res = await a.processInbox();
    expect([res.saved, res.failed, res.pending.length], [2, 1, 1]);
    expect(repo.txns.length, before + 2);
    expect(
      repo.txns.where((t) => t.extra['via'] == 'telegram').map((t) => t.amount),
      unorderedEquals([25000, 2000]),
    );
    // Tersisa: struk tanpa nominal + kiriman berkunci lain.
    expect((await a.db.from('telegram_inbox').select()).length, 2);
    // Diproses lagi (perangkat lain): tidak dobel.
    final again = await a.processInbox();
    expect(again.saved, 0);
    expect(repo.txns.length, before + 2);

    await a.savePending(res.pending.single, amount: 77000);
    expect(repo.txns.where((t) => t.amount == 77000).length, 1);
    expect((await a.db.from('telegram_inbox').select()).length, 1);

    await a.publishSummary();
    final s = await service.from('telegram_summary').select().single();
    expect(s['user_id'], userA);
    expect((s['data'] as Map)['v'], 1);
    expect(await b.db.from('telegram_summary').select(), isEmpty);
    // Pengguna B tidak bisa menimpa ringkasan A.
    await expectLater(
      b.db.from('telegram_summary').insert({
        'user_id': userA,
        'data': {'x': 1},
      }),
      throwsA(isA<PostgrestException>()),
    );

    await a.unlink();
    expect(await a.link(), isNull);
    expect(await service.from('telegram_summary').select(), isEmpty);
  }, skip: skip);

  test('kiriman baru tetap terambil walau banyak yang tertinggal', () async {
    final service = await client({'role': 'service_role'});
    await service.from('telegram_inbox').delete().not('id', 'is', null);
    final repo = Repository(null);
    await seedDefaults(repo);
    final key = await InboxKey.fromVaultKey(
      base64Encode(List.generate(32, (i) => i)),
    );
    final a = TelegramCore(repo, await asUser(userA), key);
    // 205 kiriman berkunci lama (tidak bisa dibuka) lebih dulu...
    final oldKey = await InboxKey.fromVaultKey(
      base64Encode(List.filled(32, 3)),
    );
    final stale = await InboxKey.seal(
      '{"t":"text","text":"x 1rb"}',
      oldKey.publicKey,
    );
    final t0 = DateTime.utc(2026, 12, 1);
    await service.from('telegram_inbox').insert([
      for (var i = 0; i < 205; i++)
        {
          'user_id': userA,
          'kind': 'text',
          'blob': stale,
          'created_at': t0.add(Duration(seconds: i)).toIso8601String(),
        },
    ]);
    // ...lalu satu kiriman baru yang sah.
    await service.from('telegram_inbox').insert({
      'user_id': userA,
      'kind': 'text',
      'blob': await InboxKey.seal(
        jsonEncode({
          't': 'text',
          'text': 'bakso 15rb',
          'at': t0.toIso8601String(),
        }),
        key.publicKey,
      ),
      'created_at': t0.add(const Duration(hours: 1)).toIso8601String(),
    });
    final res = await a.processInbox();
    expect([res.saved, res.failed], [1, 205]);
    expect(repo.txns.where((t) => t.amount == 15000).length, 1);
    await service.from('telegram_inbox').delete().not('id', 'is', null);
  }, skip: skip);
}
