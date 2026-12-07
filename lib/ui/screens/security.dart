import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/db_factory.dart' show DbStatus;
import '../../platform/sync.dart';
import '../sheets/managers.dart' show panelBody;
import '../widgets/common.dart';
import '../widgets/guard.dart';

/// Pilihan kunci otomatis dalam detik (-1 = hanya saat aplikasi dibuka).
const lockAfterOptions = [0, 30, 60, 300, 900, -1];

String lockAfterLabel(int s, {bool long = false}) => switch (s) {
  0 => long ? 'Segera setelah ditinggal' : 'Segera',
  -1 => long ? 'Hanya saat aplikasi dibuka' : 'Saat dibuka',
  < 60 => '$s detik',
  _ => '${s ~/ 60} menit',
};

/// Penjelasan enkripsi data di perangkat.
class EncryptionInfo extends StatelessWidget {
  const EncryptionInfo({super.key});
  @override
  Widget build(BuildContext context) {
    final on = DbStatus.encrypted;
    final s = context.repo.settings;
    Widget point(IconData i, String t) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(i, size: 18, color: context.c.brand),
          const SizedBox(width: 10),
          Expanded(child: Text(t, style: const TextStyle(fontSize: 13.5))),
        ],
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          'Enkripsi data',
          subtitle: on ? 'Aktif · AES-256-GCM' : 'Tidak aktif',
        ),
        panelBody([
          if (on) ...[
            point(
              PhB.lockKey,
              'Berkas database di perangkat ini dienkripsi. Kalau berkasnya disalin orang lain, isinya tidak bisa dibaca.',
            ),
            point(
              PhB.key,
              'Kuncinya acak dan disimpan di brankas kunci sistem (Keystore Android, Keychain Apple, keyring Linux, atau Windows), bukan di dalam berkas data.',
            ),
            point(
              PhB.lightning,
              'Tidak perlu diatur apa pun. Catatku membuka dan mengunci datanya sendiri.',
            ),
            if (s.autoBackup)
              point(
                PhB.info,
                'Cadangan otomatis harian tetap berupa berkas .json biasa supaya data bisa dipulihkan kalau kunci perangkat hilang (mis. pindah HP). Matikan cadangan otomatis bila ingin tidak ada salinan tanpa enkripsi.',
              ),
            point(
              PhB.image,
              'Foto struk disimpan sebagai berkas gambar biasa di folder aplikasi.',
            ),
          ] else
            Text(
              DbStatus.problem ?? 'Enkripsi tidak tersedia di perangkat ini.',
              style: TextStyle(color: context.c.mute),
            ),
          if (DbStatus.migrated) ...[
            const SizedBox(height: 4),
            Text(
              'Data lamamu sudah dipindahkan ke penyimpanan terenkripsi.',
              style: TextStyle(color: context.c.income, fontSize: 13),
            ),
          ],
        ]),
      ],
    );
  }
}

/// Hapus semua data di perangkat ini, dengan konfirmasi berlapis.
Future<void> wipeAllData(BuildContext context) async {
  final typed = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        title: const Text('Hapus semua data?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Semua transaksi, dompet, anggaran, target, utang, dan data usaha di perangkat ini akan dihapus. Tindakan ini tidak bisa dibatalkan.',
            ),
            const SizedBox(height: 8),
            if (SyncService.instance?.user != null)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Kamu juga akan keluar dari sinkronisasi. Data di server tidak ikut terhapus.',
                ),
              ),
            const Text('Ketik HAPUS untuk melanjutkan.'),
            const SizedBox(height: 8),
            TextField(
              controller: typed,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.c.expense),
            onPressed: typed.text.trim().toUpperCase() == 'HAPUS'
                ? () => Navigator.pop(c, true)
                : null,
            child: const Text('Hapus semua'),
          ),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  if (!await confirmIdentity(context, 'Hapus semua data')) return;
  if (!context.mounted) return;
  final r = context.repo;
  final sync = SyncService.instance;
  if (sync?.user != null) await sync!.signOut();
  await r.wipeAll();
  if (context.mounted) toast(context, 'Semua data dihapus');
}
