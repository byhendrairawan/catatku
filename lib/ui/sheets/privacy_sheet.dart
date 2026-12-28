import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../core/version.dart';
import '../../domain/errors.dart';
import '../../platform/attach.dart';
import '../../platform/files.dart';
import '../../platform/gdrive.dart';
import '../../platform/sync.dart';
import '../widgets/common.dart';
import 'managers.dart';

/// Kebijakan privasi dibaca langsung dari PRIVACY.md yang dipaket di aplikasi,
/// jadi teks di aplikasi dan di repositori selalu sama.
Future<void> openPrivacy(BuildContext c) =>
    showPanel(c, (_) => const PrivacySheet(), maxWidth: 760);

class PrivacySheet extends StatelessWidget {
  const PrivacySheet({super.key});

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader('Kebijakan privasi'),
      FutureBuilder<String>(
        future: rootBundle.loadString('PRIVACY.md'),
        builder: (context, snap) => panelBody(
          snap.hasData
              ? markdownBlocks(context, snap.data!)
              : [const Center(child: CircularProgressIndicator())],
        ),
      ),
    ],
  );
}

/// Blok Markdown sederhana untuk dokumen berbahasa biasa: judul, paragraf,
/// daftar, dan tabel (ditampilkan sebagai daftar baris).
List<Widget> markdownBlocks(BuildContext context, String md) {
  final out = <Widget>[];
  final body = TextStyle(color: context.c.ink, fontSize: 14, height: 1.5);
  final para = <String>[];
  List<String>? header;
  String? marker; // butir daftar yang sedang dikumpulkan
  var indent = 4.0;

  void flush() {
    if (para.isEmpty) return;
    final text = para.join(' ');
    para.clear();
    if (marker == null) {
      out.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text.rich(inlineSpans(text, body)),
        ),
      );
      return;
    }
    out.add(
      Padding(
        padding: EdgeInsets.only(left: indent, bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 22, child: Text(marker!, style: body)),
            Expanded(child: Text.rich(inlineSpans(text, body))),
          ],
        ),
      ),
    );
    marker = null;
  }

  for (final raw in md.split('\n')) {
    final line = raw.trimRight();
    final t = line.trimLeft();
    if (t.isEmpty) {
      flush();
      header = null;
      continue;
    }
    final h = RegExp(r'^(#{1,4})\s+(.*)$').firstMatch(t);
    if (h != null) {
      flush();
      final level = h.group(1)!.length;
      if (level == 1) continue; // judul sudah ada di kepala panel
      out.add(
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 6),
          child: Text(
            stripInline(h.group(2)!),
            style: TextStyle(
              color: context.c.ink,
              fontSize: level == 2 ? 16.5 : 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
      continue;
    }
    if (t.startsWith('|')) {
      flush();
      final cells = t
          .substring(1, t.endsWith('|') ? t.length - 1 : t.length)
          .split('|')
          .map((c) => c.trim())
          .toList();
      if (cells.every((c) => RegExp(r'^:?-+:?$').hasMatch(c))) continue;
      if (header == null) {
        header = cells;
        continue;
      }
      final h0 = header;
      out.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8, left: 4),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${stripInline(cells.first)}\n',
                  style: body.copyWith(fontWeight: FontWeight.w700),
                ),
                for (var i = 1; i < cells.length; i++)
                  TextSpan(
                    text:
                        '${i < h0.length ? '${stripInline(h0[i])}: ' : ''}'
                        '${stripInline(cells[i])}'
                        '${i < cells.length - 1 ? '\n' : ''}',
                    style: body.copyWith(color: context.c.mute, fontSize: 13),
                  ),
              ],
            ),
          ),
        ),
      );
      continue;
    }
    final li = RegExp(r'^(?:[-*]|(\d+)\.)\s+(.*)$').firstMatch(t);
    if (li != null) {
      flush();
      marker = li.group(1) != null ? '${li.group(1)}.' : '•';
      indent = line.length - t.length > 0 ? 18.0 : 4.0;
      para.add(li.group(2)!);
      continue;
    }
    para.add(t);
  }
  flush();
  return out;
}

/// Menghapus penanda Markdown sebaris: **tebal**, `kode`, dan [teks](tautan).
String stripInline(String s) => s
    .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m.group(1)!)
    .replaceAll('**', '')
    .replaceAll('`', '');

/// Teks sebaris dengan bagian **tebal** dipertahankan.
TextSpan inlineSpans(String s, TextStyle style) {
  final clean = s
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m.group(1)!)
      .replaceAll('`', '');
  final parts = clean.split('**');
  return TextSpan(
    style: style,
    children: [
      for (var i = 0; i < parts.length; i++)
        TextSpan(
          text: parts[i],
          style: i.isOdd ? const TextStyle(fontWeight: FontWeight.w700) : null,
        ),
    ],
  );
}

// ---------------------------------------------------------------- hapus data lokal
Future<void> openWipeLocal(BuildContext c) =>
    showPanel(c, (_) => const WipeLocalSheet());

class WipeLocalSheet extends StatefulWidget {
  const WipeLocalSheet({super.key});
  @override
  State<WipeLocalSheet> createState() => _WipeLocalSheetState();
}

