// Fitur v1.78 paket 4: rangkaian di widget, ikon dan tombol cepat Android, dan
// tantangan di buku bersama.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/vault.dart';
import 'package:catatku/domain/duel.dart';
import 'package:catatku/domain/family.dart';
import 'package:catatku/domain/game.dart';
import 'package:catatku/platform/device.dart';
import 'package:catatku/platform/shared_book.dart';
import 'package:catatku/platform/sync_core.dart';
import 'package:catatku/ui/sheets/device_sheet.dart';
import 'package:catatku/ui/sheets/duel_card.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestClient;

const _id = '6f1c2d8e-1b7a-4c0e-9f51-0a8f2b7c9d10';
final _key = 'A' * 43 + '=';

Future<Repository> _repo(String name) async {
  final r = await Repository.open(
    () => newDatabaseFactoryMemory().openDatabase('t.db'),
  );
  r.settings.onboarded = true;
  await r.removeSamples();
  await r.upsert(
    Book(id: 'rumah', name: 'Rumah tangga', icon: 'home')
      ..share = BookShare(id: _id, key: _key, name: name, owner: name == 'Ani'),
  );
  return r;
}

final _box = GlobalKey();
Future<void> _show(WidgetTester t, Repository r, Widget child) async {
  t.view.physicalSize = const Size(400, 860) * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    RepaintBoundary(
      key: _box,
      child: AppScope(
        repo: r,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
  await t.pump(const Duration(seconds: 2));
}

/// Menyimpan gambar layar bila SHOT_DIR diisi.
Future<void> _shot(WidgetTester t, String name) async {
  final dir = Platform.environment['SHOT_DIR'];
  if (dir == null) return;
  await t.runAsync(() async {
    final b = _box.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final i = await b.toImage(pixelRatio: 2);
    final d = await i.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

/// Server buku bersama secukupnya: menyimpan baris dan mengembalikannya.
class _Server {
  final rows = <String, Map<String, Object?>>{};
  var clock = DateTime.utc(2026, 12, 1);

  SharedBooks of(Repository r, String uid) => SharedBooks(
    SyncCore(
      r,
      PostgrestClient(
        'http://x',
        httpClient: MockClient((q) async {
          http.Response json(Object? v) => http.Response(
            jsonEncode(v),
            200,
            headers: {'content-type': 'application/json'},
            request: q,
          );
          if (q.url.path == '/shared_books') {
            return json([
              {'id': _id},
            ]);
          }
          if (q.method == 'POST') {
            for (final x in jsonDecode(q.body) as List) {
              clock = clock.add(const Duration(seconds: 1));
              rows['$uid:${x['id']}'] = {
                ...Map<String, Object?>.from(x as Map),
                'author': uid,
                'server_ts': clock.toIso8601String(),
              };
            }
            return http.Response('', 201, request: q);
          }
          return json([
            for (final x in rows.values)
              if (x['author'] != uid) x,
          ]);
        }),
      ),
    ),
    uid,
  );
}

Txn _t(DateTime at, {int amount = 1000}) => Txn(
  id: newId(),
  bookId: 'rumah',
  kind: TxKind.expense,
  amount: amount,
  accountId: 'a',
  occurredAt: at,
);

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id');
    for (final family in [
      'Figtree',
      'PhosphorRegular',
      'PhosphorBold',
      'PhosphorFill',
    ]) {
      final l = FontLoader(family);
      for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
        final name = f.uri.pathSegments.last;
        if (name.startsWith(family) && name.endsWith('.ttf')) {
          l.addFont(f.readAsBytes().then((b) => ByteData.sublistView(b)));
        }
      }
      await l.load();
    }
  });

  final now = DateTime.now();
  DateTime ago(int n) => DateTime(now.year, now.month, now.day - n, 12);

  test('rangkaian di widget padam tepat waktu', () {
    final at = DateTime(2026, 12, 28, 10);
    String until(int current, {bool today = true, int rest = 0}) =>
        ymd(streakAlive(Streak(current, 9, today, rest: rest), at));
    expect(until(5), '2026-12-29');
    expect(until(5, today: false), '2026-12-28');
    expect(until(5, rest: 2), '2026-12-31');
  });

  group('tantangan bersama', () {
    test('isi yang tidak masuk akal ditolak', () {
      final ok = Duel(
        kind: DuelKind.hemat,
        start: ago(0),
        days: 7,
        amount: 5000,
        at: now,
      ).toJson();
      expect(Duel.parse(ok, now), isNotNull);
      for (final bad in [
        {...ok, 'days': 0},
        {...ok, 'days': 9999},
        {...ok, 'amount': 0},
        {...ok, 'amount': -5},
        {...ok, 'type': 'x'},
        {...ok, 'start': null},
        {...ok, 'at': now.add(const Duration(days: 9)).toIso8601String()},
        'rusak',
        null,
      ]) {
        expect(Duel.parse(bad, now), isNull, reason: '$bad');
      }
    });

    test('dari satu HP sampai ke HP lain, lalu dihentikan', () async {
      final server = _Server();
      final a = await _repo('Ani'), b = await _repo('Budi');
      final sa = server.of(a, 'ani'), sb = server.of(b, 'budi');
      Future<void> set(Repository r, {bool off = false, int plus = 0}) async {
        final book = r.live(r.book('rumah')!);
        setDuel(
          book,
          Duel(
            kind: DuelKind.rajin,
            start: ago(2),
            days: 7,
            at: now.toUtc().add(Duration(seconds: plus)),
            off: off,
          ),
        );
        await r.upsert(book);
      }

      await set(a);
      await a.upsertAll([_t(ago(2)), _t(ago(2)), _t(ago(1)), _t(ago(5))]);
      await b.upsert(_t(ago(1), amount: 7000));
      await sa.run();
      final sent = server.rows.length;
      // Tidak ada yang berubah: tantangannya tidak dikirim ulang.
      final stamp = server.rows['ani:tantangan']!['server_ts'];
      await sa.run();
      expect(server.rows.length, sent);
      expect(server.rows['ani:tantangan']!['server_ts'], stamp);

      await sb.run();
      await sa.run();
      final d = duelOf(b.book('rumah')!, now)!;
      expect((d.by, d.days), ('Ani', 7));
      final s = duelState(b, b.book('rumah')!, d, now);
      expect(s.scores, [('Ani', 2), ('', 1)]);
      expect(s.winner, 'Ani');
      expect(s.spent, 10000);
      expect((s.day, s.done), (3, false));
      final mine = duelState(
        a,
        a.book('rumah')!,
        duelOf(a.book('rumah')!, now)!,
        now,
      );
      expect(mine.scores, [('', 2), ('Budi', 1)]);
      // Isinya tidak pernah menjadi catatan.
      expect(b.txnsOfBook('rumah').length, 5);

      // Budi menghentikannya untuk semua.
      await set(b, off: true, plus: 5);
      await sb.run();
      await sa.run();
      expect(duelOf(a.book('rumah')!, now), isNull);
      expect(duelOf(b.book('rumah')!, now), isNull);
    });

    test(
      'versi lama melewati barisnya tanpa galat pada catatan lain',
      () async {
        final r = await _repo('Ani');
        final j = Duel(
          kind: DuelKind.rajin,
          start: ago(0),
          days: 7,
          at: now,
        ).toJson();
        // Inilah yang dijalankan versi sebelum v1.78 pada baris itu.
        expect(
          () => foreignTxn(r, r.book('rumah')!, 'budi', j),
          throwsA(isA<ArgumentError>()),
        );
        final v = Vault.fromKey(_key);
        expect(await v.decrypt(await v.encrypt('x')), 'x');
      },
    );

    testWidgets('kartu: mulai, papan, dan hasil', (t) async {
      final r = (await t.runAsync(() => _repo('Ani')))!;
      await _show(t, r, const DuelCard('rumah'));
      await t.tap(find.text('Mulai'));
      await t.pumpAndSettle();
      await t.tap(find.text('Hemat bareng'));
      await t.pumpAndSettle();
      // Tanpa batas belum bisa dimulai.
      await t.tap(find.text('Mulai hari ini'), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(find.text('Mulai hari ini'), findsOneWidget);
      await t.enterText(find.byType(TextField), '500000');
      await t.pumpAndSettle();
      await _shot(t, 'duel-mulai');
      await t.tap(find.text('Mulai hari ini'));
      await t.pumpAndSettle();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('Masih bisa belanja'), findsOneWidget);
      await t.runAsync(() async {
        final b = r.live(r.book('rumah')!);
        setDuel(
          b,
          Duel(
            kind: DuelKind.rajin,
            start: ago(4),
            days: 7,
            at: now.toUtc().add(const Duration(minutes: 1)),
          ),
        );
        await r.upsert(b);
        await r.upsertAll([for (var i = 0; i < 4; i++) _t(ago(i))]);
        await r.putForeign([
          for (var i = 0; i < 3; i++)
            foreignTxn(r, r.book('rumah')!, 'budi', {
              'id': 'x$i',
              'kind': 'expense',
              'amount': 1000,
              'at': ago(i).toUtc().toIso8601String(),
              'by': 'Budi',
            }),
        ]);
      });
      await t.pumpAndSettle();
      expect(find.text('Kamu memimpin'), findsOneWidget);
      expect(find.text('4 hari'), findsOneWidget);
      expect(find.text('3 hari'), findsOneWidget);
      await _shot(t, 'duel');
    });
  });

  testWidgets('ikon aplikasi dan tombol cepat', (t) async {
    final r = (await t.runAsync(() => _repo('Ani')))!;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final calls = <String>[];
    var icon = 'zamrud';
    const ch = MethodChannel('catatku/device');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (c) async {
      calls.add('${c.method} ${c.arguments}');
      if (c.method == 'setIcon') {
        icon = c.arguments as String;
        return true;
      }
      return c.method == 'icon' ? icon : 'manual';
    });
    try {
      await _show(
        t,
        r,
        Builder(
          builder: (c) => Column(
            children: [
              const AppIconSheet(),
              TextButton(
                onPressed: () => addQuickTile(c),
                child: const Text('pasang'),
              ),
            ],
          ),
        ),
      );
      for (final e in t.widgetList<Image>(find.byType(Image)).toList()) {
        await t.runAsync(
          () => precacheImage(e.image, t.element(find.byType(AppIconSheet))),
        );
      }
      await t.pump(const Duration(seconds: 1));
      await _shot(t, 'ikon');
      await t.tap(find.bySemanticsLabel('Ikon Malam'));
      await t.pump(const Duration(seconds: 1));
      expect(calls, contains('setIcon malam'));
      expect(await Device.icon(), 'malam');
      await t.pump(const Duration(seconds: 10));
      await t.tap(find.text('pasang'));
      await t.pumpAndSettle();
      expect(find.text('Pasang tombol Catat'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null);
    }
  });

  test('nama ikon sama di Dart, Kotlin, manifes, dan berkasnya', () {
    const main = 'android/app/src/main';
    final kt = File('$main/kotlin/id/catatku/catatku/AppIcon.kt')
        .readAsStringSync();
    final xml = File('$main/AndroidManifest.xml').readAsStringSync();
    final found = {
      for (final m in RegExp('"(\\w+)" to "(\\w+)"').allMatches(kt))
        m[1]!: m[2]!,
    };
    expect(found.keys.toSet(), {for (final (n, _) in appIcons) n});
    for (final e in found.entries) {
      expect(xml, contains('android:name=".${e.value}"'));
      expect(File('assets/brand/ikon-${e.key}.png').existsSync(), isTrue);
      if (e.key != 'zamrud') {
        expect(xml, contains('@mipmap/ic_${e.key}"'));
        expect(
          File('$main/res/mipmap-anydpi-v26/ic_${e.key}.xml').existsSync(),
          isTrue,
        );
      }
    }
    // Flutter membaca meta-data dari alias yang diketuk. Tanpa NormalTheme di
    // sana, aplikasi tertutup sendiri saat dibuka.
    final aliases = RegExp(
      r'<activity-alias.*?</activity-alias>',
      dotAll: true,
    ).allMatches(xml).map((m) => m[0]!);
    expect(aliases.length, found.length);
    for (final a in aliases) {
      expect(a, contains('io.flutter.embedding.android.NormalTheme'));
      expect(a, contains('flutter_deeplinking_enabled'));
    }
    // Hanya ikon bawaan yang menyala sejak dipasang.
    expect(RegExp('android:enabled="true"').allMatches(xml).length, 1);
  });
}
