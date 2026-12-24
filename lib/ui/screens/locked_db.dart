import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/theme.dart';
import '../../data/db_factory.dart';
import '../widgets/common.dart';

/// Ditampilkan bila database terenkripsi ada tetapi kunci perangkatnya tidak
/// bisa dibaca (mis. keyring Linux terkunci, atau data dipulihkan ke HP lain).
class LockedDbApp extends StatefulWidget {
  const LockedDbApp({super.key, required this.error, required this.onRetry});
  final DbKeyMissing error;
  final Future<void> Function() onRetry;
  @override
  State<LockedDbApp> createState() => _LockedDbAppState();
}

class _LockedDbAppState extends State<LockedDbApp> {
  bool busy = false;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Catatku',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(Brightness.light),
    darkTheme: buildTheme(Brightness.dark),
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: BrandMark(size: 64)),
                  const SizedBox(height: 18),
                  Text(
                    'Data terenkripsi belum bisa dibuka',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Kunci pembuka data disimpan di brankas kunci perangkat, dan saat ini tidak bisa dibaca. Di Linux, ini biasanya karena keyring belum terbuka. Masuk ke akun komputer seperti biasa, lalu coba lagi.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.c.mute),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: busy
                        ? null
                        : () async {
                            setState(() => busy = true);
                            await widget.onRetry();
                            if (mounted) setState(() => busy = false);
                          },
                    icon: const Icon(PhB.arrowsClockwise),
                    label: const Text('Coba lagi'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: busy ? null : () => _fresh(context),
                    child: const Text('Mulai baru dan pulihkan dari cadangan'),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Mulai baru tidak menghapus berkas lama. Berkasnya disisihkan, lalu kamu bisa memulihkan data dari cadangan .json atau dari sinkronisasi.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.c.faint, fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> _fresh(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Mulai baru?'),
        content: const Text(
          'Catatku akan dibuka kosong. Berkas data lama disisihkan, bukan dihapus. Pulihkan dari cadangan di Pengaturan › Pulihkan, atau masuk ke sinkronisasi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Mulai baru'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => busy = true);
    try {
      await setAsideLockedDatabase(widget.error.path);
      await widget.onRetry();
    } catch (e) {
      debugPrint('Mulai baru gagal: $e');
    }
    if (mounted) setState(() => busy = false);
  }
}

/// Ditampilkan bila Catatku sudah terbuka di jendela lain (desktop).
class AlreadyOpenApp extends StatelessWidget {
  const AlreadyOpenApp({super.key, required this.onRetry});
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Catatku',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(Brightness.light),
    darkTheme: buildTheme(Brightness.dark),
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: BrandMark(size: 64)),
                  const SizedBox(height: 18),
                  Text(
                    'Catatku sudah terbuka',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Pakai jendela yang sudah ada. Membuka dua sekaligus bisa '
                    'membuat catatan saling menimpa. Kalau jendela itu sudah '
                    'ditutup, coba lagi.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.c.mute),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(PhB.arrowsClockwise),
                    label: const Text('Coba lagi'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
