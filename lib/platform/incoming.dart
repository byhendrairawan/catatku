/// Titipan dari luar Celengin di Android: yang dibagikan aplikasi lain lewat
/// menu Bagikan, dan notifikasi transaksi dari aplikasi bank.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

const _share = MethodChannel('catatku/share');
const _bank = MethodChannel('catatku/bank');

/// Satu foto atau teks yang dibagikan ke Celengin.
typedef SharedItem = ({Uint8List? image, String? text});

/// [onItem] dipanggil untuk setiap yang dibagikan, termasuk yang membuka
/// aplikasinya.
void listenShare(void Function(SharedItem item) onItem) {
  if (!_android) return;
  Future<void> take() async {
    try {
      final m = await _share.invokeMapMethod<String, Object?>('take');
      if (m == null) return;
      onItem((image: m['image'] as Uint8List?, text: m['text'] as String?));
    } catch (e) {
      debugPrint('Isi yang dibagikan tidak terbaca: ${e.runtimeType}');
    }
  }

  _share.setMethodCallHandler((_) => take());
  take();
}

/// Notifikasi bank yang dititipkan layanan Android (lihat BankListener.kt).
typedef RawBankNotice = ({String app, String text, DateTime at});

class BankNotices {
  BankNotices._();
  static bool get supported => _android;

  static Future<T?> _call<T>(String method, [Object? arg]) async {
    if (!supported) return null;
    try {
      return await _bank.invokeMethod<T>(method, arg);
    } catch (e) {
      // Isi notifikasi tidak boleh ikut ke catatan galat.
      debugPrint('Notifikasi bank ($method): ${e.runtimeType}');
      return null;
    }
  }

  /// Menyalakan atau mematikan layanannya. Selama mati, Celengin tidak bisa
  /// diberi akses notifikasi sama sekali.
  static Future<void> setOn(bool on) => _call<void>('setOn', on);

  /// Akses notifikasi sudah diberikan di pengaturan HP.
  static Future<bool> allowed() async => await _call<bool>('allowed') ?? false;

  static Future<bool> openAccess() async =>
      await _call<bool>('openAccess') ?? false;
  static Future<bool> openAppInfo() async =>
      await _call<bool>('openAppInfo') ?? false;

  /// Mengambil semua titipan dan mengosongkannya.
  static Future<List<RawBankNotice>> take() async => [
    for (final x in await _call<List<Object?>>('take') ?? const [])
      if (x case {
        'app': final String app,
        'text': final String text,
        'at': final int at,
      })
        (app: app, text: text, at: DateTime.fromMillisecondsSinceEpoch(at)),
  ];
}
