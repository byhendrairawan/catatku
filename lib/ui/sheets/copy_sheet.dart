import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/theme.dart';
import '../widgets/common.dart';
import 'form_parts.dart';

class CopySheet extends StatelessWidget {
  const CopySheet({
    super.key,
    required this.title,
    required this.text,
    required this.note,
  });
  final String title, text, note;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(title),
      panelBody([
        Text(note, style: TextStyle(color: context.c.mute)),
        const SizedBox(height: 8),
        Container(
          height: 220,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: context.c.surface,
            borderRadius: context.look.small,
            border: Border.all(color: context.c.line),
          ),
          child: SingleChildScrollView(
            child: SelectableText(
              text,
              style: const TextStyle(fontFamily: kMono, fontSize: 12),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted) toast(context, 'Disalin');
          },
          icon: const Icon(PhR.copy),
          label: const Text('Salin'),
        ),
      ]),
    ],
  );
}
