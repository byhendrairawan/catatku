import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/theme.dart';
import '../../platform/sync.dart';
import '../widgets/common.dart';
import 'managers.dart';

/// Pesan galat yang ramah dari pengecualian Supabase atau [SyncFailure].
String friendlyError(Object e) {
  final m = '$e';
  if (m.contains('Invalid login credentials')) {
    return 'Email atau kata sandi akun salah.';
  }
  if (m.contains('Email not confirmed')) {
    return 'Email belum dikonfirmasi. Buka tautan di email dulu.';
  }
  if (m.contains('already registered')) {
    return 'Email ini sudah terdaftar. Silakan masuk.';
  }
  if (m.contains('rate limit')) {
    return 'Terlalu banyak email terkirim. Coba lagi sekitar satu jam lagi.';
  }
  if (m.contains('code verifier') || m.contains('PKCE')) {
    return 'Tautan harus dibuka di perangkat yang sama dengan tempat meminta '
        'atur ulang. Kirim ulang email dari perangkat ini.';
  }
  if (m.contains('expired') || m.contains('invalid flow state')) {
    return 'Tautan sudah kedaluwarsa atau sudah dipakai. Kirim ulang email.';
  }
  if (m.contains('should be different')) {
    return 'Kata sandi baru harus berbeda dari yang lama.';
  }
  return m.replaceFirst('AuthApiException', '').trim();
}

/// Kerangka sederhana untuk lembar bertahap dengan tombol utama.
mixin _Busy<T extends StatefulWidget> on State<T> {
  bool busy = false;
  String? err;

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
    if (mounted) setState(() => busy = false);
  }

  Widget errorText(BuildContext context) => err == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(err!, style: TextStyle(color: context.c.expense)),
        );
}

// ---------------------------------------------------------------- lupa sandi akun
Future<void> openForgotPassword(BuildContext c, String email) =>
    showPanel(c, (_) => ForgotPasswordSheet(email: email));

/// Atur ulang kata sandi akun tanpa halaman web: pengguna membuka tautan di
/// email, lalu menempelkan alamat halaman yang terbuka ke aplikasi.
class ForgotPasswordSheet extends StatefulWidget {
  const ForgotPasswordSheet({super.key, this.email = ''});
  final String email;
  @override
  State<ForgotPasswordSheet> createState() => _ForgotPasswordSheetState();
}

class _ForgotPasswordSheetState extends State<ForgotPasswordSheet> with _Busy {
  late final email = TextEditingController(text: widget.email);
  final link = TextEditingController();
  final pass = TextEditingController();
  bool sent = false;

  @override
  Widget build(BuildContext context) {
    final svc = SyncService.instance!;
    final mute = TextStyle(color: context.c.mute, fontSize: 13);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Lupa kata sandi akun'),
        panelBody([
          Text(
            'Ini untuk kata sandi akun (masuk). Catatan Anda tetap aman: '
            'isinya dikunci kata sandi sinkron yang berbeda.',
            style: mute,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email akun'),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: busy
                ? null
                : () => run(() async {
                    await svc.resetPassword(email.text);
                    setState(() => sent = true);
                  }),
            child: Text(sent ? 'Kirim ulang email' : 'Kirim email atur ulang'),
          ),
          if (sent) ...[
            const SizedBox(height: 16),
            Text(
              '1. Buka email "Reset Your Password" di perangkat ini, lalu '
              'ketuk tautannya.\n'
              '2. Halaman yang terbuka boleh kosong atau gagal dimuat. Salin '
              'alamat lengkapnya dari bilah alamat browser.\n'
              '3. Tempel di bawah dan buat kata sandi akun baru.',
              style: TextStyle(color: context.c.ink, height: 1.45),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: link,
              decoration: const InputDecoration(
                labelText: 'Alamat halaman dari tautan email',
                hintText: 'https://…?code=…',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: pass,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Kata sandi akun baru',
                helperText: 'Minimal 8 karakter',
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: busy
                  ? null
                  : () => run(() async {
                      if (pass.text.length < 8) {
                        throw 'Kata sandi akun minimal 8 karakter';
                      }
                      await svc.recoverWithLink(link.text, pass.text);
                      if (context.mounted) {
                        Navigator.pop(context);
                        toast(
                          context,
                          'Kata sandi akun diganti, Anda sudah masuk',
                        );
                      }
                    }),
              child: Text(busy ? 'Memproses…' : 'Simpan kata sandi baru'),
            ),
          ],
          errorText(context),
        ]),
      ],
    );
  }
}

// ---------------------------------------------------------------- kode pemulihan
Future<void> openRecoveryCode(BuildContext c) =>
    showPanel(c, (_) => const RecoveryCodeSheet());

