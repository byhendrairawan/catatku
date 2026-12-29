/// Pilihan ikon aplikasi dan tombol pengaturan cepat (Android).
library;

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/theme.dart';
import '../../platform/device.dart';
import '../widgets/common.dart';
import 'form_parts.dart' show panelBody;

Future<void> openAppIcons(BuildContext context) =>
    showPanel(context, (_) => const AppIconSheet());

class AppIconSheet extends StatefulWidget {
  const AppIconSheet({super.key});
  @override
  State<AppIconSheet> createState() => _AppIconSheetState();
}

class _AppIconSheetState extends State<AppIconSheet> {
  String? on;

  @override
  void initState() {
    super.initState();
    Device.icon().then((v) => mounted ? setState(() => on = v) : null);
  }

  Future<void> _pick(String name, String label) => once(context, () async {
    if (name == on) return;
    final ok = await Device.setIcon(name);
    if (!mounted) return;
    if (ok) setState(() => on = name);
    toast(
      context,
      ok
          ? 'Ikon $label dipasang. Bisa perlu beberapa detik.'
          : 'Ikonnya belum bisa diganti di HP ini',
    );
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Ikon aplikasi'),
        panelBody([
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final (name, label) in appIcons)
                Semantics(
                  button: true,
                  selected: on == name,
                  label: 'Ikon $label',
                  excludeSemantics: true,
                  child: InkWell(
                    borderRadius: context.look.small,
                    onTap: () => _pick(name, label),
                    child: Container(
                      width: 140,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: on == name ? c.brandSoft : c.surface,
                        borderRadius: context.look.small,
                        border: Border.all(
                          color: on == name ? c.brand : c.line,
                          width: on == name ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        children: [
                          Image.asset(
                            'assets/brand/ikon-$name.png',
                            width: 72,
                            height: 72,
                            excludeFromSemantics: true,
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (on == name) ...[
                                Icon(PhB.check, size: 14, color: c.brand),
                                const SizedBox(width: 4),
                              ],
                              Flexible(
                                child: Text(
                                  label,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Di sebagian HP, ikon di layar utama perlu ditaruh ulang setelah '
            'diganti.',
            style: TextStyle(color: c.mute, fontSize: 13),
          ),
        ]),
      ],
    );
  }
}

/// Memasang tombol "Catat" di pengaturan cepat.
Future<void> addQuickTile(BuildContext context) async {
  final got = await Device.addTile();
  if (!context.mounted) return;
  switch (got) {
    case TileAsk.added:
      toast(context, 'Terpasang. Tarik layar dari atas, lalu ketuk Catat.');
    case TileAsk.there:
      toast(context, 'Tombolnya sudah terpasang');
    case TileAsk.no:
      break;
    case TileAsk.manual:
      await showPop<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Pasang tombol Catat'),
          content: const Text(
            'Tarik layar dari atas sampai pengaturan cepat terbuka penuh, '
            'ketuk tombol ubah (gambar pensil), lalu seret tombol "Catat" ke '
            'atas.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Mengerti'),
            ),
          ],
        ),
      );
  }
}
