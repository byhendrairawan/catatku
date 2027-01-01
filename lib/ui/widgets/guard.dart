import 'dart:async';

import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

import '../../data/models.dart' show Book;
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/repository.dart';
import '../../platform/biometric.dart';
import 'common.dart';
import '../sheets/form_parts.dart' show panelBody;
import 'pin_pad.dart';

/// Pembatas tebakan PIN: setelah 5 kali salah, tunggu 30 detik, lalu dua kali
/// lipat tiap salah lagi (maksimal 15 menit). Tersimpan supaya tidak bisa
/// diakali dengan menutup aplikasi.
class PinGuard {
  PinGuard(this.repo);
  final Repository repo;
  static const freeTries = 5;

  int get fails => (repo.settings.extra['pinFails'] as num?)?.toInt() ?? 0;

  DateTime? get waitUntil {
    final v = repo.settings.extra['pinWait'] as String?;
    return v == null ? null : DateTime.tryParse(v);
  }

  static const maxWait = Duration(minutes: 15);

  /// Jam yang tidak ikut berubah saat jam perangkat diatur ulang.
  static final _clock = Stopwatch()..start();
  @visibleForTesting
  static Duration Function() elapsed = () => _clock.elapsed;

  /// Batas tunggu menurut [elapsed]. Sejak aplikasi dibuka pun sudah 30 detik,
  /// supaya memajukan jam lalu membuka ulang aplikasi tidak menghapus jeda.
  static Duration _until = const Duration(seconds: 30);

  /// Sisa waktu tunggu, atau null bila boleh mencoba. [now] hanya untuk
  /// pengujian: jam dinding saja yang dihitung.
  Duration? remaining([DateTime? now]) {
    final w = waitUntil;
    if (w == null) return null;
    var d = w.difference(now ?? DateTime.now());
    if (now == null && fails >= freeTries) {
      final m = _until - elapsed();
      if (m > d) d = m;
    }
    if (d <= Duration.zero) return null;
    // Jam perangkat yang dimundurkan tidak boleh mengunci pemiliknya lama.
    return d > maxWait ? maxWait : d;
  }

  /// Memeriksa PIN. Mengembalikan true bila benar.
  bool check(String pin, [DateTime? now]) {
    if (remaining(now) != null) return false;
    if (pin == repo.settings.pin) {
      if (fails != 0 || waitUntil != null) {
        repo.settings.extra
          ..remove('pinFails')
          ..remove('pinWait');
        repo.saveSettings();
      }
      return true;
    }
    final n = fails + 1;
    repo.settings.extra['pinFails'] = n;
    if (n >= freeTries) {
      // Pangkat dibatasi supaya geser bit tidak meluap setelah puluhan kali salah.
      final secs = (30 << (n - freeTries).clamp(0, 5)).clamp(30, 900);
      repo.settings.extra['pinWait'] = (now ?? DateTime.now())
          .add(Duration(seconds: secs))
          .toIso8601String();
      _until = elapsed() + Duration(seconds: secs);
    }
    repo.saveSettings();
    return false;
  }
}

String waitText(Duration d) {
  final s = d.inSeconds + 1;
  return s >= 60
      ? 'Coba lagi dalam ${(s / 60).ceil()} menit'
      : 'Coba lagi dalam $s detik';
}

/// Berjalan sejak konfirmasi terakhir (tidak terpengaruh jam perangkat).
Stopwatch? _confirmed;

/// Minta PIN atau sidik jari/wajah sebelum tindakan sensitif (ekspor, hapus
/// semua data, ganti kata sandi sinkron). Tanpa PIN, langsung diizinkan.
/// Setelah berhasil, tidak ditanya lagi selama 30 detik.
/// [always]: tetap minta PIN walau "Konfirmasi tindakan penting" dimatikan
/// (untuk mengubah atau melemahkan kunci itu sendiri).
Future<bool> confirmIdentity(
  BuildContext context,
  String action, {
  bool always = false,
}) async {
  final r = context.repo;
  final s = r.settings;
  if (s.pin.isEmpty || (!s.confirmSensitive && !always)) return true;
  if ((_confirmed?.elapsed.inSeconds ?? 30) < 30) return true;
  final ok =
      await showPanel<bool>(context, (_) => PinCheckSheet(action: action)) ??
      false;
  if (ok) _confirmed = Stopwatch()..start();
  return ok;
}

