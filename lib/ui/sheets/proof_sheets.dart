import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../domain/errors.dart';
import '../../platform/attach.dart';
import '../widgets/common.dart';

Future<void> showReceipt(BuildContext context, String ref) => showPop(
  context: context,
  builder: (ctx) => Dialog(
    clipBehavior: Clip.antiAlias,
    child: Stack(
      children: [
        InteractiveViewer(child: receiptImage(ref, fit: BoxFit.contain)),
        Positioned(
          top: 8,
          right: 8,
          child: IconButton.filledTonal(
            tooltip: 'Tutup',
            onPressed: () => Navigator.pop(ctx),
            icon: const Icon(PhB.x),
          ),
        ),
      ],
    ),
  ),
);

enum ProofAction { view, read, scan, camera, file, remove }

/// Menanyakan apa yang dilakukan dengan bukti transaksi. Di komputer tanpa
/// kamera langsung ke pemilih berkas, karena tidak ada yang perlu dipilih.
Future<ProofAction?> askProof(
  BuildContext context, {
  required bool attached,
  bool scan = false,
}) async {
  final cam = canUseCamera;
  if (!attached && !cam && !scan) return ProofAction.file;
  final items = <(ProofAction, IconData, String)>[
    if (attached) (ProofAction.view, PhR.eye, 'Lihat bukti'),
    if (scan && attached)
      (ProofAction.read, PhR.scan, 'Baca bukti ini, isi otomatis'),
    if (scan) (ProofAction.scan, PhR.scan, 'Scan struk, isi otomatis'),
    if (cam) (ProofAction.camera, PhR.camera, 'Ambil foto'),
    (
      ProofAction.file,
      PhB.image,
      cam
          ? 'Pilih dari galeri'
          : attached
          ? 'Ganti dengan gambar lain'
          : 'Lampirkan gambar saja',
    ),
    if (attached) (ProofAction.remove, PhR.trash, 'Lepas bukti'),
  ];
  return showModalBottomSheet<ProofAction>(
    context: context,
    sheetAnimationStyle: Motion.sheet,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Bukti transaksi'),
              subtitle: Text('Struk, nota, atau tangkapan layar transfer'),
            ),
            for (final (a, icon, label) in items)
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                onTap: () => Navigator.pop(ctx, a),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Mengambil gambar bukti untuk catatan [id]. Null bila dibatalkan atau gagal.
Future<String?> pickProof(
  BuildContext context,
  String id, {
  required bool camera,
}) async {
  try {
    return await pickReceipt(id, camera: camera);
  } catch (e) {
    if (context.mounted) {
      toast(context, 'Bukti tidak bisa dilampirkan. ${friendlyError(e)}');
    }
    return null;
  }
}
