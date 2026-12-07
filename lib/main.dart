import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'core/scope.dart';
import 'core/theme.dart';
import 'data/db_factory.dart';
import 'data/repository.dart';
import 'platform/services.dart';
import 'platform/sync.dart';
import 'ui/sheets/privacy_sheet.dart';
import 'ui/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  registerAssetLicenses();
  final repo = await Repository.open(() => openAppDatabase('catatku.db'));
  runApp(CatatkuApp(repo: repo));
  startServices(repo);
  SyncService(repo).start();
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
        title: 'Catatku',
        debugShowCheckedModeBanner: false,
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
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value:
                (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                    .copyWith(
                      statusBarColor: Colors.transparent,
                      systemNavigationBarColor: Theme.of(context)
                          .scaffoldBackgroundColor,
                    ),
            child: child!,
          );
        },
        home: const Shell(),
      ),
    ),
  );
}
