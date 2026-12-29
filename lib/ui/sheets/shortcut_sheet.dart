import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/theme.dart';
import '../widgets/common.dart';
import 'form_parts.dart' show panelBody;

/// Perangkat yang biasanya punya papan ketik.
bool get hasKeyboard =>
    kIsWeb ||
    switch (defaultTargetPlatform) {
      TargetPlatform.windows ||
      TargetPlatform.linux ||
      TargetPlatform.macOS => true,
      _ => false,
    };

/// Ctrl+N dan Ctrl+F di peramban milik perambannya sendiri.
List<(String, String)> shortcuts({required bool web, required bool mac}) => [
  ('N', 'Catat baru'),
  ('Q', 'Catat cepat dari kalimat'),
  ('/', 'Cari di semua catatan'),
  ('A', 'Asisten'),
  ('1 - 5', 'Pindah tab'),
  if (!web) ...[
    ('${mac ? '⌘' : 'Ctrl'} N', 'Catat baru, juga saat sedang mengetik'),
    ('${mac ? '⌘' : 'Ctrl'} F', 'Cari, juga saat sedang mengetik'),
  ],
  ('Esc', 'Tutup lembar'),
  ('F1', 'Daftar pintasan ini'),
];

Future<void> openShortcuts(BuildContext c) => showPanel(c, (ctx) {
  final col = ctx.c;
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader('Pintasan keyboard'),
      panelBody([
        for (final (key, what) in shortcuts(
          web: kIsWeb,
          mac: defaultTargetPlatform == TargetPlatform.macOS,
        ))
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(child: Text(what)),
                  const SizedBox(width: 12),
                  Container(
                    constraints: const BoxConstraints(minWidth: 36),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: col.soft,
                      borderRadius: ctx.look.small,
                      border: Border.all(color: col.line),
                    ),
                    child: Text(
                      key,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ]),
    ],
  );
}, maxWidth: 460);
