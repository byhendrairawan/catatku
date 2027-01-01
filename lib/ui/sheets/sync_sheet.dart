import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/theme.dart';
import '../../platform/device.dart';
import '../../platform/sync.dart';
import '../widgets/common.dart';
import 'account_sheets.dart';
import 'form_parts.dart';
import '../widgets/guard.dart';

Future<void> openSync(BuildContext c) => showPanel(c, (_) => const SyncSheet());

String syncLabel(SyncService? s) => switch (s?.state) {
  null || SyncState.off => 'Mati · data hanya di perangkat ini',
  SyncState.signedOut => 'Belum masuk',
  SyncState.needsPassphrase => 'Masukkan kata sandi sinkron',
  SyncState.syncing => s!.progress ?? 'Menyinkronkan…',
  SyncState.error => 'Gagal, coba lagi',
  SyncState.idle =>
    s!.lastSynced == null ? 'Aktif' : 'Tersinkron ${ftime(s.lastSynced!)}',
};

class SyncSheet extends StatefulWidget {
  const SyncSheet({super.key});
  @override
  State<SyncSheet> createState() => _SyncSheetState();
}

class _SyncSheetState extends State<SyncSheet> {
  final email = TextEditingController();
  final accPass = TextEditingController();
  final pass = TextEditingController();
  final pass2 = TextEditingController();
  final url = TextEditingController();
  final key = TextEditingController();
  String? info;
  bool register = false,
      busy = false,
      firstDevice = false,
      checkedVault = false;
  String? err;

  SyncService? get s => SyncService.instance;

