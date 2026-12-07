import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Efek suara kecil. Gagal diam-diam (mis. di tes atau perangkat tanpa
/// pemutar audio) karena suara hanya pemanis.
enum Sfx {
  coin('koin.wav', .45),
  cheer('hore.wav', .5),
  pop('pop.wav', .4);

  const Sfx(this.file, this.volume);
  final String file;
  final double volume;

  /// Dimatikan di tes widget (tidak ada plugin audio).
  @visibleForTesting
  static bool disabledForTests = false;

  static final _players = <Sfx, AudioPlayer>{};

  Future<void> play() async {
    if (disabledForTests) return;
    try {
      var p = _players[this];
      if (p == null) {
        p = AudioPlayer()..audioCache.prefix = 'assets/sfx/';
        await p.setReleaseMode(ReleaseMode.stop);
        await p.setPlayerMode(PlayerMode.lowLatency);
        _players[this] = p;
      }
      await p.stop();
      await p.play(AssetSource(file), volume: volume);
    } catch (e) {
      debugPrint('Sfx $name: $e');
    }
  }
}
