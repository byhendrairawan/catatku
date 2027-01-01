import 'dart:async';

import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'core/scope.dart';
import 'core/theme.dart';
import 'data/db_factory.dart';
import 'data/repository.dart';
import 'platform/wallpaper_accent.dart';
import 'platform/attach.dart';
import 'platform/error_log.dart';
import 'platform/rates.dart';
import 'platform/services.dart';
import 'platform/sync.dart';
import 'platform/telegram.dart';
import 'ui/screens/locked_db.dart';
import 'ui/sheets/privacy_sheet.dart';
import 'ui/sheets/update_sheet.dart';
import 'ui/shell.dart';
import 'ui/widgets/lock_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  registerAssetLicenses();
  await boot();
}

/// Membuka data lalu menjalankan aplikasi. Bila database terenkripsi tidak bisa
/// dibuka karena kuncinya hilang, tampilkan layar pemulihan (data tidak dihapus).
Future<void> boot() async {
  final Repository repo;
  try {
    repo = await Repository.open(() => openAppDatabase('catatku.db'));
  } on DbKeyMissing catch (e) {
    runApp(LockedDbApp(error: e, onRetry: boot));
    return;
  } on DbInUse {
    runApp(const AlreadyOpenApp(onRetry: boot));
    return;
  }
  ErrorLog.install(repo);
  try {
    await initReceipts();
  } catch (e) {
    debugPrint('Folder foto struk: $e');
  }
  runApp(CatatkuApp(repo: repo));
  unawaited(loadWallpaperAccent(repo));
  unawaited(startServices(repo));
  final sync = SyncService(repo);
  sync.afterSync.add(() => cleanPurgedReceipts(repo));
  unawaited(cleanPurgedReceipts(repo));
  TelegramService.instance = TelegramService(repo, sync);
  unawaited(
    sync.start().whenComplete(() async {
      if (repo.settings.extra['vault_key'] != null) {
        await catchUpRecurring(repo);
      }
      await RateService.instance.updateFollowed(repo);
    }),
  );
  // Merapikan catatan lama setelah aplikasi siap dipakai.
  Future.delayed(const Duration(seconds: 15), () async {
    try {
      await repo.packOld();
    } catch (e) {
      debugPrint('Merapikan catatan lama gagal: $e');
    }
  });
  // Beri waktu aplikasi tampil dulu sebelum memeriksa pembaruan.
  Future.delayed(const Duration(seconds: 8), () => autoCheckUpdate(repo));
}

class CatatkuApp extends StatelessWidget {
  const CatatkuApp({super.key, required this.repo});
  final Repository repo;

  @override
  Widget build(BuildContext context) => AppScope(
    repo: repo,
    child: ListenableBuilder(
      listenable: repo,
      builder: (context, _) => MaterialApp(
        title: 'Celengin',
        debugShowCheckedModeBanner: false,
        navigatorKey: appNavigator,
        scaffoldMessengerKey: appMessenger,
        theme: buildTheme(Brightness.light, palette: repo.settings.palette),
        darkTheme: buildTheme(
          Brightness.dark,
          palette: repo.settings.palette,
          amoled: repo.settings.amoled,
        ),
        themeMode: switch (repo.settings.theme) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => ThemeMode.system,
        },
        themeAnimationDuration: const Duration(milliseconds: 300),
        locale: const Locale('id', 'ID'),
        supportedLocales: const [Locale('id', 'ID'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) {
          // Status bar transparan dengan ikon yang mengikuti tema.
          final dark = Theme.of(context).brightness == Brightness.dark;
          // Ukuran huruf sistem dihormati sampai 200% (WCAG 1.4.4); di atas itu kartu dan
          // angka uang tidak lagi muat di layar HP.
          return MediaQuery.withClampedTextScaling(
            maxScaleFactor: 2,
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value:
                  (dark
                          ? SystemUiOverlayStyle.light
                          : SystemUiOverlayStyle.dark)
                      .copyWith(
                        statusBarColor: Colors.transparent,
                        systemNavigationBarColor: Theme.of(context)
                            .scaffoldBackgroundColor,
                      ),
              child: LockGate(child: child!),
            ),
          );
        },
        home: const Shell(),
      ),
    ),
  );
}