/// Membuka buku berkunci dengan PIN, selalu ditanya walau konfirmasi
/// tindakan penting dimatikan. Tanpa PIN, bukunya tidak bisa dikunci.
Future<bool> unlockBook(BuildContext context, Book b) async {
  final r = context.repo;
  if (r.unlockedBooks.contains(b.id) || r.settings.pin.isEmpty) {
    r.unlockBook(b.id);
    return true;
  }
  final ok =
      await showPanel<bool>(
        context,
        (_) => PinCheckSheet(action: 'Buka buku ${b.name}'),
      ) ??
      false;
  if (ok) r.unlockBook(b.id);
  return ok;
}

/// Lupakan konfirmasi terakhir (mis. saat aplikasi terkunci lagi).
void resetConfirmGrace() => _confirmed = null;

class PinCheckSheet extends StatefulWidget {
  const PinCheckSheet({super.key, required this.action});
  final String action;
  @override
  State<PinCheckSheet> createState() => _PinCheckSheetState();
}

class _PinCheckSheetState extends State<PinCheckSheet> {
  String a = '';
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    final r = AppScope.read(context);
    if (r.settings.biometric && Biometric.platformOk) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _bio());
    }
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && PinGuard(r).waitUntil != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _bio() async {
    if (await Biometric.authenticate('Konfirmasi: ${widget.action}')) _ok();
  }

  /// PIN dan sidik jari bisa selesai hampir bersamaan. Tanpa penanda ini lembar
  /// di bawahnya ikut tertutup.
  bool _done = false;

  void _ok() {
    if (_done || !mounted) return;
    _done = true;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final g = PinGuard(context.repo);
    final wait = g.remaining();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader('Konfirmasi PIN', subtitle: widget.action),
        panelBody([
          Row(
            children: [
              Icon(PhF.shieldCheck, color: context.c.brand, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Masukkan PIN untuk melanjutkan. Ini menjaga datamu kalau HP atau laptop dipakai orang lain.',
                  style: TextStyle(color: context.c.mute, fontSize: 13),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (wait != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Terlalu banyak PIN salah. ${waitText(wait)}.',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.c.expense),
              ),
            ),
          Center(
            child: PinPad(
              value: a,
              onChanged: (v) {
                if (g.remaining() != null) return;
                setState(() => a = v);
                if (v.length < 4) return;
                if (g.check(v)) {
                  _ok();
                } else {
                  setState(() => a = '');
                  toast(context, 'PIN salah');
                }
              },
            ),
          ),
          if (context.repo.settings.biometric && Biometric.platformOk) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _bio,
              icon: const Icon(PhB.fingerprint),
              label: const Text('Pakai sidik jari / wajah'),
            ),
          ],
        ]),
      ],
    );
  }
}

/// Pelacak waktu diam: memanggil [onIdle] bila tidak ada sentuhan, klik, atau
/// ketikan selama [after]. Dipakai untuk kunci otomatis di desktop, tempat
/// aplikasi jarang "ditinggal ke latar belakang".
class IdleWatcher extends StatefulWidget {
  const IdleWatcher({
    super.key,
    required this.after,
    required this.onIdle,
    required this.child,
  });
  final Duration? after;
  final VoidCallback onIdle;
  final Widget child;
  @override
  State<IdleWatcher> createState() => _IdleWatcherState();
}

class _IdleWatcherState extends State<IdleWatcher> {
  Timer? _t;

  void _poke([Object? _]) {
    _t?.cancel();
    final a = widget.after;
    if (a != null) _t = Timer(a, widget.onIdle);
  }

  bool _key(KeyEvent _) {
    _poke();
    return false;
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_key);
    _poke();
  }

  @override
  void didUpdateWidget(IdleWatcher old) {
    super.didUpdateWidget(old);
    if (old.after != widget.after) _poke();
  }

  @override
  void dispose() {
    _t?.cancel();
    HardwareKeyboard.instance.removeHandler(_key);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: _poke,
    onPointerMove: _poke,
    onPointerSignal: _poke,
    child: widget.child,
  );
}
