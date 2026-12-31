import 'dart:async';

import 'package:flutter/foundation.dart';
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
import '../widgets/lock_gate.dart';
import 'form_parts.dart' show panelBody;

/// Untuk menampilkan pemberitahuan pembaruan dari luar layar mana pun.
final appMessenger = GlobalKey<ScaffoldMessengerState>();

/// Dipanggil saat aplikasi dibuka: cek otomatis (sehari sekali) lalu beri tahu
/// bila ada versi baru yang belum dilewati.
Future<void> autoCheckUpdate(Repository r) async {
  final u = Updater.instance;
  if (await u.justUpdated(r)) {
    _tell('Celengin sudah diperbarui ke versi $appVersion');
  }
  final rel = await u.check(r);
  if (rel == null || Updater.skipped(r, rel.version)) return;
  _tell(
    'Celengin ${rel.version} sudah tersedia',
    label: u.inApp ? 'Perbarui' : 'Lihat',
    onPressed: () => _openAnywhere(start: u.inApp),
  );
}

/// Pemberitahuan di bawah layar. Saat terkunci ditahan sampai kunci dibuka.
void _tell(String text, {String? label, VoidCallback? onPressed}) =>
    LockGate.whenUnlocked(
      notice: true,
      () => appMessenger.currentState?.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 12),
          persist: false,
          content: Text(text),
          action: label == null
              ? null
              : SnackBarAction(label: label, onPressed: onPressed!),
        ),
      ),
    );

void _openAnywhere({bool start = false}) {
  final c = appNavigator.currentContext;
  if (c != null) unawaited(openUpdate(c, start: start));
}

Future<void> _open(String url) => launchUrl(
  Uri.parse(safeDownloadUrl(url)),
  mode: LaunchMode.externalApplication,
);

String updateLabel() {
  final u = Updater.instance;
  if (u.checking) return 'Memeriksa…';
  if (u.phase == UpdatePhase.downloading) {
    return 'Mengunduh ${(u.progress * 100).floor()}%';
  }
  if (u.phase == UpdatePhase.ready) return 'Siap dipasang';
  if (u.available) return 'Versi ${u.latest!.version} tersedia';
  return 'Versi $appVersion';
}

/// [start]: pengguna sudah menekan "Perbarui", jadi langsung mengunduh.
Future<void> openUpdate(BuildContext c, {bool start = false}) =>
    showPanel(c, (_) => UpdateSheet(start: start));

class UpdateSheet extends StatefulWidget {
  const UpdateSheet({super.key, this.start = false, this.updater});
  final bool start;

