import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/look.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../core/version.dart';
import '../../data/repository.dart';
import '../../domain/update.dart';
import '../../platform/update_check.dart';
import '../widgets/common.dart';
import 'managers.dart' show panelBody;

/// Untuk menampilkan pemberitahuan pembaruan dari luar layar mana pun.
final appMessenger = GlobalKey<ScaffoldMessengerState>();

/// Dipanggil saat aplikasi dibuka: cek otomatis (sehari sekali) lalu beri tahu
/// bila ada versi baru yang belum dilewati.
Future<void> autoCheckUpdate(Repository r) async {
  final rel = await Updater.instance.check(r);
  if (rel == null || Updater.skipped(r, rel.version)) return;
  appMessenger.currentState?.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 12),
      content: Text('Catatku ${rel.version} sudah tersedia'),
      action: SnackBarAction(
        label: 'Unduh',
        onPressed: () => _open(Updater.instance.downloadUrl),
      ),
    ),
  );
}

Future<void> _open(String url) => launchUrl(
  Uri.parse(safeDownloadUrl(url)),
  mode: LaunchMode.externalApplication,
);

String updateLabel() {
  final u = Updater.instance;
  if (u.checking) return 'Memeriksa…';
  if (u.available) return 'Versi ${u.latest!.version} tersedia';
  return 'Versi $appVersion';
}

Future<void> openUpdate(BuildContext c) =>
    showPanel(c, (_) => const UpdateSheet());

class UpdateSheet extends StatefulWidget {
  const UpdateSheet({super.key});
  @override
  State<UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<UpdateSheet> {
  final u = Updater.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) u.check(context.repo, force: true);
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: u,
    builder: (context, _) {
      final r = context.repo;
      final rel = u.latest;
      final asset = rel == null ? null : assetFor(rel, u.kind);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PanelHeader(
            'Pembaruan aplikasi',
            subtitle: 'Terpasang: Catatku $appVersion',
          ),
          panelBody([
            if (u.checking)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (u.error != null)
              Text(u.error!, style: TextStyle(color: context.c.expense))
            else if (u.available) ...[
              Text(
                'Catatku ${rel!.version} sudah tersedia.',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (rel.notes.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  constraints: const BoxConstraints(maxHeight: 220),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.c.soft,
                    borderRadius: context.look.small,
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      rel.notes,
                      style: TextStyle(color: context.c.ink, height: 1.4),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => _open(u.downloadUrl),
                child: Text(
                  asset == null
                      ? 'Buka halaman rilis'
                      : 'Unduh ${asset.name}'
                            '${asset.size > 0 ? ' (${(asset.size / 1048576).toStringAsFixed(0)} MB)' : ''}',
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Setelah terunduh, buka berkasnya untuk memasang. Data Anda '
                'tetap aman karena tersimpan terpisah dari aplikasi.',
                style: TextStyle(color: context.c.mute, fontSize: 13),
              ),
              if (!Updater.skipped(r, rel.version))
                TextButton(
                  onPressed: () async {
                    await Updater.skip(r, rel.version);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('Jangan ingatkan versi ini'),
                ),
            ] else
              Text(
                rel == null
                    ? 'Belum ada informasi rilis.'
                    : 'Anda sudah memakai versi terbaru.',
                style: TextStyle(color: context.c.ink),
              ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Periksa otomatis'),
              subtitle: const Text(
                'Sehari sekali saat aplikasi dibuka, hanya membaca daftar '
                'rilis di GitHub. Tidak ada data Anda yang dikirim.',
              ),
              value: Updater.autoOn(r),
              onChanged: (v) async {
                r.settings.extra['upd_auto'] = v;
                await r.saveSettings();
                setState(() {});
              },
            ),
          ]),
        ],
      );
    },
  );
}
