import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/version.dart';
import '../data/repository.dart';

/// Catatan galat di perangkat ini saja, supaya masalah bisa ditelusuri bila
/// pengguna memilih membagikannya. Tidak pernah dikirim sendiri.
class ErrorLog {
  ErrorLog(this.repo);
  final Repository repo;

  static const keep = 30;
  DateTime _written = DateTime(2000);

  static void install(Repository repo) {
    final log = ErrorLog(repo);
    final before = FlutterError.onError;
    FlutterError.onError = (d) {
      before?.call(d);
      if (!d.silent) log.add(d.exception, d.stack);
    };
    final dispatcher = PlatformDispatcher.instance;
    final outer = dispatcher.onError;
    dispatcher.onError = (e, s) {
      log.add(e, s);
      return outer?.call(e, s) ?? false;
    };
  }

  /// Hanya jenis galat dan jejak kode yang disimpan. Pesan galat bisa memuat
  /// isi catatan atau alamat berkas, jadi hanya pesan kerangka tampilan yang
  /// ikut, itu pun tanpa angka dan teks dalam kutip.
  static String describe(Object e) {
    if (e is! FlutterError) return '${e.runtimeType}';
    final line = e.message
        .split('\n')
        .first
        .replaceAll(RegExp('"[^"]*"|\'[^\']*\''), '…')
        .replaceAll(RegExp(r'\d+(\.\d+)?'), '#');
    return 'FlutterError: '
        '${line.length > 160 ? line.substring(0, 160) : line}';
  }

  void add(Object e, StackTrace? stack, {DateTime? now}) {
    final t = now ?? DateTime.now();
    final what = describe(e);
    final trace = '${stack ?? ''}'
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .take(20)
        .map((l) => l.length > 200 ? l.substring(0, 200) : l)
        .join('\n');
    final list = repo.errors;
    final same = list.indexWhere(
      (x) => x['what'] == what && x['trace'] == trace && x['v'] == appVersion,
    );
    final old = same < 0 ? null : list.removeAt(same);
    list.insert(0, {
      'what': what,
      'trace': trace,
      'v': appVersion,
      'os': kIsWeb ? 'web' : defaultTargetPlatform.name,
      'at': t.toIso8601String(),
      'n': ((old?['n'] as num?)?.toInt() ?? 0) + 1,
    });
    if (list.length > keep) list.removeRange(keep, list.length);
    // Galat yang berulang tiap bingkai tidak perlu ditulis terus-menerus.
    if (old != null && t.difference(_written).inSeconds.abs() < 5) return;
    _written = t;
    unawaited(
      repo.saveErrors().catchError(
        (Object e) => debugPrint('Catatan galat tidak tersimpan: $e'),
      ),
    );
  }

  /// Teks siap salin untuk dilaporkan.
  static String export(Repository r) => [
    for (final e in r.errors)
      '${e['at']} · v${e['v']} · ${e['os']} · ${e['n']}x\n'
          '${e['what']}\n${e['trace']}',
  ].join('\n\n');
}