  /// Untuk tes: pengganti [Updater.instance].
  final Updater? updater;
  @override
  State<UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<UpdateSheet> with WidgetsBindingObserver {
  late final u = widget.updater ?? Updater.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.start && u.available) {
        unawaited(_update());
      } else if (!u.busy && u.phase == UpdatePhase.idle) {
        unawaited(u.check(context.repo, force: true));
      }
    });
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _waiting?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Timer? _waiting;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _waiting?.cancel();
    if (state != AppLifecycleState.resumed) return;
    if (u.phase == UpdatePhase.permission) {
      // Kembali dari layar izin: lanjutkan sendiri bila sudah diizinkan.
      unawaited(_resumeAfterAccess());
    } else if (u.phase == UpdatePhase.installing &&
        defaultTargetPlatform == TargetPlatform.android) {
      _waiting = Timer(const Duration(seconds: 20), u.giveUpWaiting);
    }
  }

  Future<void> _resumeAfterAccess() async {
    if (await u.installer.allowed() && mounted) await u.install(context.repo);
  }

  Future<void> _update() async {
    final r = context.repo;
    if (u.phase == UpdatePhase.idle && !await u.download()) return;
    // Memasang menutup aplikasi, jadi hanya bila layar ini masih dilihat.
    final front = WidgetsBinding.instance.lifecycleState;
    if (mounted &&
        !LockGate.isLocked &&
        (front == null || front == AppLifecycleState.resumed)) {
      await u.install(r);
    } else {
      _tell(
        'Pembaruan Celengin siap dipasang',
        label: 'Pasang',
        onPressed: _openAnywhere,
      );
    }
  }

  List<Widget> _actions(BuildContext context, ReleaseInfo rel) {
    final mute = TextStyle(color: context.c.mute, fontSize: 13);
    final asset = assetFor(rel, u.kind);
    final mb = asset == null || asset.size <= 0
        ? ''
        : ' (${(asset.size / 1048576).round()} MB)';
    Widget browser() => TextButton(
      onPressed: () => _open(u.downloadUrl),
      child: const Text('Unduh lewat peramban'),
    );
    if (!u.inApp) {
      return [
        FilledButton(
          onPressed: () => _open(u.downloadUrl),
          child: Text(
            asset == null ? 'Buka halaman rilis' : 'Unduh ${asset.name}$mb',
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Setelah terunduh, buka berkasnya untuk memasang. Data Anda '
          'tetap aman karena tersimpan terpisah dari aplikasi.',
          style: mute,
        ),
      ];
    }
    final android = defaultTargetPlatform == TargetPlatform.android;
    return [
      if (u.failure != null) ...[
        Text(u.failure!, style: TextStyle(color: context.c.expense)),
        const SizedBox(height: 8),
      ],
      ...switch (u.phase) {
        UpdatePhase.downloading => [
          LinearProgressIndicator(value: u.progress),
          const SizedBox(height: 8),
          Text(
            'Mengunduh ${(u.progress * 100).floor()}%$mb',
            style: TextStyle(color: context.c.ink),
          ),
          TextButton(onPressed: u.cancelDownload, child: const Text('Batal')),
        ],
        UpdatePhase.installing || UpdatePhase.restarting => [
          const LinearProgressIndicator(),
          const SizedBox(height: 8),
          Text(
            u.phase == UpdatePhase.restarting
                ? 'Membuka ulang Celengin…'
                : u.kind == InstallKind.deb
                ? 'Memasang… Masukkan kata sandi komputer bila diminta.'
                : 'Memasang…',
            style: TextStyle(color: context.c.ink),
          ),
        ],
        UpdatePhase.permission => [
          Text(
            'Android perlu izin Anda sekali saja supaya Celengin bisa memasang '
            'pembaruannya sendiri. Nyalakan "Izinkan dari sumber ini", lalu '
            'kembali ke sini.',
            style: TextStyle(color: context.c.ink),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: u.installer.openAccess,
            child: const Text('Buka izin'),
          ),
          browser(),
        ],
        UpdatePhase.ready => [
          FilledButton(
            onPressed: () => u.install(context.repo),
            child: const Text('Pasang sekarang'),
          ),
          if (u.failure != null) browser(),
        ],
        UpdatePhase.idle => [
          FilledButton(onPressed: _update, child: Text('Perbarui sekarang$mb')),
          if (u.failure != null) browser(),
        ],
      },
      const SizedBox(height: 6),
      Text(
        android
            ? 'Celengin menutup sebentar saat dipasang. Ketuk pemberitahuannya '
                  'untuk membuka lagi. Data Anda tetap aman.'
            : 'Celengin menutup sebentar lalu terbuka lagi sendiri. Data Anda '
                  'tetap aman.',
        style: mute,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: u,
    builder: (context, _) {
      final r = context.repo;
      final rel = u.latest;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PanelHeader(
            'Pembaruan aplikasi',
            subtitle: 'Terpasang: Celengin $appVersion',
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
                'Celengin ${rel!.version} sudah tersedia.',
                style: context.heading,
              ),
              // Bila dipasang dari sini, cukup yang baru tanpa cara mengunduh.
              if ((u.inApp ? whatsNew(rel.notes) : rel.notes) case final notes
                  when notes.isNotEmpty) ...[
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
                      notes,
                      style: TextStyle(color: context.c.ink, height: 1.4),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              ..._actions(context, rel),
              if (!u.busy && !Updater.skipped(r, rel.version))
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
