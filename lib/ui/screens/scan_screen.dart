/// Memindai barcode dengan kamera, untuk kasir dan kode barang.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/theme.dart';
import '../../domain/pos.dart';
import '../widgets/common.dart';

/// Hasil satu pindaian yang ditampilkan di bawah kamera. [actionLabel]
/// menutup kamera lalu mengembalikan [code] ke pemanggil.
class ScanReply {
  const ScanReply(this.text, {this.ok = true, this.actionLabel});
  final String text;
  final bool ok;
  final String? actionLabel;
}

/// Memindai satu kode, lalu kembali. Null bila dibatalkan.
Future<String?> scanOnce(BuildContext context) =>
    pushScreen<String>(context, (_) => const ScanScreen());

/// Memindai terus sampai ditutup. [onCode] dipanggil untuk tiap barang.
/// Mengembalikan kode yang ditindaklanjuti lewat [ScanReply.actionLabel].
Future<String?> scanMany(
  BuildContext context,
  ScanReply Function(String code) onCode,
) => pushScreen<String>(context, (_) => ScanScreen(onCode: onCode));

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key, this.onCode, this.camera});
  final ScanReply Function(String code)? onCode;

  /// Pengganti kamera di tes.
  final Widget Function(ValueChanged<String> seen)? camera;

  @override
  State<ScanScreen> createState() => ScanScreenState();
}

class ScanScreenState extends State<ScanScreen> {
  late final MobileScannerController? _camera = widget.camera != null
      ? null
      : MobileScannerController(
          formats: const [
            BarcodeFormat.ean13,
            BarcodeFormat.ean8,
            BarcodeFormat.upcA,
            BarcodeFormat.upcE,
            BarcodeFormat.code128,
            BarcodeFormat.code39,
            BarcodeFormat.itf14,
            BarcodeFormat.qrCode,
          ],
        );
  final _gate = ScanGate();
  ScanReply? _reply;
  String _code = '';
  bool _done = false;

  @override
  void dispose() {
    unawaited(_camera?.dispose());
    super.dispose();
  }

  void _seen(String raw) {
    final code = raw.trim();
    if (_done || !mounted || code.isEmpty) return;
    if (!_gate.accept(code, DateTime.now())) return;
    haptic(context);
    final fn = widget.onCode;
    if (fn == null) {
      _done = true;
      Navigator.of(context).pop(code);
      return;
    }
    final reply = fn(code);
    setState(() {
      _code = code;
      _reply = reply;
    });
  }

  @override
  Widget build(BuildContext context) {
    final reply = _reply;
    final camera = _camera;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pindai barcode'),
        actions: [
          if (camera != null)
            ValueListenableBuilder(
              valueListenable: camera,
              builder: (context, s, _) => s.torchState == TorchState.unavailable
                  ? const SizedBox.shrink()
                  : IconButton(
                      tooltip: s.torchState == TorchState.on
                          ? 'Matikan lampu'
                          : 'Nyalakan lampu',
                      icon: const Icon(PhB.lightning),
                      onPressed: () => unawaited(camera.toggleTorch()),
                    ),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: context.look.small,
                  child: camera == null
                      ? widget.camera!(_seen)
                      : MobileScanner(
                          controller: camera,
                          onDetect: (x) {
                            for (final b in x.barcodes) {
                              final v = b.rawValue;
                              if (v != null) return _seen(v);
                            }
                          },
                          placeholderBuilder: (_) =>
                              ColoredBox(color: context.c.surface),
                          errorBuilder: (_, e) => ScanTrouble(
                            denied:
                                e.errorCode ==
                                MobileScannerErrorCode.permissionDenied,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              AppCard(
                child: Semantics(
                  liveRegion: true,
                  child: Row(
                    children: [
                      Icon(
                        reply == null
                            ? PhR.scan
                            : reply.ok
                            ? PhF.checkCircle
                            : PhF.warningCircle,
                        color: reply == null
                            ? context.c.mute
                            : reply.ok
                            ? context.c.income
                            : context.c.gold,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          reply?.text ?? 'Arahkan kamera ke barcode barang.',
                        ),
                      ),
                      if (reply?.actionLabel case final label?)
                        LinkButton(
                          label,
                          onPressed: () => Navigator.of(context).pop(_code),
                        ),
                    ],
                  ),
                ),
              ),
              if (widget.onCode != null) ...[
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Selesai'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Kamera tidak bisa dipakai: belum diizinkan, atau perangkatnya tidak punya.
class ScanTrouble extends StatelessWidget {
  const ScanTrouble({super.key, required this.denied});
  final bool denied;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.c.surface,
    child: Center(
      child: SingleChildScrollView(
        child: EmptyState(
          icon: 'camera',
          title: denied
              ? 'Kamera belum diizinkan'
              : 'Kamera belum bisa dipakai',
          subtitle: denied
              ? 'Izinkan kamera untuk Celengin di pengaturan perangkat, lalu buka lagi halaman ini.'
              : 'Kode barang tetap bisa diketik atau dipindai dengan alat pindai.',
        ),
      ),
    ),
  );
}
