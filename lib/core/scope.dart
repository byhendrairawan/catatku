import 'package:material_ui/material_ui.dart';

import '../data/repository.dart';

/// Menyediakan Repository ke seluruh pohon widget dan menggambar ulang
/// pemakainya setiap datanya berubah.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this._repo,
    this.active = true,
    required super.child,
  });
  final Repository _repo;

  /// false: pemakainya diam dulu (mis. tab yang sedang tersembunyi). Begitu
  /// aktif lagi, perubahan yang terlewat digambar sekaligus.
  final bool active;

  static Repository repo(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<AppScope>()!._repo;

  /// Seperti [repo] tanpa mendaftar sebagai dependen; aman dipanggil di
  /// initState dan callback.
  static Repository read(BuildContext c) =>
      c.getInheritedWidgetOfExactType<AppScope>()!._repo;

  /// Seperti [repo], tapi null bila tidak ada (mis. di uji widget).
  static Repository? maybeRepo(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<AppScope>()?._repo;

  @override
  bool updateShouldNotify(AppScope old) => _repo != old._repo;

  @override
  InheritedElement createElement() => _ScopeElement(this);
}

/// Seperti elemen InheritedNotifier, ditambah jeda saat tidak aktif.
class _ScopeElement extends InheritedElement {
  _ScopeElement(AppScope super.widget) {
    widget._repo.addListener(_changed);
  }

  /// Ada perubahan yang belum disampaikan ke pemakainya.
  bool _stale = false;
  int _day = DateTime.now().day;

  @override
  AppScope get widget => super.widget as AppScope;

  void _changed() {
    _stale = true;
    if (widget.active) markNeedsBuild();
  }

  @override
  void update(AppScope newWidget) {
    if (newWidget._repo != widget._repo) {
      widget._repo.removeListener(_changed);
      newWidget._repo.addListener(_changed);
    }
    // Hari sudah berganti selama tersembunyi: "hari ini" ikut diperbarui.
    if (newWidget.active && !widget.active && _day != DateTime.now().day) {
      _stale = true;
    }
    super.update(newWidget);
  }

  @override
  Widget build() {
    if (_stale && widget.active) notifyClients(widget);
    return super.build();
  }

  @override
  void notifyClients(InheritedWidget oldWidget) {
    super.notifyClients(oldWidget);
    _stale = false;
    _day = DateTime.now().day;
  }

  @override
  void unmount() {
    widget._repo.removeListener(_changed);
    super.unmount();
  }
}

extension Ctx on BuildContext {
  Repository get repo => AppScope.repo(this);

  /// Pakai navigasi di kiri (tablet landscape/portrait besar, desktop, web).
  bool get wide => MediaQuery.sizeOf(this).width >= 720;

  /// Konten dua kolom bila ruangnya cukup.
  bool get twoCol => MediaQuery.sizeOf(this).width >= 1080;

  /// Kolom kisi halaman: tiga di jendela penuh layar 1920 px. Huruf besar
  /// butuh kartu yang lebih lebar, jadi cukup dua.
  int get cols {
    final w = MediaQuery.sizeOf(this).width;
    final big = MediaQuery.textScalerOf(this).scale(100) > 130;
    return w >= 1680 && !big
        ? 3
        : w >= 1080
        ? 2
        : 1;
  }
}
