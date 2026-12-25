import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/repository.dart';
import '../../domain/errors.dart';
import '../../platform/backup.dart';
import '../../platform/files.dart';
import '../widgets/common.dart';
import 'managers.dart';

Future<void> openRestore(BuildContext c) =>
    showPanel(c, (_) => const RestoreSheet());

/// Isi cadangan dalam satu kalimat, mis. "1.240 transaksi dan 5 dompet,
/// catatan terakhir 24 Des 2026".
String backupSummary(BackupInfo i) =>
    '${NumberFormat.decimalPattern('id_ID').format(i.txns)} transaksi dan ${i.accounts} dompet'
    '${i.photos == 0 ? '' : ', ${i.photos} foto struk'}'
    '${i.lastTxn == null ? '' : ', catatan terakhir ${fdate(i.lastTxn!)}'}';

/// Memberi tahu hasil pemulihan, dengan tombol untuk membatalkannya bila
/// keadaan sebelumnya tersimpan.
void showRestored(BuildContext c, Restored done, [String from = '']) {
  final repo = AppScope.read(c);
  final bar = ScaffoldMessenger.of(c);
  bar
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(restoredMessage(done, from)),
        duration: Duration(seconds: done.canUndo ? 10 : 4),
        persist: false,
        action: !done.canUndo
            ? null
            : SnackBarAction(
                label: 'Batalkan',
                onPressed: () => once('pulihkan', () async {
                  String msg;
                  try {
                    msg = await undoRestore(repo)
                        ? 'Pemulihan dibatalkan'
                        : 'Salinan sebelum pemulihan tidak ditemukan';
                  } catch (e) {
                    msg = friendlyError(e);
                  }
                  bar.showSnackBar(SnackBar(content: Text(msg)));
                }),
              ),
      ),
    );
}

/// Mengembalikan keadaan sebelum pemulihan terakhir.
Future<bool> undoRestore(Repository r) async {
  final undo = (await listLocalBackups()).where((b) => b.undo).firstOrNull;
  if (undo == null) return false;
  await restoreData(r, readBackup(await readLocalBackup(undo)));
  return true;
}

class RestoreSheet extends StatefulWidget {
  const RestoreSheet({super.key});
  @override
  State<RestoreSheet> createState() => _RestoreSheetState();
}

class _RestoreSheetState extends State<RestoreSheet> {
  final ctl = TextEditingController();

  /// Cadangan yang dipilih. Isinya bisa beberapa MB, jadi tidak ditaruh di
  /// kolom teks (menggambar teks sebesar itu membuat aplikasi macet).
  (String, BackupData, BackupInfo)? file;
  List<LocalBackup> local = const [];
  String? err;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    listLocalBackups()
        .then((l) {
          if (mounted) setState(() => local = l);
        })
        .catchError((Object e) => debugPrint('Daftar cadangan: $e'));
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  Future<void> _choose(Future<(String, BackupData)?> Function() get) async {
    try {
      final f = await get();
      if (f == null || !mounted) return;
      final info = inspectBackup(f.$2);
      setState(() {
        file = (f.$1, f.$2, info);
        err = null;
      });
    } catch (e) {
      if (mounted) setState(() => err = friendlyError(e));
    }
  }

  static String _name(LocalBackup b) =>
      b.undo ? 'Sebelum pemulihan terakhir' : '${relDay(b.at)}, ${ftime(b.at)}';

  Future<void> _restore() async {
    final r = context.repo;
    setState(() {
      busy = true;
      err = null;
    });
    try {
      final done = await restoreData(r, file?.$2 ?? BackupData(ctl.text));
      if (!mounted) return;
      // Dibaca sebelum lembarnya ditutup; bilahnya tampil di layar di bawahnya.
      showRestored(context, done);
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          err = friendlyError(e);
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader('Pulihkan cadangan'),
      panelBody([
        Text(
          'Data yang sama ditimpa isi cadangan. Catatan yang dibuat '
          'setelahnya tetap ada.',
          style: TextStyle(color: context.c.mute),
        ),
        const SizedBox(height: 12),
        if (file != null) ..._chosen(file!) else ..._sources(),
        if (err != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(err!, style: TextStyle(color: context.c.expense)),
          ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: busy || (file == null && ctl.text.trim().isEmpty)
              ? null
              : () => once('pulihkan', _restore),
          icon: const Icon(PhR.clockCounterClockwise),
          label: Text(busy ? 'Memulihkan…' : 'Pulihkan'),
        ),
      ]),
    ],
  );

  List<Widget> _chosen((String, BackupData, BackupInfo) f) => [
    ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const IconTile(icon: 'restore', color: 0xFF1C7ED6),
      title: Text(f.$1, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        f.$3.undo
            ? '${backupSummary(f.$3)}. Data yang ditambahkan pemulihan '
                  'terakhir dihapus lagi.'
            : backupSummary(f.$3),
      ),
    ),
    TextButton(
      onPressed: busy ? null : () => setState(() => file = null),
      child: const Text('Pilih cadangan lain'),
    ),
  ];

  List<Widget> _sources() => [
    if (local.isNotEmpty) ...[
      Text(
        'Tersimpan di perangkat ini',
        style: Theme.of(context).textTheme.titleSmall,
      ),
      for (final b in local)
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: Icon(
            b.undo ? PhR.clockCounterClockwise : PhR.calendarBlank,
            color: context.c.mute,
          ),
          title: Text(_name(b)),
          subtitle: Text(
            '${b.undo ? '${fdate(b.at)}, ' : ''}'
            '${(b.size / 1024).toStringAsFixed(0)} KB, tanpa foto struk',
          ),
          trailing: Icon(PhB.caretRight, size: 16, color: context.c.faint),
          onTap: busy
              ? null
              : () => _choose(
                  () async => (_name(b), readBackup(await readLocalBackup(b))),
                ),
        ),
      const SizedBox(height: 8),
    ],
    OutlinedButton.icon(
      onPressed: busy ? null : () => _choose(pickBackup),
      icon: const Icon(PhB.folderOpen),
      label: const Text('Pilih berkas cadangan'),
    ),
    const SizedBox(height: 4),
    Text(
      'Berkas .zip, .json, atau .json.gz${kIsWeb ? '' : ' dari Google Drive'}',
      style: TextStyle(color: context.c.mute, fontSize: 12.5),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: ctl,
      maxLines: 3,
      onChanged: (_) => setState(() {}),
      decoration: const InputDecoration(
        labelText: 'Atau tempel isi cadangan',
        alignLabelWithHint: true,
      ),
      style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
    ),
  ];
}
