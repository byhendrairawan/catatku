import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/scope.dart';
import 'core/theme.dart';
import 'data/db_factory.dart';
import 'data/repository.dart';
import 'data/sync.dart';
import 'ui/shell.dart';

/// Konfigurasi sinkronisasi diisi saat build:
/// flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  SupabaseClient? client;
  if (supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty) {
    await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseAnonKey);
    client = Supabase.instance.client;
  }
  final repo = await Repository.open(() => openAppDatabase('catatku.db'));
  final sync = SyncService(repo, client);
  runApp(CatatkuApp(repo: repo, sync: sync));
}

class CatatkuApp extends StatelessWidget {
  const CatatkuApp({super.key, required this.repo, required this.sync});
  final Repository repo;
  final SyncService sync;

  @override
  Widget build(BuildContext context) => AppScope(
        repo: repo,
        sync: sync,
        child: ListenableBuilder(
          listenable: repo,
          builder: (context, _) => MaterialApp(
            title: 'Catatku',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light),
            darkTheme: buildTheme(Brightness.dark),
            themeMode: switch (repo.settings.theme) {
              'light' => ThemeMode.light,
              'dark' => ThemeMode.dark,
              _ => ThemeMode.system,
            },
            locale: const Locale('id', 'ID'),
            supportedLocales: const [Locale('id', 'ID'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: const Shell(),
          ),
        ),
      );
}
