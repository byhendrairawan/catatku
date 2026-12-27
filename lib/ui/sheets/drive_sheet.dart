import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../platform/gdrive.dart';
import '../../platform/services.dart';
import '../../platform/backup.dart';
import '../widgets/common.dart';
import '../widgets/guard.dart';
import 'managers.dart';
import 'restore_sheet.dart';
import '../../domain/errors.dart';

Future<void> openDrive(BuildContext c) =>
    showPanel(c, (_) => const DriveSheet());

String driveLabel(BuildContext c) {
  final s = c.repo.settings;
  if (!s.driveConnected) return 'Simpan salinan harian di Google Drive Anda';
  if (s.driveError != null) return 'Gagal terakhir kali, ketuk untuk detail';
  return s.driveLast == null
      ? 'Terhubung${s.driveEmail == null ? '' : ' · ${s.driveEmail}'}'
      : 'Terakhir ${s.driveLast}${s.driveAuto ? ' · otomatis harian' : ''}';
}

class DriveSheet extends StatefulWidget {
  const DriveSheet({super.key});
  @override
  State<DriveSheet> createState() => _DriveSheetState();
}

class _DriveSheetState extends State<DriveSheet> {
  late final client = DriveClient(AppScope.read(context).settings);
  late final clientId = TextEditingController(
    text:
        AppScope.read(context).settings.extra['gd_client_id'] as String? ?? '',
  );
  late final clientSecret = TextEditingController(
    text:
        AppScope.read(context).settings.extra['gd_client_secret'] as String? ??
        '',
  );
  DeviceCode? code;
  bool busy = false, waiting = false, advanced = false, disposed = false;
  List<DriveFile>? files;
  String? error;