class _WipeLocalSheetState extends State<WipeLocalSheet> {
  final confirm = TextEditingController();
  bool busy = false, dropBackups = false;
  int backups = 0;
  String? err;

  @override
  void initState() {
    super.initState();
    countAutoBackups()
        .then((n) {
          if (mounted) setState(() => backups = n);
        })
        .catchError((Object e) => debugPrint('Hitung cadangan: $e'));
  }

  @override
  void dispose() {
    confirm.dispose();
    super.dispose();
  }

  Future<void> _wipe() async {
    final repo = context.repo;
    final sync = SyncService.instance;
    setState(() {
      busy = true;
      err = null;
    });
    try {
      // Juga saat sesi akun sudah berakhir: kunci sinkron masih tersimpan.
      if (sync != null &&
          (sync.user != null || repo.settings.extra['vault_key'] != null)) {
        await sync.signOut();
      }
      await repo.wipeLocal();
      await deleteAllReceipts();
      if (dropBackups) await deleteAutoBackups();
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, 'Semua data di perangkat ini dihapus');
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          err = 'Belum semua terhapus. ${friendlyError(e)}';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = SyncService.instance;
    final signedIn = sync?.user != null;
    final drive = context.repo.settings.driveConnected;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Hapus semua data di perangkat ini'),
        panelBody([
          Text(
            'Semua transaksi, akun, kategori, anggaran, target, utang, data '
            'usaha, dan foto struk di perangkat ini dihapus permanen, lalu '
            'aplikasi kembali ke data bawaan. Pengaturan tampilan dan PIN '
            'tetap.'
            '${signedIn ? '\n\nPerangkat ini juga akan keluar dari akun sinkron. Catatan di server dan di perangkat lain TIDAK ikut terhapus; untuk itu pakai Hapus akun & data server di menu Sinkronisasi.' : ''}'
            '${drive ? '\n\nSambungan Google Drive di perangkat ini diputus, tetapi cadangan dan foto struk di Drive tidak ikut terhapus. Hapus dari Cadangan Google Drive dulu, atau dari Drive langsung.' : ''}'
            '\n\nBuat cadangan dulu bila masih perlu.',
            style: TextStyle(color: context.c.ink, height: 1.45),
          ),
          if (backups > 0)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Hapus juga cadangan otomatis'),
              subtitle: Text(
                '$backups berkas di perangkat ini berisi salinan catatan',
              ),
              value: dropBackups,
              onChanged: busy ? null : (v) => setState(() => dropBackups = v),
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
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.c.expense),
            onPressed: busy || confirm.text.trim().toUpperCase() != 'HAPUS'
                ? null
                : () => once('hapus-semua', _wipe),
            child: Text(busy ? 'Menghapus…' : 'Hapus permanen'),
          ),
          if (err != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(err!, style: TextStyle(color: context.c.expense)),
            ),
        ]),
      ],
    );
  }
}

/// Halaman lisensi bawaan Flutter (semua paket) ditambah aset di NOTICE.md.
void openLicenses(BuildContext c) => showLicensePage(
  context: c,
  applicationName: 'Catatku',
  applicationVersion: appVersion,
  applicationLegalese:
      '© 2026 Hendra Irawan. Semua hak dilindungi.\n'
      'Logo bank/e-wallet/e-money: koleksi idn-finlogos (CC BY-NC 4.0), merek milik '
      'pemiliknya masing-masing, hanya untuk pemakaian pribadi.',
);

/// Mendaftarkan lisensi aset yang dipaket (huruf, ikon) ke halaman lisensi.
void registerAssetLicenses() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Plus Jakarta Sans',
    ], await rootBundle.loadString('assets/fonts/OFL-PlusJakartaSans.txt'));
    yield LicenseEntryWithLineBreaks(const [
      'Struk Mono (IBM Plex Mono)',
    ], await rootBundle.loadString('assets/fonts/OFL-IBMPlexMono.txt'));
    for (final (name, file) in const [
      ('Fraunces (huruf judul)', 'JudulKrem'),
      ('Barlow Semi Condensed (huruf judul)', 'JudulLaut'),
      ('Chakra Petch (huruf judul)', 'JudulUngu'),
      ('Bricolage Grotesque (huruf judul)', 'JudulSenja'),
      ('DM Serif Display (huruf judul)', 'JudulAnggrek'),
      ('Fredoka (huruf judul)', 'JudulToska'),
    ]) {
      yield LicenseEntryWithLineBreaks([
        name,
      ], await rootBundle.loadString('assets/fonts/OFL-$file.txt'));
    }
    yield LicenseEntryWithLineBreaks(const [
      'Phosphor Icons',
    ], await rootBundle.loadString('assets/fonts/LICENSE-Phosphor.txt'));
    yield LicenseEntryWithLineBreaks(const [
      'Fluent Emoji (Microsoft)',
    ], await rootBundle.loadString('assets/emoji/LICENSE-FluentEmoji.txt'));
    yield LicenseEntryWithLineBreaks(const [
      'Kenney Interface Sounds',
    ], await rootBundle.loadString('assets/sfx/LICENSE-Kenney.txt'));
  });
}