class RecoveryCodeSheet extends StatelessWidget {
  const RecoveryCodeSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final svc = SyncService.instance!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Kode pemulihan'),
        panelBody([
          Text(
            'Simpan kode ini di tempat aman (pengelola kata sandi, atau ditulis '
            'di kertas). Bila lupa kata sandi sinkron, kode ini bisa dipakai '
            'sebagai gantinya di perangkat mana pun. Siapa pun yang memegang '
            'kode ini bisa membuka catatan Anda, jadi jangan dibagikan.',
            style: TextStyle(color: context.c.ink, height: 1.45),
          ),
          const SizedBox(height: 14),
          FutureBuilder<String?>(
            future: svc.recoveryCode(),
            builder: (context, snap) {
              final code = snap.data;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: context.c.brand.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: SelectableText(
                      code ?? '…',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 16,
                        height: 1.6,
                        letterSpacing: .5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: code == null
                        ? null
                        : () async {
                            await Clipboard.setData(ClipboardData(text: code));
                            if (context.mounted) toast(context, 'Kode disalin');
                          },
                    icon: const Icon(PhR.copy),
                    label: const Text('Salin kode'),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          Text(
            'Kode berubah bila kata sandi sinkron diganti.',
            style: TextStyle(color: context.c.mute, fontSize: 12.5),
          ),
        ]),
      ],
    );
  }
}

// ---------------------------------------------------------------- ganti kata sandi sinkron
Future<void> openChangePassphrase(BuildContext c) =>
    showPanel(c, (_) => const ChangePassphraseSheet());

class ChangePassphraseSheet extends StatefulWidget {
  const ChangePassphraseSheet({super.key});
  @override
  State<ChangePassphraseSheet> createState() => _ChangePassphraseSheetState();
}

class _ChangePassphraseSheetState extends State<ChangePassphraseSheet>
    with _Busy {
  final pass = TextEditingController();
  final pass2 = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final svc = SyncService.instance!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Ganti kata sandi sinkron'),
        panelBody([
          Text(
            'Bisa dipakai juga bila kata sandi lama terlupa, selama perangkat '
            'ini masih tersinkron. Semua catatan dienkripsi ulang dari '
            'perangkat ini, lalu perangkat lain diminta kata sandi yang baru. '
            'Kode pemulihan lama tidak berlaku lagi.',
            style: TextStyle(color: context.c.ink, height: 1.45),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: pass,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Kata sandi sinkron baru',
              helperText: 'Minimal 8 karakter, makin panjang makin aman',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: pass2,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Ulangi kata sandi'),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: busy
                ? null
                : () => run(() async {
                    if (pass.text.length < 8) throw 'Minimal 8 karakter';
                    if (pass.text != pass2.text) throw 'Kata sandi tidak sama';
                    await svc.changePassphrase(pass.text);
                    if (context.mounted) {
                      Navigator.pop(context);
                      toast(context, 'Kata sandi sinkron diganti');
                      unawaited(openRecoveryCode(context));
                    }
                  }),
            child: Text(busy ? 'Mengenkripsi ulang…' : 'Ganti kata sandi'),
          ),
          errorText(context),
        ]),
      ],
    );
  }
}

// ---------------------------------------------------------------- hapus akun
Future<void> openDeleteAccount(BuildContext c) =>
    showPanel(c, (_) => const DeleteAccountSheet());

class DeleteAccountSheet extends StatefulWidget {
  const DeleteAccountSheet({super.key});
  @override
  State<DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends State<DeleteAccountSheet> with _Busy {
  final confirm = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final svc = SyncService.instance!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Hapus akun & data server'),
        panelBody([
          Text(
            'Akun ${svc.user?.email ?? ''} beserta semua catatan terenkripsi '
            'di server akan dihapus permanen dan tidak bisa dikembalikan. '
            'Perangkat lain yang memakai akun ini akan berhenti tersinkron.\n\n'
            'Catatan di perangkat ini tetap ada. Buat cadangan dulu bila '
            'perlu (Pengaturan › Data › Cadangkan ke berkas).',
            style: TextStyle(color: context.c.ink, height: 1.45),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: confirm,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Ketik HAPUS untuk konfirmasi',
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: context.c.expense),
            onPressed: busy || confirm.text.trim().toUpperCase() != 'HAPUS'
                ? null
                : () => run(() async {
                    final full = await svc.deleteAccount();
                    if (context.mounted) {
                      Navigator.pop(context);
                      toast(
                        context,
                        full
                            ? 'Akun dan data server sudah dihapus'
                            : 'Data server dihapus. Akun login belum bisa '
                                  'dihapus otomatis; hubungi pengembang.',
                      );
                    }
                  }),
            icon: const Icon(PhR.trash),
            label: Text(busy ? 'Menghapus…' : 'Hapus permanen'),
          ),
          errorText(context),
        ]),
      ],
    );
  }
}