  @override
  void initState() {
    super.initState();
    if (AppScope.read(context).settings.driveConnected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadList();
      });
    }
  }

  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }

  Future<void> _run(Future<void> Function() f) async {
    final repo = AppScope.read(context);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await f();
    } on DriveException catch (e) {
      error = e.message;
      if (e.authLost) await client.disconnect();
    } catch (e) {
      error = friendlyError(e);
    }
    await repo.saveSettings();
    if (mounted) setState(() => busy = false);
  }

  Future<void> _loadList() => _run(() async => files = await client.list());

  Future<void> _connect() async {
    // Menghubungkan Drive berarti menyalin seluruh catatan ke akun itu.
    if (!await confirmIdentity(context, 'Hubungkan Google Drive') || !mounted) {
      return;
    }
    final s = context.repo.settings;
    s.extra['gd_client_id'] = clientId.text.trim();
    s.extra['gd_client_secret'] = clientSecret.text.trim();
    await _run(() async {
      code = await client.startDeviceFlow();
      if (mounted) setState(() => waiting = true);
      final bool ok;
      try {
        ok = await client.waitForApproval(
          code!,
          cancelled: () => disposed || !waiting,
        );
      } finally {
        // Ditolak atau kedaluwarsa pun kodenya hilang, supaya bisa diulang.
        waiting = false;
        code = null;
      }
      if (!ok || !mounted) return;
      // Langsung buat cadangan pertama supaya pengguna yakin sudah jalan.
      // Di HP baru yang masih kosong tidak: orang menghubungkan Drive justru
      // untuk memulihkan, dan cadangan kosong akan muncul paling atas.
      final repo = context.repo;
      if (repo.worthBackup) {
        await runDriveBackup(repo, force: true, client: client);
        final e = repo.settings.driveError;
        if (e != null) throw DriveException(e);
      }
      files = await client.list();
    });
  }

  Future<void> _restore(DriveFile f) async {
    if (!await confirmIdentity(context, 'Pulihkan cadangan') || !mounted) {
      return;
    }
    // Diunduh dulu supaya isinya bisa diperiksa sebelum menimpa apa pun.
    BackupData? data;
    BackupInfo? info;
    await _run(() async {
      data = BackupData(await client.download(f.id));
      info = inspectBackup(data!);
    });
    if (info == null || !mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pulihkan cadangan ini?'),
        content: Text(
          'Cadangan ${fdate(f.createdAt)} ${ftime(f.createdAt)} berisi '
          '${backupSummary(info!)}.\n\nData yang sama ditimpa isi cadangan. '
          'Catatan yang dibuat setelahnya tetap ada.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Pulihkan'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final repo = context.repo;
    await _run(() async {
      final done = await restoreData(repo, data!, fetch: photoFetcher(client));
      if (mounted) showRestored(context, done, ' dari Drive');
    });
  }

  Future<void> _deletePhotos() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus foto struk di Drive?'),
        content: const Text(
          'Semua foto di folder "$drivePhotoFolderName" dihapus permanen, '
          'termasuk yang diunggah perangkat lain. Foto di perangkat ini tetap '
          'ada, dan pencadangan foto dimatikan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (!await confirmIdentity(context, 'Hapus foto di Drive') || !mounted) {
      return;
    }
    final s = context.repo.settings;
    await _run(() async {
      s.backupPhotos = false;
      final n = await client.deletePhotos();
      if (mounted) toast(context, '$n foto dihapus dari Drive');
    });
  }

  Future<void> _delete(DriveFile f) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus cadangan ini?'),
        content: Text(
          'Cadangan ${fdate(f.createdAt)} ${ftime(f.createdAt)} dihapus '
          'permanen dari Google Drive. Catatan di aplikasi tidak berubah.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (!await confirmIdentity(context, 'Hapus cadangan') || !mounted) return;
    await _run(() async {
      await client.delete(f.id);
      files = await client.list();
      if (mounted) toast(context, 'Cadangan dihapus dari Drive');
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final s = r.settings;
    final c = context.c;
    final children = <Widget>[];

    if (kIsWeb) {
      children.add(
        Text(
          'Cadangan Google Drive tersedia di aplikasi Android, Linux, Windows, '
          'dan macOS. Di versi web, pakai Cadangkan ke berkas.',
          style: TextStyle(color: c.mute),
        ),
      );
    } else if (!s.driveConnected) {
      children.addAll([
        Text(
          'Catatku menyimpan satu salinan per hari di folder '
          '"$driveFolderName" pada Google Drive Anda. $driveKeep salinan terakhir '
          'disimpan, dan dari yang lebih lama satu per hari dan per bulan. '
          'Aplikasi hanya bisa melihat berkas yang ia buat sendiri, '
          'bukan isi Drive Anda yang lain.',
          style: TextStyle(color: c.mute, fontSize: 13),
        ),
        const SizedBox(height: 14),
        if (code != null) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.soft,
              borderRadius: context.look.small,
            ),
            child: Column(
              children: [
                const Text('1. Buka alamat ini di HP atau laptop mana pun'),
                TextButton(
                  onPressed: () => launchUrl(
                    Uri.parse(code!.verificationUrl),
                    mode: LaunchMode.externalApplication,
                  ),
                  child: Text(code!.verificationUrl),
                ),
                const Text('2. Masuk ke akun Google, lalu ketik kode:'),
                const SizedBox(height: 8),
                SelectableText(
                  code!.userCode,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 3,
                  ),
                ),
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: code!.userCode),
                    );
                    if (context.mounted) toast(context, 'Kode disalin');
                  },
                  icon: const Icon(PhR.copy, size: 18),
                  label: const Text('Salin kode'),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Menunggu persetujuan…',
                      style: TextStyle(color: c.mute),
                    ),
                  ],
                ),
                TextButton(
                  onPressed: () => setState(() => waiting = false),
                  child: const Text('Batal'),
                ),
              ],
            ),
          ),
        ] else ...[
          FilledButton.icon(
            onPressed:
                busy || (!s.driveConfigured && clientId.text.trim().isEmpty)
                ? null
                : _connect,
            icon: const Icon(PhB.lightning),
            label: const Text('Hubungkan Google Drive'),
          ),
          if (!s.driveConfigured && clientId.text.trim().isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Isi Client ID Google di Pengaturan lanjutan dulu '
                '(lihat docs/google-drive.md).',
                style: TextStyle(fontSize: 12, color: c.gold),
              ),
            ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: () => setState(() => advanced = !advanced),
            child: Text(
              advanced
                  ? 'Sembunyikan pengaturan lanjutan'
                  : 'Pengaturan lanjutan',
            ),
          ),
          if (advanced) ...[
            TextField(
              controller: clientId,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Client ID (TV & perangkat input terbatas)',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: clientSecret,
              decoration: const InputDecoration(labelText: 'Client secret'),
            ),
          ],
        ],
      ]);
    } else {
      children.addAll([
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const IconTile(icon: 'vault', color: 0xFF1C7ED6),
          title: Text(s.driveEmail ?? 'Google Drive terhubung'),
          subtitle: Text(
            s.driveLast == null
                ? 'Belum ada cadangan'
                : 'Cadangan terakhir ${s.driveLast}',
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Cadangkan otomatis setiap hari'),
          subtitle: const Text('Berjalan saat aplikasi dibuka'),
          value: s.driveAuto,
          onChanged: (v) async {
            setState(() => s.driveAuto = v);
            await r.saveSettings();
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Sertakan foto struk'),
          subtitle: const Text('Hanya foto baru yang diunggah tiap hari'),
          value: s.backupPhotos,
          onChanged: busy
              ? null
              : (v) async {
                  setState(() => s.backupPhotos = v);
                  await r.saveSettings();
                },
        ),
        if (s.driveError != null && error == null)
          Text(
            'Gagal terakhir: ${s.driveError}',
            style: TextStyle(fontSize: 12, color: c.gold),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: busy
                    ? null
                    : () => _run(() async {
                        final f = await runDriveBackup(
                          r,
                          force: true,
                          client: client,
                        );
                        if (f == null && s.driveError != null) {
                          throw DriveException(s.driveError!);
                        }
                        files = await client.list();
                        if (context.mounted) {
                          toast(
                            context,
                            s.driveError ?? 'Cadangan tersimpan di Drive',
                          );
                        }
                      }),
                icon: const Icon(PhB.arrowUp),
                label: const Text('Cadangkan sekarang'),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () => _run(() async {
                      await client.disconnect();
                      files = null;
                    }),
              child: const Text('Putuskan'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'Cadangan di Drive',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        if (files == null && busy)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (files?.isEmpty ?? true)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text('Belum ada.', style: TextStyle(color: c.mute)),
          )
        else
          for (final f in files!)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('${fdate(f.createdAt)} · ${ftime(f.createdAt)}'),
              subtitle: Text('${(f.size / 1024).toStringAsFixed(1)} KB'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: busy ? null : () => _restore(f),
                    child: const Text('Pulihkan'),
                  ),
                  IconButton(
                    tooltip: 'Hapus cadangan',
                    onPressed: busy ? null : () => _delete(f),
                    icon: Icon(PhR.trash, size: 20, color: c.mute),
                  ),
                ],
              ),
            ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: busy ? null : _deletePhotos,
            icon: const Icon(PhR.trash, size: 18),
            label: const Text('Hapus foto struk di Drive'),
          ),
        ),
      ]);
    }
    if (error != null) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(error!, style: TextStyle(color: c.expense)),
        ),
      );
    }
    if (busy && code == null) {
      children.insert(0, const LinearProgressIndicator());
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Cadangan Google Drive',
          subtitle: 'Data aman walau HP hilang',
        ),
        panelBody(children),
      ],
    );
  }
}
