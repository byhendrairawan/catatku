import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:catatku/core/scope.dart';
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/platform/sync.dart';
import 'package:catatku/platform/telegram.dart';
import 'package:catatku/ui/sheets/telegram_sheet.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

/// Layanan Telegram tanpa server, untuk menguji tampilan.
class _FakeTelegram extends TelegramService {
  _FakeTelegram(super.repo, super.sync, {this.isReady = true});
  final bool isReady;
  final prefs = <Map<String, dynamic>>[];

  @override
  bool get ready => isReady;
  @override
  Future<TelegramLink?> refresh() async => link;
  @override
  Future<InboxResult> processInbox([_]) async => InboxResult();
  @override
  Future<String> createCode() async => 'K7P2QX9M';
  @override
  Future<void> setPrefs(Map<String, dynamic> p) async {
    prefs.add(p);
    link = TelegramLink({...link!.j, ...p});
    notifyListeners();
  }
}

// PNG 1x1 untuk pratinjau struk.
const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    Future<void> load(String family, List<String> files) async {
      final l = FontLoader(family);
      for (final f in files) {
        final b = File('assets/fonts/$f').readAsBytesSync();
        l.addFont(Future.value(ByteData.sublistView(b)));
      }
      await l.load();
    }

    await load('PlusJakartaSans', [
      for (final w in [400, 500, 600, 700, 800]) 'PlusJakartaSans-$w.ttf',
    ]);
    for (final f in ['Regular', 'Bold', 'Fill', 'Duotone']) {
      await load('Phosphor$f', ['Phosphor$f.ttf']);
    }
  });

  Future<(Repository, SyncService)> deps(WidgetTester t) async {
    final r = Repository(null);
    await t.runAsync(() => seedDefaults(r));
    return (r, SyncService(r));
  }

  Future<void> pump(WidgetTester t, Repository r, {Size? size}) async {
    t.view.physicalSize = size ?? const Size(420, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      AppScope(
        repo: r,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: RepaintBoundary(
              key: const Key('shot'),
              child: Material(child: Column(children: [TelegramSheet()])),
            ),
          ),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
  }

  /// Simpan tangkapan layar bila TG_SHOTS diisi (untuk dokumentasi).
  Future<void> shot(WidgetTester t, String name) async {
    final dir = Platform.environment['TG_SHOTS'];
    if (dir == null) return;
    final b =
        t.renderObject(find.byKey(const Key('shot'))) as RenderRepaintBoundary;
    await t.runAsync(() async {
      final img = await b.toImage(pixelRatio: 2);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  testWidgets('belum masuk sinkron: arahkan ke Sinkronisasi', (t) async {
    final (r, s) = await deps(t);
    TelegramService.instance = _FakeTelegram(r, s, isReady: false);
    await pump(t, r);
    expect(find.textContaining('Masuk dan buka sinkronisasi'), findsOneWidget);
    expect(telegramLabel(TelegramService.instance), contains('Sinkronisasi'));
  });

  testWidgets('menghubungkan: kode dan tombol Telegram', (t) async {
    final (r, s) = await deps(t);
    final tg = _FakeTelegram(r, s)..botName = 'catatku_hendra_bot';
    TelegramService.instance = tg;
    await pump(t, r);
    await t.tap(find.text('Buat kode penghubung'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('/start K7P2QX9M'), findsOneWidget);
    expect(find.text('Buka Telegram'), findsOneWidget);
    expect(
      find.text('1. Buka @catatku_hendra_bot di Telegram'),
      findsOneWidget,
    );
    await shot(t, 'telegram-kode');
    // Bot menerima kode: layar berganti ke pengaturan.
    tg.link = TelegramLink({'tg_name': '@hendra', 'inbox_pubkey': 'x'});
    await t.pump(const Duration(seconds: 5));
    expect(find.textContaining('Terhubung dengan @hendra'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('terhubung: ringkasan opt-in, pengingat, struk perlu diisi', (
    t,
  ) async {
    final (r, s) = await deps(t);
    final tg = _FakeTelegram(r, s)
      ..botName = 'catatku_hendra_bot'
      ..link = TelegramLink({
        'tg_name': '@hendra',
        'inbox_pubkey': 'x',
        'summary_enabled': false,
        'daily_hour': 20,
      })
      ..pending = [
        PendingReceipt(
          inboxId: 'i1',
          at: DateTime(2026, 12, 8, 13, 5),
          caption: 'struk makan siang',
          photo: _png,
        ),
      ];
    TelegramService.instance = tg;
    await pump(t, r);
    expect(find.textContaining('Terhubung dengan @hendra'), findsOneWidget);
    expect(find.text('Struk dari Telegram · 8 Des 13:05'), findsOneWidget);
    expect(find.text('Peringatan anggaran'), findsNothing);
    expect(find.text('Pengingat mencatat pukul 20.00'), findsOneWidget);
    expect(base64Decode(_png), isNotEmpty);

    await t.tap(find.text('Ringkasan untuk bot'));
    await t.pump(const Duration(milliseconds: 300));
    expect(tg.prefs.last, {'summary_enabled': true});
    expect(find.text('Peringatan anggaran'), findsOneWidget);
    expect(find.text('Ringkasan hari ini pukul 20.00'), findsOneWidget);
    await shot(t, 'telegram-pengaturan');
    expect(telegramLabel(tg), 'Terhubung · 1 struk perlu diisi');
  });
}