  Future<void> run(Future<void> Function() f) async {
    setState(() {
      busy = true;
      err = null;
    });
    try {
      await f();
    } catch (e) {
      err = friendlyError(e);
    }
    // Akun berikutnya di lembar yang sama diperiksa ulang.
    if (s?.state == SyncState.signedOut) checkedVault = false;
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final svc = s;
    return ListenableBuilder(
      listenable: svc ?? ValueNotifier(0),
      builder: (context, _) {
        final st = svc?.state ?? SyncState.off;
        if (st == SyncState.needsPassphrase && !checkedVault && !busy) {
          checkedVault = true;
          svc!
              .hasVault()
              .then((v) {
                if (mounted) setState(() => firstDevice = !v);
              })
              .catchError((_) {});
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PanelHeader('Sinkronisasi', subtitle: syncLabel(svc)),
            panelBody([
              Text(
                'Pakai satu akun di HP, laptop Windows/Linux, dan browser. Data dienkripsi di perangkat dengan kata sandi sinkron sebelum dikirim, jadi isi catatan tidak bisa dibaca di server.',
                style: TextStyle(color: context.c.mute, fontSize: 13),
              ),
              const SizedBox(height: 14),
              if (svc == null || !svc.configured) ..._server(context, svc),
              if (st == SyncState.signedOut) ..._login(context, svc!),
              if (st == SyncState.needsPassphrase) ..._unlock(context, svc!),
              if (st == SyncState.idle ||
                  st == SyncState.syncing ||
                  st == SyncState.error)
                ..._status(context, svc!),
              if (err != null) ...[
                const SizedBox(height: 10),
                Text(err!, style: TextStyle(color: context.c.expense)),
              ],
            ]),
          ],
        );
      },
    );
  }

  List<Widget> _server(BuildContext context, SyncService? svc) => [
    Text(
      'Server sinkron belum diatur. Isi alamat proyek Supabase dan publishable key.',
      style: TextStyle(color: context.c.ink),
    ),
    const SizedBox(height: 10),
    TextField(
      controller: url,
      decoration: const InputDecoration(
        labelText: 'Project URL',
        hintText: 'https://xxxx.supabase.co',
      ),
    ),
    const SizedBox(height: 10),
    TextField(
      controller: key,
      decoration: const InputDecoration(
        labelText: 'Publishable key',
        hintText: 'sb_publishable_…',
      ),
    ),
    const SizedBox(height: 12),
    FilledButton(
      onPressed: busy || svc == null
          ? null
          : () => run(() => svc.configure(url.text, key.text)),
      child: const Text('Simpan server'),
    ),
  ];

  List<Widget> _login(BuildContext context, SyncService svc) => [
    Text(
      register
          ? 'Buat akun sinkron. Kami kirim tautan konfirmasi ke email ini; '
                'buka sekali, lalu kembali ke sini dan masuk.'
          : 'Masuk dengan akun sinkron yang sama di semua perangkat.',
    ),
    const SizedBox(height: 12),
    TextField(
      controller: email,
      keyboardType: TextInputType.emailAddress,
      autofillHints: const [AutofillHints.email],
      decoration: const InputDecoration(labelText: 'Email'),
    ),
    const SizedBox(height: 10),
    TextField(
      controller: accPass,
      obscureText: true,
      autofillHints: const [AutofillHints.password],
      decoration: InputDecoration(
        labelText: 'Kata sandi akun',
        helperText: register ? 'Minimal 8 karakter' : null,
      ),
    ),
    if (info != null) ...[
      const SizedBox(height: 10),
      Text(
        info!,
        style: TextStyle(color: Theme.of(context).colorScheme.primary),
      ),
    ],
    const SizedBox(height: 12),
    FilledButton(
      onPressed: busy
          ? null
          : () => run(() async {
              info = null;
              if (!await confirmIdentity(context, 'Masuk akun sinkron')) return;
              if (register) {
                if (accPass.text.length < 8) {
                  throw 'Kata sandi akun minimal 8 karakter';
                }
                final inNow = await svc.signUp(email.text, accPass.text);
                if (!inNow) {
                  register = false;
                  info =
                      'Cek email dan buka tautan konfirmasi, lalu tekan Masuk. '
                      'Halaman yang terbuka setelahnya boleh diabaikan.';
                }
              } else {
                await svc.signIn(email.text, accPass.text);
              }
            }),
      child: Text(register ? 'Daftar' : 'Masuk'),
    ),
    TextButton(
      onPressed: busy
          ? null
          : () => setState(() {
              register = !register;
              err = null;
              info = null;
            }),
      child: Text(
        register ? 'Sudah punya akun? Masuk' : 'Belum punya akun? Daftar',
      ),
    ),
    if (!register)
      TextButton(
        onPressed: busy ? null : () => openForgotPassword(context, email.text),
        child: const Text('Lupa kata sandi akun?'),
      ),
  ];

  List<Widget> _unlock(BuildContext context, SyncService svc) => [
    Text(
      firstDevice
          ? 'Buat kata sandi sinkron. Kata sandi ini dipakai untuk membuka data di perangkat lain. Kalau lupa, data di server tidak bisa dibuka, jadi catat baik-baik.'
          : 'Masukkan kata sandi sinkron yang dibuat di perangkat pertama, '
                'atau kode pemulihan bila lupa.',
      style: TextStyle(color: context.c.ink),
    ),
    if (svc.lastError != null) ...[
      const SizedBox(height: 8),
      Text(svc.lastError!, style: TextStyle(color: context.c.expense)),
    ],
    const SizedBox(height: 10),
    TextField(
      controller: pass,
      obscureText: true,
      decoration: InputDecoration(
        labelText: firstDevice
            ? 'Kata sandi sinkron'
            : 'Kata sandi sinkron atau kode pemulihan',
        helperText: firstDevice
            ? 'Berbeda dari kata sandi akun. Minimal 8 karakter.'
            : null,
      ),
    ),
    if (firstDevice) ...[
      const SizedBox(height: 10),
      TextField(
        controller: pass2,
        obscureText: true,
        decoration: const InputDecoration(labelText: 'Ulangi kata sandi'),
      ),
    ],
    const SizedBox(height: 12),
    FilledButton(
      onPressed: busy
          ? null
          : () => run(() async {
              if (pass.text.length < 8) throw 'Minimal 8 karakter';
              if (firstDevice && pass.text != pass2.text) {
                throw 'Kata sandi tidak sama';
              }
              // Status brankas dibaca lagi: pemeriksaan pertama bisa gagal
              // (tanpa internet) atau milik akun yang dipakai sebelumnya.
              final first = !await svc.hasVault();
              if (first != firstDevice) {
                setState(() => firstDevice = first);
                throw first
                    ? 'Akun ini belum punya kata sandi sinkron. Buat sekarang '
                          'dan ketik dua kali.'
                    : 'Akun ini sudah punya kata sandi sinkron. Masukkan kata '
                          'sandi yang dibuat di perangkat pertama.';
              }
              final e = await svc.unlock(pass.text);
              if (e != null) throw e;
              if (firstDevice && context.mounted) {
                unawaited(openRecoveryCode(context));
              }
            }),
      child: Text(
        busy
            ? 'Memproses…'
            : (firstDevice ? 'Buat & mulai sinkron' : 'Buka data'),
      ),
    ),
    TextButton(
      onPressed: busy ? null : () => run(svc.signOut),
      child: Text('Keluar (${svc.user?.email ?? ''})'),
    ),
  ];

  List<Widget> _status(BuildContext context, SyncService svc) => [
    ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        svc.state == SyncState.error ? PhF.warningCircle : PhF.checkCircle,
        color: svc.state == SyncState.error
            ? context.c.expense
            : context.c.income,
      ),
      title: Text(svc.user?.email ?? ''),
      subtitle: Text(syncLabel(svc)),
    ),
    if (svc.state == SyncState.error && svc.lastError != null)
      Text(
        svc.lastError!,
        style: TextStyle(color: context.c.expense, fontSize: 13),
      ),
    if (svc.state != SyncState.syncing && svc.repo.pending > 0)
      Text(
        '${svc.repo.pending} perubahan belum terkirim. Dicoba lagi otomatis '
        'selama aplikasi terbuka.',
        style: TextStyle(color: context.c.mute, fontSize: 13),
      ),
    if (svc.notice != null)
      Text(svc.notice!, style: TextStyle(color: context.c.gold, fontSize: 13)),
    const SizedBox(height: 4),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: svc.repo.settings.syncPhotos,
      onChanged: (v) => run(() => svc.setPhotos(v)),
      title: const Text('Ikutkan foto struk'),
      subtitle: Text(
        svc.repo.settings.syncPhotos
            ? 'Salinan kecilnya dikirim terenkripsi. Nyalakan juga di '
                  'perangkat lain.'
            : 'Perbarui Celengin di semua perangkat dulu sebelum dinyalakan.',
      ),
    ),
    if (Device.supported)
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: svc.repo.settings.syncWifiOnly,
        onChanged: (v) => run(() async {
          svc.repo.settings.syncWifiOnly = v;
          await svc.repo.saveSettings();
          if (!v) unawaited(svc.syncNow());
        }),
        title: const Text('Hemat kuota'),
        subtitle: Text(
          svc.heldForData
              ? 'Sedang memakai data seluler, jadi sinkron menunggu Wi-Fi. '
                    'Tombol di bawah tetap menyinkronkan sekarang.'
              : 'Sinkron otomatis hanya lewat Wi-Fi, tidak lewat data seluler '
                    'atau hotspot.',
        ),
      ),
    if (svc.photosFull)
      Text(
        'Ruang foto di server sudah penuh. Foto yang belum terkirim tetap ada '
        'di perangkat ini.',
        style: TextStyle(color: context.c.gold, fontSize: 13),
      ),
    const SizedBox(height: 10),
    FilledButton.icon(
      onPressed: svc.state == SyncState.syncing
          ? null
          : () => svc.syncNow(manual: true),
      icon: const Icon(PhB.arrowsClockwise),
      label: const Text('Sinkronkan sekarang'),
    ),
    const SizedBox(height: 8),
    OutlinedButton(
      onPressed: busy ? null : () => run(svc.signOut),
      child: const Text('Keluar dari perangkat ini'),
    ),
    const SizedBox(height: 6),
    Text(
      'Keluar tidak menghapus catatan di perangkat ini maupun di server.',
      style: TextStyle(color: context.c.mute, fontSize: 13),
    ),
    const SizedBox(height: 14),
    ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(PhR.key),
      title: const Text('Kode pemulihan'),
      subtitle: const Text('Cadangan bila lupa kata sandi sinkron'),
      onTap: () async {
        if (await confirmIdentity(context, 'Lihat kode pemulihan') &&
            context.mounted) {
          unawaited(openRecoveryCode(context));
        }
      },
    ),
    ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(PhR.password),
      title: const Text('Ganti kata sandi sinkron'),
      subtitle: const Text('Juga bila kata sandi lama terlupa'),
      onTap: svc.state == SyncState.syncing
          ? null
          : () async {
              if (await confirmIdentity(context, 'Ganti kata sandi sinkron') &&
                  context.mounted) {
                unawaited(openChangePassphrase(context));
              }
            },
    ),
    ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(PhR.trash, color: context.c.expense),
      title: Text(
        'Hapus akun & data server',
        style: TextStyle(color: context.c.expense),
      ),
      subtitle: const Text('Catatan di perangkat ini tetap ada'),
      onTap: () async {
        if (await confirmIdentity(context, 'Hapus akun sinkron') &&
            context.mounted) {
          unawaited(openDeleteAccount(context));
        }
      },
    ),
  ];
}
