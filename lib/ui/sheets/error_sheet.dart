import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../platform/error_log.dart';
import '../widgets/common.dart';
import 'form_parts.dart';

Future<void> openErrorLog(BuildContext c) =>
    showPanel(c, (_) => const ErrorSheet());

/// Daftar galat yang tersimpan di perangkat ini.
class ErrorSheet extends StatefulWidget {
  const ErrorSheet({super.key});
  @override
  State<ErrorSheet> createState() => _ErrorSheetState();
}

class _ErrorSheetState extends State<ErrorSheet> {
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final list = r.errors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Catatan galat',
          subtitle: 'Hanya di perangkat ini, tidak dikirim ke mana pun',
        ),
        panelBody([
          if (list.isEmpty)
            const EmptyState(
              icon: 'shield',
              mood: Mood.happy,
              title: 'Tidak ada masalah',
              subtitle: 'Bila aplikasi bermasalah, jejaknya muncul di sini',
            )
          else ...[
            Text(
              'Berisi jenis galat dan jejak kode, tanpa isi catatanmu. Salin '
              'lalu kirim ke pembuat aplikasi bila ingin melaporkan masalah.',
              style: TextStyle(color: context.c.mute, height: 1.45),
            ),
            const SizedBox(height: 8),
            for (final e in list)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${e['what']}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(_when(e)),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(text: ErrorLog.export(r)),
                );
                if (context.mounted) toast(context, 'Disalin');
              },
              icon: const Icon(PhR.copy),
              label: const Text('Salin semua'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () async {
                setState(() => r.errors = []);
                await r.saveErrors();
              },
              child: const Text('Hapus catatan galat'),
            ),
          ],
        ]),
      ],
    );
  }

  String _when(Map<String, dynamic> e) {
    final t = DateTime.tryParse('${e['at']}');
    return [
      if (t != null) '${fdate(t)} ${ftime(t)}',
      'v${e['v']}',
      if (e['n'] is num && (e['n'] as num) > 1) '${e['n']} kali',
    ].join(' · ');
  }
}
