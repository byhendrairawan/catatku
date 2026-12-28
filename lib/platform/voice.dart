/// Mendengarkan ucapan lewat pengenal suara milik perangkat atau peramban.
library;

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Kenapa mendengarkan berhenti sebelum ada hasilnya.
enum VoiceError { denied, missing, silent, offline, other }

/// Satu sesi mendengarkan. Diganti tiruannya di tes.
class Voice {
  static Voice instance = Voice();

  /// Linux belum punya pengenal suara yang bisa dipakai.
  static bool get supported =>
      kIsWeb || defaultTargetPlatform != TargetPlatform.linux;

  final _speech = SpeechToText();
  void Function()? _onEnd;
  void Function(VoiceError e)? _onError;

  /// Mulai mendengarkan. [onText] menerima seluruh ucapan sesi ini setiap kali
  /// bertambah, [onEnd] dipanggil saat berhenti dengan cara apa pun.
  Future<void> start({
    required void Function(String text) onText,
    required void Function() onEnd,
    required void Function(VoiceError e) onError,
  }) async {
    _onEnd = onEnd;
    _onError = onError;
    try {
      final ok = await _speech.initialize(
        onStatus: (s) {
          if (s == SpeechToText.doneStatus) _end();
        },
        onError: (e) => _fail(_reason(e.errorMsg)),
        // Tanpa izin Bluetooth: mikrofon HP sudah cukup.
        options: [SpeechToText.androidNoBluetooth],
      );
      if (!ok) {
        return _fail(
          await _speech.hasPermission ? VoiceError.missing : VoiceError.denied,
        );
      }
      await _speech.listen(
        onResult: (r) => onText(r.recognizedWords),
        listenOptions: SpeechListenOptions(
          localeId: 'id_ID',
          listenMode: ListenMode.dictation,
          cancelOnError: true,
          pauseFor: const Duration(seconds: 4),
          listenFor: const Duration(minutes: 1),
        ),
      );
    } catch (e) {
      // Isi ucapan tidak boleh ikut ke catatan galat.
      debugPrint('Pengenal suara: ${e.runtimeType}');
      _fail(VoiceError.missing);
    }
  }

  /// Selesai bicara: hasil terakhirnya masih dikirim.
  Future<void> stop() => _speech.stop();

  /// Berhenti tanpa hasil, mis. lembarnya ditutup.
  Future<void> cancel() {
    _onEnd = _onError = null;
    return _speech.cancel();
  }

  void _end() {
    final f = _onEnd;
    _onEnd = _onError = null;
    f?.call();
  }

  void _fail(VoiceError e) {
    _onError?.call(e);
    _end();
  }

  static VoiceError _reason(String code) => switch (code) {
    'error_permission' ||
    'error_audio_error' ||
    'not-allowed' ||
    'service-not-allowed' => VoiceError.denied,
    'error_no_match' ||
    'error_speech_timeout' ||
    'no-speech' => VoiceError.silent,
    'error_network' ||
    'error_network_timeout' ||
    'error_server' ||
    'network' => VoiceError.offline,
    'error_language_not_supported' ||
    'error_language_unavailable' ||
    'language-not-supported' => VoiceError.missing,
    _ => VoiceError.other,
  };
}
